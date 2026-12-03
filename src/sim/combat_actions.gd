class_name CombatActions
extends RefCounted
## The eight combat actions a party member can use (CMB-05, GDD §8.2), in the live game's grid combat.
## The kit is data (data/actions.json): each class's level-1 Cast and Special Move from
## class-abilities.md. Every action starts the member's action cooldown (TIM-04), whose length comes
## from their gear (Hero.weapon_cd, balance.md §1); abilities also have their own cooldowns (Hero.abil)
## and pay their Mana, Faith, Ki or Stamina cost. Use Item drinks or eats from the member's own pack
## (GDD §8.2). Ultimate Moves unlock at level 8 (class-abilities.md), so they're blocked with a reason.

const PATH := "res://data/actions.json"

var data: Dictionary
var cd_total: Dictionary = {}   # member index -> the length of the action cooldown last started
var item_choice: Dictionary = {}   # member index -> the pack slot a tap chose for Use Item (else the smart pick)
var _combat_ref: WeakRef        # GridCombat owns this object, so a strong reference back would leak
var combat: GridCombat:
	get:
		return _combat_ref.get_ref() as GridCombat


static func load_data() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not parsed is Dictionary:
		push_error("CombatActions: can't read %s" % PATH)
		return {}
	return parsed


func _init(p_combat: GridCombat, p_data: Dictionary = {}) -> void:
	_combat_ref = weakref(p_combat)
	data = p_data if not p_data.is_empty() else load_data()


func order() -> Array:
	return data["order"]


## The class's ability for `action` ("cast" or "special"), or {} if it has none.
func kit(h: CombatSim.Hero, action: String) -> Dictionary:
	var cls: Dictionary = data["classes"].get(h.cls, {})
	return cls.get(action, {})


## What the action's button shows: the action's name, or the ability's ("Fire", "Shield Bash"). Use
## Item names the item it would use ("Use Item: Small Healing Potion").
func label(i: int, action: String) -> String:
	var k := kit(combat.members[i], action)
	if not k.is_empty():
		return String(k["name"])
	if action == "use_item" and combat.inventory != null:
		var slot := item_slot(i)
		var s: Inventory.Stack = combat.inventory.packs[i][slot] if slot >= 0 else null
		if s != null:
			return "%s: %s" % [data["names"][action], combat.inventory.db.display_name(s.id, s.rarity)]
	return String(data["names"][action])


## Why member i can't use `action` now, or "" if they can. Cooldowns count as a reason
## ("Cooling down"), so a queued action waits for them (queue()).
func blocked_reason(i: int, action: String) -> String:
	var h: CombatSim.Hero = combat.members[i]
	if not h.alive():
		return "Unconscious"
	match action:
		"use_item":
			var why := _use_block(i)
			if why != "":
				return why
		"ultimate":
			var unlock := int(combat.balance.c("ULTIMATE_LEVEL"))   # shared with the simulation
			if combat.level < unlock:
				return "Unlocks at level %d" % unlock
			return "Comes later"
		"flee":
			if not combat.active:
				return "Not in a fight"
			if combat.inventory != null and combat.inventory.encumbered():
				return "Over-encumbered"   # MOV-11, Q-46
		"attack":
			if h.ranged:   # INV-10: either row, the first monster in line, a round a shot
				if combat.ranged_target() == null:
					return "Nothing in range"
				if combat.ammo_count(i) == 0:
					return "Out of %s" % (combat.inventory.db.display_name(h.ammo) if combat.inventory != null else "ammunition")
			else:
				if h.row != "front":
					return "Needs the front row"
				if combat.monster_at(combat.party.ahead()) == null:
					return "Nothing ahead"
		"cast", "special":
			var k := kit(h, action)
			if k.is_empty():
				return "No spells" if action == "cast" else "No special move"
			if bool(k.get("needs_shield", false)) and h.shield <= 0.0:
				return "Needs a shield"
			if bool(k.get("front_only", false)) and h.row != "front":
				return "Needs the front row"
			if float(k["cost"]) > _pool(h, String(k["pool"])):
				return "Not enough %s" % _pool_name(h, String(k["pool"]))
			if h.abil.get(_key(action), 0.0) > 0.0:
				return "Recharging"   # its own cooldown: not queued, so the member keeps swinging meanwhile
			var need := _needs_target(String(k["effect"]))
			if need == "ahead" and combat.monster_at(combat.party.ahead()) == null:
				return "Nothing ahead"
			if need == "side" and _side_monster() == null:
				return "Nothing at the sides"
			if String(k["effect"]) == "cure" and lowest_hp_member().hp >= lowest_hp_member().max_hp:
				return "No one is hurt"
			if String(k["effect"]) == "triage" and not combat.alive_members().any(func(x): return x.hp < float(k["below"]) * x.max_hp):
				return "No one below %d%%" % roundi(float(k["below"]) * 100.0)
	if h.cd > 0.0:
		return "Cooling down"
	return ""


