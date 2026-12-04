class_name CombatActions
extends RefCounted
## The eight combat actions a party member can use (CMB-05, GDD §8.2), in the live game's grid combat.
## The kit is data (data/actions.json): each class's level-1 Cast and Special Move from
## class-abilities.md. Every action starts the member's action cooldown (TIM-04), whose length comes
## from their gear (Hero.weapon_cd, balance.md §1); abilities also have their own cooldowns (Hero.abil)
## and pay their Mana, Faith, Ki or Stamina cost. Use Item drinks or eats from the member's own pack
## (GDD §8.2). Special moves grow with the member's special-move rank (Progression.special_rank): a value
## given as [rank 1, rank 6] is read in a straight line between them. Ultimate Moves unlock at level 8 and
## train for 1,500 XP (Progression.ult_rank), cost nothing, and recharge only in combat (CMB-18); their
## rank I-III values are lists of three (class-abilities.md). Effects that need statuses (Guarding's
## Shielded, Hidden, Burning, Parry, Haste, Cleanse, Second Wind) and pushes come with status effects.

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


## The class's ability for `action` ("cast", "special" or "ultimate"), or {} if it has none.
func kit(h: CombatSim.Hero, action: String) -> Dictionary:
	var cls: Dictionary = data["classes"].get(h.cls, {})
	return cls.get(action, {})


## A value of an ability at member h's rank: a special move's rank (1-6) or the ultimate's (I-III).
func rank_value(h: CombatSim.Hero, k: Dictionary, key: String, ultimate := false) -> float:
	if ultimate:
		return Progression.at_rank(k[key], maxi(1, Progression.ult_rank(combat.balance, h)), 3)
	return Progression.at_rank(k[key], Progression.special_rank(combat.balance, h.level))


## An ability's own cooldown at h's rank.
func ability_cd(h: CombatSim.Hero, k: Dictionary) -> float:
	return rank_value(h, k, "cd")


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
	if Status.has(h.fx, "stunned"):
		return "Stunned"   # GDD §8.4: no actions
	match action:
		"use_item":
			var why := _use_block(i)
			if why != "":
				return why
		"ultimate":
			var why := _ultimate_block(h)
			if why != "":
				return why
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
			if action == "special" and Survival.collapsing(combat.balance, h.fatigue):
				return "Collapsing"   # SRV-07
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
			total = ability_cd(h, k)
	elif action == "ultimate" and h.ult_cd > left:
		left = h.ult_cd
		total = Progression.ult_cooldown(combat.balance, h.cls, Progression.attr_mod(h, "cha"))
	return Vector2(left, maxf(total, left))


