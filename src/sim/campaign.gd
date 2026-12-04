class_name Campaign
extends RefCounted
## What outlives one floor (MOV-09, SAV-02): the campaign seed, the party, its items and gold, the game
## time, the message log, and every visited floor's changes. A WorldSim is one floor of a campaign;
## it shares the party, inventory and messages with it, so they carry over as the party goes up and
## down the stairs.
##
## A floor's changes (`floors[f]`, WorldSim.floor_state()) never hold its layout, which comes back from
## the floor's seed (DGN-03, AGENTS.md principle 4): only the tiles that differ from the generated ones
## (opened doors), the explored map, each spawned monster (dead, or where it is and how hurt), and the
## loot piles, which are stored whole because they depend on the party (ITM-05).

var dungeon: DungeonData
var balance: BalanceData
var items: ItemDB
var seed := 0
var floor_num := 1
var level := 1
var members: Array[CombatSim.Hero] = []   # left to right in the party bar
var orders: Array[String] = []            # one per member
var base: Array[Dictionary] = []          # each member's stats before gear (Gear.base_of)
var inventory: Inventory
var messages: Array[String] = []          # every message, oldest first (UI-04)
var ticks := 0                            # game time when the current floor was entered
var floors: Dictionary = {}               # floor number -> its changes (WorldSim.floor_state())
var recruited: Array[int] = []            # the floors whose survivor has joined (PTY-04)
var torch_left := 0.0                     # seconds the lit torch has left (MOV-07); 0: no torch burning
var quests: Quests                        # the quest log (QST-01)

const MAX_MEMBERS := 5   # PTY-01


## A new campaign: the party from data/party.json (`classes` overrides its members), in its starting
## gear and packs.
static func new_game(p_seed: int, p_dungeon: DungeonData, p_balance: BalanceData, classes: Array = []) -> Campaign:
	var c := Campaign.new()
	c.dungeon = p_dungeon
	c.balance = p_balance
	c.seed = p_seed
	c.level = int(p_dungeon.party["level"])
	c.items = ItemDB.load_from()
	if classes.is_empty():
		classes = p_dungeon.party["members"]
	c.inventory = Inventory.new(c.items, classes)
	c.inventory.gold = int(p_dungeon.party.get("gold", 0))
	c.torch_left = float(c.items.item("torch")["burn_s"])   # the party sets out with a torch lit (MOV-07)
	c.quests = Quests.new(p_dungeon.quests)
	var maker := CampaignSim.new(p_balance, 0, "careful")   # one source of hero stats for the game and the sim
	for cls in classes:
		var h := maker.make_hero(String(cls), c.level)
		h.satiety = float(p_balance.c("SATIETY_START"))   # the party wakes up hungry (SRV-01)
		c.members.append(h)
		c.orders.append(GridCombat.ORDER_ATTACK)
		c.base.append(Gear.base_of(h))
	var loadout: Dictionary = p_dungeon.party.get("loadout", {})
	for i in c.members.size():   # the starting gear and pack (data/party.json)
		var kit: Dictionary = loadout.get(c.members[i].cls, {})
		var worn: Dictionary = kit.get("worn", {})
		for slot: String in worn:
			var why := c.inventory.equip_new(i, String(worn[slot]), slot)
			if why != "":
				push_error("party.json: %s can't wear %s: %s" % [c.members[i].cls, worn[slot], why])
		for entry: Array in kit.get("pack", []):
			c.inventory.add(i, String(entry[0]), int(entry[1]))
	return c


## A new game (PTY-03): the pre-generated starting character from data/party.json's `start`, who
## recruits the rest on floors 1-4.
static func new_story(p_seed: int, p_dungeon: DungeonData, p_balance: BalanceData) -> Campaign:
	var start: Array = p_dungeon.party["start"]
	var c := new_game(p_seed, p_dungeon, p_balance, start.map(func(s): return String(s["class"])))
	for i in start.size():
		c.members[i].name = String(start[i].get("name", ""))
		c.members[i].looks = String(start[i].get("looks", ""))
	return c


## The level a recruit joins at (PTY-04, "the party's level"): the lowest member's (proposed, Q-106), or
## the starting level with no one in the party.
func party_level() -> int:
	if members.is_empty():
		return level
	var low := members[0].level
	for h in members:
		low = mini(low, h.level)
	return low


## Whether floor f still has a survivor waiting to join (PTY-04): a recruit floor whose survivor
## hasn't joined, while the party has room.
func has_recruit(f: int) -> bool:
	return f in balance.c("RECRUIT_FLOORS").map(func(r): return int(r)) and not f in recruited \
		and members.size() < MAX_MEMBERS


## Why a name and looks can't be used for a new member, or "" (PTY-04: no two members share either).
func recruit_block(p_name: String, p_looks: String) -> String:
	if p_name.strip_edges() == "":
		return "Give them a name"
	for h in members:
		if h.name.to_lower() == p_name.strip_edges().to_lower():
			return "%s is already in the party" % h.name
		if h.looks == p_looks:
			return "Someone already has those looks"
	return ""


## Floor f's survivor joins as `cls` (PTY-04): at the party's level, in the gear expected on that floor
## (Q-97: the starting loadout on floor 1, GearPick's pick from floor 2) with their class's starting
## pack. Returns the new member's index.
func add_member(cls: String, p_name: String, p_looks: String, f: int) -> int:
	var h := CampaignSim.new(balance, 0, "careful").make_hero(cls, party_level())
	@warning_ignore("integer_division")
	h.free_points = h.level / 2   # the free points of the even levels they've reached (PRG-02), still to place
	h.satiety = float(balance.c("SATIETY_START"))   # a survivor is hungry too (proposed, Q-108)
	h.name = p_name.strip_edges()
	h.looks = p_looks
	members.append(h)
	orders.append(GridCombat.ORDER_ATTACK)
	base.append(Gear.base_of(h))
	var i := inventory.add_member(cls)
	var kit: Dictionary = dungeon.party.get("loadout", {}).get(cls, {})
	var gear := GearPick.new(items, balance).expected(cls, f, kit)
	for slot: String in gear:
		var why := inventory.equip_new(i, String(gear[slot]), slot)
		if why != "":
			push_error("Campaign: %s can't wear %s: %s" % [cls, gear[slot], why])
	for entry: Array in kit.get("pack", []):
		inventory.add(i, String(entry[0]), int(entry[1]))
	recruited.append(f)
	return i


## The floor f, as the party arrives at its start ("start", coming down) or at its stairs down
## ("stairs_down", coming up). `resume`: a loaded save, where everything stays as it was saved.
func enter(f: int, arrive := "start", resume := false) -> WorldSim:
	floor_num = f
	return WorldSim.enter(self, f, arrive, resume)


## Leaves `world`'s floor, keeping its changes and the game time, and enters the floor above (dir -1)
## or below (+1): at the stairs down of the floor above, or the start of the floor below.
func travel(world: WorldSim, dir: int) -> WorldSim:
	floors[world.floor_num] = world.floor_state()
	ticks = world.clock.ticks
	var w := enter(world.floor_num + dir, "start" if dir > 0 else "stairs_down")
	w.add_message("%s. %s." % [dungeon.floor_name(w.floor_num), dungeon.floor_goal(w.floor_num)])
	return w