## Seconds left and the full length of the longest cooldown holding `action` (for the button's bar).
func cooldown(i: int, action: String) -> Vector2:
	var h: CombatSim.Hero = combat.members[i]
	var left := maxf(0.0, h.cd)
	var total := float(cd_total.get(i, 0.0))
	if action in ["cast", "special"]:
		var k := kit(h, action)
		var ab_left := float(h.abil.get(_key(action), 0.0))
		if not k.is_empty() and ab_left > left:
			left = ab_left
			total = float(k["cd"])
	return Vector2(left, maxf(total, left))


## Uses the action now if member i can. Returns true if it was used.
func perform(i: int, action: String) -> bool:
	if blocked_reason(i, action) != "":
		return false
	var h: CombatSim.Hero = combat.members[i]
	# Every action's cooldown comes from the member's gear (balance.md §1), as in the simulation.
	var base := Rules.action_cooldown(h.weapon_cd, 1.0, float(combat.balance.c("MIN_ACTION_CD_S")))
	match action:
		"attack":
			var target := combat.ranged_target() if h.ranged else combat.monster_at(combat.party.ahead())
			if h.ranged:
				combat.take_ammo(i)
			_start_cd(i, base)
			combat.hero_strike(h, target, 1.0, h.ranged)
		"use_item":
			var slot := item_slot(i)
			item_choice.erase(i)
			_start_cd(i, base)
			_use(h, i, slot)
		"defend":
			h.defending = float(data["defend_s"])
			_start_cd(i, base)
			combat.messages.append("The %s defends." % h.cls)
		"swap_row":
			h.row = "back" if h.row == "front" else "front"
			_start_cd(i, base)
			combat.messages.append("The %s moves to the %s row." % [h.cls, h.row])
		"flee":
			_start_cd(i, base)
			_flee()
		"cast", "special":
			var k := kit(h, action)
			_pay(h, String(k["pool"]), float(k["cost"]))
			if float(k["cd"]) > 0.0:
				h.abil[_key(action)] = float(k["cd"])
			_start_cd(i, base)
			_apply(h, k)
	return true


func _start_cd(i: int, secs: float) -> void:
	combat.members[i].cd = secs
	cd_total[i] = secs


func _apply(h: CombatSim.Hero, k: Dictionary) -> void:
	var name := String(k["name"])
	match String(k["effect"]):
		"spell":
			var target := combat.monster_at(combat.party.ahead())
			combat.alert(target)
			var dmg := combat.hero_spell(h, target, float(k["power"]))
			if dmg <= 0.0:
				combat.messages.append("The %s's %s misses the %s." % [h.cls, name, target.name])
				return
			combat.messages.append("The %s's %s hits the %s for %d." % [h.cls, name, target.name, ceili(dmg)])
			combat.check_death(target)
			var splash := float(k.get("splash", 0.0))
			if splash > 0.0:   # half damage to the monsters beside the target (Fire)
				for d in FloorMap.DIRS:
					var o := combat.monster_at(target.pos + d)
					if o != null and o != target:
						o.stats.hp -= dmg * splash
						combat.alert(o)
						combat.messages.append("The flames hit the %s for %d." % [o.name, ceili(dmg * splash)])
						combat.check_death(o)
		"stun_ahead":   # the monster ahead and, with reach 2, the one on the tile beyond it
			var step := FloorMap.DIRS[combat.party.facing]
			for n in range(1, int(k.get("reach", 1)) + 1):
				var target := combat.monster_at(combat.party.pos + step * n)
				if target == null:
					continue
				combat.alert(target)
				target.stun_left = maxf(target.stun_left, float(k["stun_s"]))
				combat.messages.append("The %s's %s stuns the %s." % [h.cls, name, target.name])
		"strike_side":
			var target := _side_monster()
			combat.alert(target)
			combat.messages.append("The %s uses %s." % [h.cls, name])
			combat.hero_strike(h, target, float(k["mult"]))
		"iron_skin":
			h.abil["iron_skin_left"] = float(k["duration_s"])
			h.abil["iron_skin_taken"] = float(k["taken"])
			combat.messages.append("The %s's skin turns to iron." % h.cls)
		"cure":
			var target := lowest_hp_member()
			var before := target.hp
			target.hp = minf(target.max_hp, target.hp + CombatSim.cure_amount(combat.balance, combat.level, target, float(h.key_mod)))
			combat.messages.append("The %s's Cure heals the %s for %d." % [h.cls, target.cls, roundi(target.hp - before)])
		"triage":
			var healed := 0
			var share := CombatSim.triage_share(combat.balance, int(k.get("rank", 1)))   # one formula with the sim
			for x in combat.alive_members():
				if x.hp < float(k["below"]) * x.max_hp:
					x.hp = minf(x.max_hp, x.hp + share * x.max_hp)
					healed += 1
			combat.messages.append("The %s's Triage heals %d member%s." % [h.cls, healed, "" if healed == 1 else "s"])