## Uses the action now if member i can. Returns true if it was used.
func perform(i: int, action: String) -> bool:
	if blocked_reason(i, action) != "":
		return false
	var h: CombatSim.Hero = combat.members[i]
	# Every action's cooldown comes from the member's gear (balance.md §1), as in the simulation.
	var base := combat.action_cd(h)   # fatigue lengthens it (SRV-07)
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
			if ability_cd(h, k) > 0.0:
				h.abil[_key(action)] = ability_cd(h, k)
			_start_cd(i, base)
			_apply(h, k)
		"ultimate":
			var k := kit(h, action)
			h.ult_cd = Progression.ult_cooldown(combat.balance, h.cls, Progression.attr_mod(h, "cha"))
			_start_cd(i, maxf(base, float(k.get("busy_s", 0.0))))
			_ultimate(h, k)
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
			var dmg := combat.hero_spell(h, target, rank_value(h, k, "power"), bool(k.get("melee", false)))
			if dmg <= 0.0:
				combat.messages.append("The %s's %s misses the %s." % [h.cls, name, target.name])
				return
			combat.messages.append("The %s's %s hits the %s for %d." % [h.cls, name, target.name, ceili(combat.last_took)])
			combat.check_death(target)
			var splash := float(k.get("splash", 0.0))
			if splash > 0.0:   # half damage to the monsters beside the target (Fire)
				for d in FloorMap.DIRS:
					var o := combat.monster_at(target.pos + d)
					if o != null and o != target:
						combat.alert(o)
						var took := combat.damage_monster(o, dmg * splash)
						combat.messages.append("The flames hit the %s for %d." % [o.name, ceili(took)])
		"stun_ahead":   # the monster ahead and, with reach 2, the one on the tile beyond it
			var step := FloorMap.DIRS[combat.party.facing]
			for n in range(1, int(k.get("reach", 1)) + 1):
				var target := combat.monster_at(combat.party.pos + step * n)
				if target == null:
					continue
				combat.alert(target)
				combat.stun(target, rank_value(h, k, "stun_s"))   # (immune "stunned" monsters shrug it off)
				combat.messages.append("The %s's %s stuns the %s." % [h.cls, name, target.name])
		"strike_side":
			var target := _side_monster()
			combat.alert(target)
			combat.messages.append("The %s uses %s." % [h.cls, name])
			combat.hero_strike(h, target, rank_value(h, k, "mult"))
		"iron_skin":
			h.abil["iron_skin_left"] = float(k["duration_s"])
			h.abil["iron_skin_taken"] = rank_value(h, k, "taken")
			combat.messages.append("The %s's skin turns to iron." % h.cls)
		"cure":
			var target := lowest_hp_member()
			var before := target.hp
			combat.heal(target, CombatSim.cure_amount(combat.balance, h.level, target, float(h.key_mod)))
			combat.messages.append("The %s's Cure heals the %s for %d." % [h.cls, target.cls, roundi(target.hp - before)])
		"triage":
			var healed := 0
			var share := CombatSim.triage_share(combat.balance, Progression.special_rank(combat.balance, h.level))   # one formula with the sim
			for x in combat.alive_members():
				if x.hp < float(k["below"]) * x.max_hp:
					combat.heal(x, share * x.max_hp)
					healed += 1
			combat.messages.append("The %s's Triage heals %d member%s." % [h.cls, healed, "" if healed == 1 else "s"])


## The living member with the lowest share of their max HP: Cure's target (GDD §8.2).
func lowest_hp_member() -> CombatSim.Hero:
	var best: CombatSim.Hero = null
	for x in combat.alive_members():
		if best == null or x.hp / x.max_hp < best.hp / best.max_hp:
			best = x
	return best


## Flee's chance (CMB-09): the party's best CHA modifier against the strongest enemy's, the alerted
## monster of the highest tier (MONSTER_CHA_MOD, proposed).
func flee_chance() -> float:
	var best := -99
	for x in combat.alive_members():
		best = maxi(best, Progression.attr_mod(x, "cha"))
	var top := 0
	for m in combat.monsters:
		if m.alive() and m.alerted:
			top = maxi(top, m.stats.tier)
	var enemy := Progression.monster_cha_mod(combat.balance, top) if top > 0 else 0
	return Rules.flee_chance(maxi(best, -5), enemy)


## Flee (CMB-09): on a success every monster after the party loses track of it, and none notices it
## again for flee_grace_s.
func _flee() -> void:
	var chance := flee_chance()
	if combat.rng.randf() < chance:
		for m in combat.monsters:
			m.alerted = false
		combat.queued.clear()   # a queued attack would only start the fight again
		item_choice.clear()
		combat.flee_grace = float(data["flee_grace_s"])
		combat.end_fight()
		combat.messages.append("The party gets away.")
	else:
		combat.messages.append("The party fails to get away (%d%% chance)." % roundi(chance * 100.0))


## Why member h can't use their ultimate now (besides the action cooldown), or "".
func _ultimate_block(h: CombatSim.Hero) -> String:
	var k := kit(h, "ultimate")
	if k.is_empty():
		return "No ultimate"
	var unlock := int(combat.balance.c("ULTIMATE_LEVEL"))   # shared with the simulation
	if Survival.collapsing(combat.balance, h.fatigue):
		return "Collapsing"   # SRV-07
	if h.level < unlock:
		return "Unlocks at level %d" % unlock
	if Progression.ult_rank(combat.balance, h) == 0:
		return "Training (%d / %d XP)" % [floori(h.ult_train), ceili(Progression.ult_training_need(combat.balance, h))]
	if not combat.active:
		return "Not in a fight"
	if h.ult_cd > 0.0:
		return "Recharging"
	match String(k["effect"]):
		"execution":   # the monster ahead from the front row, or a shot down the line (INV-10)
			if not h.ranged and h.row != "front":
				return "Needs the front row"
			if _execution_target(h) == null:
				return "Nothing in range" if h.ranged else "Nothing ahead"
			if h.ranged and combat.ammo_count(combat.members.find(h)) == 0:
				return "Out of %s" % (combat.inventory.db.display_name(h.ammo) if combat.inventory != null else "ammunition")
		"miracle":
			if not combat.members.any(func(x): return x.down or x.hp < rank_value(h, k, "heal_to", true) * x.max_hp):
				return "No one needs it"
		"hold_the_line", "eye_of_the_storm":
			if _adjacent_monsters().is_empty():
				return "Nothing beside the party"
		"cataclysm":
			if _visible_monsters().is_empty():
				return "Nothing in sight"
	return ""


