class_name Gear
extends RefCounted
## Sets a hero's combat stats from what they wear (GDD §8.3, §11; balance.md §1–2), in the live game.
## The balance simulation models gear per floor instead (CampaignSim), with the same formulas from Rules.
##
## - Main Hand: a weapon gives its die and its rarity bonus (Q-06); unarmed gear keeps the Martial
##   Artist's unarmed die and adds its flat bonus per hit (GDD §11.2a). Empty-handed: the Martial
##   Artist's unarmed die, anyone else 1d1.
## - Off Hand: a shield blocks its % while Defending (CMB-11), plus the class's shield bonus (the
##   Soldier's +30%, data/actions.json); the Assassin's second short blade makes her a twin-wielder
##   (CMB-16).
## - Body: armor takes its % off every hit (CMB-11).
## - The action cooldown: the main hand's and the armor's cooldown points, summed and clamped
##   (balance.md §1, Q-13).
## - Rings: HP and Magic Potency raise max HP and max Mana, Faith or Ki; two of the same type count only
##   the stronger (INV-09). A Dexterity ring adds its share to the DEX score (Progression.derive).

var db: ItemDB
var balance: BalanceData
var shield_bonus: Dictionary = {}   # class -> extra block share with a shield (data/actions.json)


func _init(p_db: ItemDB, p_balance: BalanceData, actions_data: Dictionary) -> void:
	db = p_db
	balance = p_balance
	for cls: String in actions_data.get("classes", {}):
		shield_bonus[cls] = float(actions_data["classes"][cls].get("shield_bonus", 0.0))


## The hero's base stats before gear, to keep so apply() can be called again after every change.
static func base_of(h: CombatSim.Hero) -> Dictionary:
	return {"max_hp": h.max_hp, "pool_max": h.pool_max}


## Sets h's gear stats from `worn` (slot -> Inventory.Stack). `base` is base_of() the hero when made.
func apply(h: CombatSim.Hero, worn: Dictionary, base: Dictionary) -> void:
	var main: Inventory.Stack = worn.get("main_hand")
	var off: Inventory.Stack = worn.get("off_hand")
	var body: Inventory.Stack = worn.get("body")
	var points := 0.0
	h.flat = 0.0
	h.rarity = 0.0
	h.twin = false
	h.ranged = false
	h.ammo = ""
	h.off_die = 0
	h.off_rarity = -1.0
	h.die = Rules.unarmed_die(h.level) if h.cls == "Martial Artist" else 1
	if main != null:
		var it := db.item(main.id)
		points += float(it.get("speed", 0))
		h.rarity = db.rarity_bonus(main.rarity)
		if db.kind(main.id) == "unarmed":
			h.flat = float(it["flat"])
		else:
			h.die = int(it["die"])
			h.ranged = bool(it.get("ranged", false))
			h.ammo = String(it.get("ammo", ""))
	h.shield = 0.0
	if off != null:
		var it := db.item(off.id)
		match db.kind(off.id):
			"shield":
				h.shield = float(it["block"]) + float(shield_bonus.get(h.cls, 0.0))
			"weapon":
				if main != null and db.kind(main.id) == "weapon" and String(db.item(main.id)["type"]) == "Short Blade":
					h.twin = true
					h.off_die = int(it["die"])
					h.off_rarity = db.rarity_bonus(off.rarity)
	h.armor = 0.0
	if body != null:
		var it := db.item(body.id)
		h.armor = float(it["taken"])
		points += float(it.get("speed", 0))
	h.cd_points = points
	h.weapon_cd = Rules.gear_cooldown(float(balance.c("BASE_ACTION_CD_S")), points, float(balance.c("CD_POINT")),
			balance.c("CD_SUM_CLAMP"))
	if not h.attrs.is_empty():   # a Dexterity ring raises the DEX score: its modifier, AC and the Assassin's attacks
		var hp_now := h.hp
		var res_now := h.res
		Progression.derive(balance, h, ring_bonus(worn, "dex"))
		h.hp = hp_now
		h.res = res_now
		if main != null:   # a weapon's own bonus to hit (The Commander's Sword, GDD §11.7a)
			h.atk += int(db.item(main.id).get("hit_bonus", 0))
	var hp_bonus := ring_bonus(worn, "hp")
	var magic_bonus := ring_bonus(worn, "magic")
	h.max_hp = float(base["max_hp"]) * (1.0 + hp_bonus)
	h.hp = minf(h.hp, h.max_hp)
	if float(base["pool_max"]) > 0.0:
		h.pool_max = float(base["pool_max"]) * (1.0 + magic_bonus)
		h.res = minf(h.res, h.pool_max)


## The bonus from the rings of one type (INV-09): only the stronger of two counts.
func ring_bonus(worn: Dictionary, ring_type: String) -> float:
	var best := 0.0
	for slot: String in ["ring_1", "ring_2"]:
		var s: Inventory.Stack = worn.get(slot)
		if s != null and String(db.item(s.id).get("ring_type", "")) == ring_type:
			best = maxf(best, float(db.item(s.id)["bonus"]))
	return best