## The living member with the lowest share of their max HP: Cure's target (GDD §8.2).
func lowest_hp_member() -> CombatSim.Hero:
	var best: CombatSim.Hero = null
	for x in combat.alive_members():
		if best == null or x.hp / x.max_hp < best.hp / best.max_hp:
			best = x
	return best


## Flee (CMB-09): on a success every monster after the party loses track of it, and none notices it
## again for flee_grace_s. No attributes yet, so every CHA mod is 0 and the chance is 5%.
func _flee() -> void:
	var chance := Rules.flee_chance(0, 0)
	if combat.rng.randf() < chance:
		for m in combat.monsters:
			m.alerted = false
		combat.queued.clear()   # a queued attack would only start the fight again
		item_choice.clear()
		combat.flee_grace = float(data["flee_grace_s"])
		combat.active = false
		combat.messages.append("The party gets away.")
	else:
		combat.messages.append("The party fails to get away (%d%% chance)." % roundi(chance * 100.0))


## The pack slot Use Item would use for member i: the slot a tap chose, else the smart pick, or -1.
## Smart pick (GDD §8.2): if HP is the lower share, a healing potion, then food, then a mana potion;
## otherwise a mana potion first (Mana, Faith and Ki users only, Q-48). Only what restores something
## missing counts. Within a kind, the smallest that covers what's missing, else the strongest.
func item_slot(i: int) -> int:
	if combat.inventory == null:
		return -1
	if item_choice.has(i):
		return int(item_choice[i])
	var h: CombatSim.Hero = combat.members[i]
	var hp_share := h.hp / h.max_hp
	var res_share := h.res / h.pool_max if h.uses_pool() else 1.0
	var order := ["hp_potion", "food", "pool_potion"] if hp_share <= res_share else ["pool_potion", "hp_potion", "food"]
	for want: String in order:
		var slot := _best_of(i, want)
		if slot >= 0:
			return slot
	return -1


func _best_of(i: int, want: String) -> int:
	var h: CombatSim.Hero = combat.members[i]
	var missing :=(h.pool_max - h.res) if want == "pool_potion" else (h.max_hp - h.hp)
	if missing <= 0.0:
		return -1
	var best := -1
	var best_amt := 0.0
	var pack: Array = combat.inventory.packs[i]
	for slot in pack.size():
		var s: Inventory.Stack = pack[slot]
		if s == null or _kind_of(s.id) != want:
			continue
		var amt := _restores(h, s.id)
		var covers := amt >= missing
		var better := best < 0 \
			or (covers and (best_amt < missing or amt < best_amt)) \
			or (not covers and best_amt < missing and amt > best_amt)
		if better:
			best = slot
			best_amt = amt
	return best


## "hp_potion", "pool_potion", "food", "revive", or "" for an item Use Item can't use. The smart pick
## (item_slot) never takes a revive scroll: it's used only when tapped (Q-99).
func _kind_of(id: String) -> String:
	var db := combat.inventory.db
	match db.kind(id):
		"potion":
			return "hp_potion" if String(db.item(id)["restores"]) == "hp" else "pool_potion"
		"food":
			return "food"
		"scroll":
			return "revive"
	return ""


## The member a revive scroll would bring back: the first unconscious one in party order, or -1.
func _revive_target() -> int:
	for j in combat.members.size():
		if combat.members[j].down:
			return j
	return -1


## How much of HP (or the pool) an item restores for h.
func _restores(h: CombatSim.Hero, id: String) -> float:
	var it := combat.inventory.db.item(id)
	if _kind_of(id) == "food":
		return float(it["heal"]) * h.max_hp
	return float(it["amount"]) * (h.pool_max if it["restores"] == "pool" else h.max_hp)