## The ultimate's effect at the member's rank (class-abilities.md, "The five ultimates"). Stuns and
## holds last half as long on bosses; Execution's kill doesn't work on them.
func _ultimate(h: CombatSim.Hero, k: Dictionary) -> void:
	var name := String(k["name"])
	var lvl := Rules.level_mult(h.level, float(combat.balance.c("DAMAGE_PER_LEVEL"))) * combat.dealt_mult(h)   # Starving, Cursed, Weakened
	var kf := float(combat.balance.row(combat.floor_num)["k_factor"])
	var rank := Progression.ult_rank(combat.balance, h)
	combat.messages.append("The %s uses %s!" % [h.cls, name])
	match String(k["effect"]):
		"hold_the_line":   # push every monster on the 4 sides back and stun it, then guard the back row
			for d in 4:
				var m := combat.monster_at(combat.party.pos + FloorMap.DIRS[d])
				if m == null:
					continue
				combat.alert(m)
				combat.push_monster(m, int(rank_value(h, k, "push", true)), d)
				combat.stun(m, rank_value(h, k, "stun_s", true))
			Status.apply(h.fx, "guarding", float(k["guard_s"]), 1.0 - float(k["taken"]))   # STS-03: and takes half
			if rank >= 3:   # the whole party Shielded
				for x in combat.alive_members():
					Status.apply(x.fx, "shielded", float(k["shielded_s"]), float(combat.balance.c("HOLD_THE_LINE_SHIELDED")))
		"execution":   # Hidden at once, then x4 (x5), always a crit; a non-boss at or below the threshold dies
			Status.apply(h.fx, "hidden", float(combat._sd("hidden_s")), float(combat._sd("hidden_hit")))
			var m := _execution_target(h)
			if h.ranged:
				combat.take_ammo(combat.members.find(h))
			combat.alert(m)
			if not m.stats.boss and m.stats.hp <= rank_value(h, k, "kill_below", true) * m.stats.max_hp:
				m.stats.hp = 0.0
				combat.messages.append("The %s executes the %s." % [h.cls, m.name])
				combat.check_death(m)
			else:
				var stat := float(h.dex_mod) if h.ranged else float(h.key_mod)
				var dmg := Rules.weapon_damage(combat.rng, h.die, stat, h.rarity, h.flat, lvl) \
					* rank_value(h, k, "mult", true) * float(combat.balance.c("CRIT_MULT"))
				var took := combat.damage_monster(m, dmg, not h.ranged)
				combat.messages.append("The %s's %s hits the %s for %d." % [h.cls, name, m.name, ceili(took)])
			if m.alive():
				h.fx.erase("hidden")   # a kill keeps her Hidden
		"cataclysm":   # every visible monster, no roll; from rank II they Burn
			var dmg := Rules.spell_damage(rank_value(h, k, "power", true), kf) * lvl
			for m in _visible_monsters():
				combat.alert(m)
				var took := combat.damage_monster(m, dmg)
				combat.messages.append("%s hits the %s for %d." % [name, m.name, ceili(took)])
				if m.alive() and rank >= 2:
					Status.apply(m.fx, "burning", float(k["burn_s"]), took * float(combat._sd("burn_share")) / 0.5,
						m.stats.ab.get("immune", []))
		"eye_of_the_storm":   # every monster on the 4 sides, hits x Ki-Strike power at no Ki cost; she parries meanwhile
			Status.apply(h.fx, "parrying", float(k["busy_s"]))   # she parries every hit while it lasts
			var dmg := rank_value(h, k, "hits", true) * Rules.spell_damage(float(k["power"]), kf) * lvl
			for m in _adjacent_monsters():
				combat.alert(m)
				var took := combat.damage_monster(m, dmg, true)
				combat.messages.append("%s hits the %s for %d." % [name, m.name, ceili(took)])
			h.res = minf(h.pool_max, h.res + rank_value(h, k, "ki_refill", true) * h.pool_max)
			if rank >= 3:
				Status.apply(h.fx, "hasted", float(k["haste_s"]))
		"miracle":   # revive everyone down, heal everyone else to at least the floor, then Cleanse
			var revive := rank_value(h, k, "revive", true)
			var heal_to := rank_value(h, k, "heal_to", true)
			for x in combat.members:
				if x.down:
					CombatSim.revive_hero(x, revive)
				elif x.hp < heal_to * x.max_hp:
					combat.heal(x, heal_to * x.max_hp - x.hp)
				Status.cleanse(x.fx)
				if rank >= 3:
					Status.apply(x.fx, "second_wind", float(k["second_wind_s"]))
			combat.messages.append("Everyone gets back up.")

