class_name CombatActions
extends RefCounted
## The eight combat actions a party member can use (CMB-05, GDD §8.2), in the live game's grid combat.
## The kit is data (data/actions.json): each class's level-1 Cast and Special Move from
## class-abilities.md. Every action starts the member's action cooldown (TIM-04); abilities also have
## their own cooldowns (Hero.abil) and pay their Mana, Faith, Ki or Stamina cost. Use Item waits for
## the item system, and Ultimate Moves unlock at level 8 (class-abilities.md), so both are blocked
## with a reason for now.

const PATH := "res://data/actions.json"

var data: Dictionary
var cd_total: Dictionary = {}   # member index -> the length of the action cooldown last started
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


## What the action's button shows: the action's name, or the ability's ("Fire", "Shield Bash").
func label(i: int, action: String) -> String:
	var k := kit(combat.members[i], action)
	return String(k["name"]) if not k.is_empty() else String(data["names"][action])


## Why member i can't use `action` now, or "" if they can. Cooldowns count as a reason
## ("Cooling down"), so a queued action waits for them (queue()).
func blocked_reason(i: int, action: String) -> String:
	var h: CombatSim.Hero = combat.members[i]
	if not h.alive():
		return "Unconscious"
	match action:
		"use_item":
			return "Comes with items"
		"ultimate":
			var unlock := int(combat.balance.c("ULTIMATE_LEVEL"))   # shared with the simulation
			if combat.level < unlock:
				return "Unlocks at level %d" % unlock
			return "Comes later"
		"flee":
			if not combat.active:
				return "Not in a fight"
		"attack":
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
	var base := Rules.action_cooldown(float(data["base_cd_s"]), 1.0, float(combat.balance.c("MIN_ACTION_CD_S")))
	match action:
		"attack":
			var target := combat.monster_at(combat.party.ahead())
			_start_cd(i, Rules.action_cooldown(h.weapon_cd, 1.0, float(combat.balance.c("MIN_ACTION_CD_S"))))
			combat.hero_strike(h, target, 1.0)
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


## The living member with the lowest share of their max HP: Cure's target (proposed; GDD §8.2).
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
		combat.flee_grace = float(data["flee_grace_s"])
		combat.active = false
		combat.messages.append("The party gets away.")
	else:
		combat.messages.append("The party fails to get away (%d%% chance)." % roundi(chance * 100.0))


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