## Drops tapped-item choices whose slot no longer holds something Use Item can use (after a drag),
## along with the Use Item waiting for it.
func check_item_choices() -> void:
	for i: int in item_choice.keys():
		var s: Inventory.Stack = combat.inventory.packs[i][int(item_choice[i])]
		if s == null or _kind_of(s.id) == "":
			item_choice.erase(i)
			if combat.queued.get(i, "") == "use_item":
				combat.queued.erase(i)


## Why Use Item can't be used by member i now (besides cooldowns), or "".
func _use_block(i: int) -> String:
	if combat.inventory == null:
		return "No items"
	var h: CombatSim.Hero = combat.members[i]
	if item_choice.has(i):
		var s: Inventory.Stack = combat.inventory.packs[i][int(item_choice[i])]
		if s == null:
			return "Nothing there"
		match _kind_of(s.id):
			"":
				return "Can't be used"
			"pool_potion":
				if not h.uses_pool():
					return "The %s uses Stamina" % h.cls
				if h.res >= h.pool_max:
					return "%s is full" % _pool_name(h, "pool")
			"revive":
				if _revive_target() < 0:
					return "No one is down"
			_:
				if h.hp >= h.max_hp:
					return "HP is full"
		return ""
	if item_slot(i) >= 0:
		return ""
	for s: Inventory.Stack in combat.inventory.packs[i]:   # a scroll is never the smart pick
		if s != null and not _kind_of(s.id) in ["", "revive"]:
			return "HP and %s are full" % _pool_name(h, "pool") if h.uses_pool() else "HP is full"
	return "Nothing to use"


## Uses the item in member i's pack slot: a potion restores its share at once, food heals over its
## time (SRV-05), a revive scroll brings the first unconscious member back (Q-99). Satiety comes with
## hunger (Survival).
func _use(h: CombatSim.Hero, i: int, slot: int) -> void:
	var place := Inventory.pack_at(i, slot)
	var s := combat.inventory.at(place)
	var db := combat.inventory.db
	var it := db.item(s.id)
	var name := db.display_name(s.id, s.rarity)
	if _kind_of(s.id) == "revive":
		var t := _revive_target()
		if t < 0:
			return   # no one is down any more: the scroll is kept
		var target: CombatSim.Hero = combat.members[t]
		CombatSim.revive_hero(target, float(it["revive_hp"]))
		combat.messages.append("The %s reads a %s: the %s gets up (%d HP)." % [h.cls, name, target.cls, roundi(target.hp)])
		combat.inventory.take_one(place)
		return
	var amt := _restores(h, s.id)
	match _kind_of(s.id):
		"hp_potion":
			var before := h.hp
			h.hp = minf(h.max_hp, h.hp + amt)
			combat.messages.append("The %s drinks a %s (+%d HP)." % [h.cls, name, roundi(h.hp - before)])
		"pool_potion":
			var before := h.res
			h.res = minf(h.pool_max, h.res + amt)
			combat.messages.append("The %s drinks a %s (+%d %s)." % [h.cls, name, roundi(h.res - before), _pool_name(h, "pool")])
		"food":   # what's left of food still being digested carries over
			var left := h.regen_left * h.regen_rate
			h.regen_left = float(it["heal_s"])
			h.regen_rate = (amt + left) / h.regen_left
			combat.messages.append("The %s eats %s." % [h.cls, name])
	combat.inventory.take_one(place)


## A living monster beside or behind the party (not ahead), for Shadowstep: the one at the right
## first, then behind, then the left.
func _side_monster() -> FloorMonster:
	for rel: int in [1, 2, 3]:
		var world_dir: int = (combat.party.facing + rel) % 4
		var m := combat.monster_at(combat.party.pos + FloorMap.DIRS[world_dir])
		if m != null:
			return m
	return null


func _needs_target(effect: String) -> String:
	match effect:
		"spell", "stun_ahead":
			return "ahead"
		"strike_side":
			return "side"
	return ""


func _key(action: String) -> String:
	return "act_" + action


func _pool(h: CombatSim.Hero, pool: String) -> float:
	return h.stamina if pool == "stamina" else h.res


func _pay(h: CombatSim.Hero, pool: String, cost: float) -> void:
	if pool == "stamina":
		h.stamina -= cost
	else:
		h.res -= cost


func _pool_name(h: CombatSim.Hero, pool: String) -> String:
	if pool == "stamina":
		return "Stamina"
	match h.cls:
		"Doctor":
			return "Faith"
		"Occultist":
			return "Mana"
		"Martial Artist":
			return "Ki"
	return "resource"