## Execution's target: the monster ahead, or the first in line for a ranged weapon.
func _execution_target(h: CombatSim.Hero) -> FloorMonster:
	return combat.ranged_target() if h.ranged else combat.monster_at(combat.party.ahead())


## The living monsters on the party's 4 sides.
func _adjacent_monsters() -> Array[FloorMonster]:
	var out: Array[FloorMonster] = []
	for d in FloorMap.DIRS:
		var m := combat.monster_at(combat.party.pos + d)
		if m != null:
			out.append(m)
	return out


## The living monsters the party can see (light radius, line of sight).
func _visible_monsters() -> Array[FloorMonster]:
	var out: Array[FloorMonster] = []
	for m in combat.monsters:
		if m.alive() and combat.sees_party(m):
			out.append(m)
	return out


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
			match String(db.item(id)["restores"]):
				"hp":
					return "hp_potion"
				"speed":
					return "speed_potion"   # CMB-12; never the smart pick
			return "pool_potion"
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
			"speed_potion":
				pass   # always drinkable; a second one starts the time again
			"food":   # eaten for its satiety too (SRV-01)
				if h.hp >= h.max_hp and h.satiety >= float(combat.balance.c("SATIETY_MAX")):
					return "Not hungry"
			_:
				if h.hp >= h.max_hp:
					return "HP is full"
		return ""
	if item_slot(i) >= 0:
		return ""
	for s: Inventory.Stack in combat.inventory.packs[i]:   # a scroll is never the smart pick
		if s != null and not _kind_of(s.id) in ["", "revive", "speed_potion"]:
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
	if _kind_of(s.id) == "speed_potion":   # CMB-12: its cooldown points for SPEED_POTION_S (Q-35 open)
		var pts := float(it["points"])
		if h.speed_left > 0.0:   # a weaker one doesn't undo a stronger one: the stronger points, a fresh time
			pts = minf(pts, h.speed_pts)
		h.speed_left = float(combat.balance.c("SPEED_POTION_S"))
		h.speed_pts = pts
		combat.messages.append("The %s drinks a %s: faster for %d s." % [h.cls, name, roundi(h.speed_left)])
		combat.inventory.take_one(place)
		return
	var amt := _restores(h, s.id)
	match _kind_of(s.id):
		"hp_potion":
			var before := h.hp
			combat.heal(h, amt)
			combat.messages.append("The %s drinks a %s (+%d HP)." % [h.cls, name, roundi(h.hp - before)])
		"pool_potion":
			var before := h.res
			h.res = minf(h.pool_max, h.res + amt)
			combat.messages.append("The %s drinks a %s (+%d %s)." % [h.cls, name, roundi(h.res - before), _pool_name(h, "pool")])
		"food":   # what's left of food still being digested carries over
			var left := h.regen_left * h.regen_rate
			h.regen_left = float(it["heal_s"])
			h.regen_rate = (amt + left) / h.regen_left
			if h.satiety >= 0.0:   # SRV-01
				h.satiety = minf(float(combat.balance.c("SATIETY_MAX")), h.satiety + float(it.get("satiety", 0.0)))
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
