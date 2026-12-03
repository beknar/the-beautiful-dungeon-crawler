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
	var maker := CampaignSim.new(p_balance, 0, "careful")   # one source of hero stats for the game and the sim
	for cls in classes:
		var h := maker.make_hero(String(cls), c.level)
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
