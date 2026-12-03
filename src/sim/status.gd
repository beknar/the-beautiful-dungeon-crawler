class_name Status
extends RefCounted
## Status effects (STS-01..06, GDD §8.4) for the live game: a member's or monster's statuses are a
## Dictionary `fx` of id -> {"left": seconds, "amt": magnitude, "stacks": [[seconds, per_second], ...]}.
## The source of an effect sets its time and magnitude (data/monsters.json, data/actions.json); values the
## GDD leaves open are STATUS_DEFAULTS in data/balance.json (proposed, Q-109). The balance simulation keeps
## its own fields for the statuses it models, with the same numbers (bleed and poison shares, Wounded).
##
## Rules here:
## - Re-applying keeps the longer time and the stronger magnitude (Cursed, Burning, Wounded, Warded's
##   layers, Barrier's pool). Bleeding stacks, up to BLEED_MAX_STACKS, each with its own timer.
## - Cursed and Blessed cancel: applying one removes the other.
## - Invulnerable: no damage, and no new negative statuses or forced movement; when it ends, 10 s before
##   it can be had again ("invulnerable_lock").
## - Damage over time (Poisoned, Burning, Bleeding) skips armor and Warded but not Barrier or
##   Invulnerable.
## - A single heal removes one Bleeding stack; Wounded cuts all healing.

const NEGATIVE: Array[String] = ["poisoned", "slowed", "grappled", "prone", "stunned", "blinded", "burning",
	"bleeding", "cursed", "weakened"]   # what Cleanse removes; Wounded can't be cleansed
const NAMES := {"poisoned": "Poisoned", "blessed": "Blessed", "hidden": "Hidden", "guarding": "Guarding",
	"focused": "Focused", "shielded": "Shielded", "slowed": "Slowed", "hasted": "Hasted", "grappled": "Grappled",
	"prone": "Prone", "stunned": "Stunned", "blinded": "Blinded", "burning": "Burning", "bleeding": "Bleeding",
	"cursed": "Cursed", "warded": "Warded", "barrier": "Barrier", "reflecting": "Reflecting",
	"invulnerable": "Invulnerable", "wounded": "Wounded", "weakened": "Weakened", "second_wind": "Second Wind",
	"parrying": "Parrying"}
const INVULNERABLE_LOCK_S := 10.0


static func has(fx: Dictionary, id: String) -> bool:
	return fx.has(id)


## The magnitude of status id, or `default` if it's not on or was applied without one.
static func amt(fx: Dictionary, id: String, default := 0.0) -> float:
	if not fx.has(id) or float(fx[id].get("amt", 0.0)) == 0.0:
		return default
	return float(fx[id]["amt"])


## Applies status `id` for `secs` with magnitude `amount`. Returns false if it didn't take (an immunity,
## or a negative status on an Invulnerable holder). `immune`: the holder's immunity tags.
static func apply(fx: Dictionary, id: String, secs: float, amount := 0.0, immune: Array = []) -> bool:
	if id in immune or (id in NEGATIVE and fx.has("invulnerable")):
		return false
	if id == "invulnerable" and fx.has("invulnerable_lock"):
		return false
	if id == "cursed":
		fx.erase("blessed")
	elif id == "blessed":
		fx.erase("cursed")
	var e: Dictionary = fx.get(id, {"left": 0.0, "amt": 0.0})
	e["left"] = maxf(float(e["left"]), secs)
	e["amt"] = maxf(float(e["amt"]), amount)
	fx[id] = e
	return true


## Adds Bleeding stacks of `per_s` HP a second each for `secs` (GDD §8.4): up to `max_stacks`, and past
## that a new stack replaces the one closest to running out.
static func add_bleed(fx: Dictionary, stacks: int, secs: float, per_s: float, max_stacks: int, immune: Array = []) -> bool:
	if "bleeding" in immune or fx.has("invulnerable"):
		return false
	var e: Dictionary = fx.get("bleeding", {"left": 0.0, "amt": 0.0, "stacks": []})
	var list: Array = e["stacks"]
	for i in stacks:
		if list.size() < max_stacks:
			list.append([secs, per_s])
			continue
		var shortest := 0
		for j in range(1, list.size()):
			if float(list[j][0]) < float(list[shortest][0]):
				shortest = j
		list[shortest] = [secs, per_s]
	e["left"] = 0.0
	for s: Array in list:
		e["left"] = maxf(float(e["left"]), float(s[0]))
	fx["bleeding"] = e
	return true


## Runs the holder's statuses for dt seconds. Returns the damage over time they deal in it (before
## Invulnerable and Barrier, which the caller applies through absorb()).
static func tick(fx: Dictionary, dt: float) -> float:
	var dot := 0.0
	for id: String in fx.keys():
		var e: Dictionary = fx[id]
		if id == "bleeding":
			var list: Array = e["stacks"]
			for i in range(list.size() - 1, -1, -1):
				var step := minf(dt, float(list[i][0]))
				dot += float(list[i][1]) * step
				list[i][0] = float(list[i][0]) - dt
				if float(list[i][0]) <= 0.0:
					list.remove_at(i)
			if list.is_empty():
				fx.erase(id)
			continue
		var step := minf(dt, float(e["left"]))
		if id == "poisoned" or id == "burning":
			dot += float(e["amt"]) * step
		e["left"] = float(e["left"]) - dt
		if float(e["left"]) <= 0.0:
			fx.erase(id)
			if id == "invulnerable":
				fx["invulnerable_lock"] = {"left": INVULNERABLE_LOCK_S, "amt": 0.0}
	return dot


## What's left of `dmg` after Invulnerable and Barrier (steps 2 and 8 of the damage order), spending the
## Barrier's pool. Used for damage over time and, after the earlier steps, for hits.
static func absorb(fx: Dictionary, dmg: float) -> float:
	if fx.has("invulnerable"):
		return 0.0
	if fx.has("barrier"):
		var pool := float(fx["barrier"]["amt"])
		var used := minf(pool, dmg)
		dmg -= used
		if pool - used <= 0.0:
			fx.erase("barrier")
		else:
			fx["barrier"]["amt"] = pool - used
	return dmg


## Steps 2–4 of the damage order for a hit of `kind` ("melee" or "ranged", spells counting as ranged):
## "invulnerable" or "warded" if it stops there, "reflected" if it goes back to the attacker, else "".
## Spends a Warded layer.
static func stop_hit(fx: Dictionary, kind: String, rng: RandomNumberGenerator) -> String:
	if fx.has("invulnerable"):
		return "invulnerable"
	if fx.has("parrying"):   # Eye of the Storm: every hit while it lasts
		return "parried"
	if fx.has("reflecting"):
		var covers := String(fx["reflecting"].get("kind", "all"))
		if (covers == "all" or covers == kind) and rng.randf() < float(fx["reflecting"]["amt"]):
			return "reflected"
	if fx.has("warded"):
		fx["warded"]["amt"] = float(fx["warded"]["amt"]) - 1.0
		if float(fx["warded"]["amt"]) <= 0.0:
			fx.erase("warded")
		return "warded"
	return ""


## The multiplier on a hit the holder takes from its statuses (steps 5 and 7): Cursed adds its share,
## Shielded takes its share off.
static func taken_mult(fx: Dictionary) -> float:
	return (1.0 + amt(fx, "cursed")) * (1.0 - amt(fx, "shielded"))


## The multiplier on damage the holder deals: Cursed −15%, Weakened −its share.
static func dealt_mult(fx: Dictionary, curse_dealt: float) -> float:
	return (1.0 - (curse_dealt if fx.has("cursed") else 0.0)) * (1.0 - amt(fx, "weakened"))


## The speed the holder's cooldowns run at: Slowed half, Hasted double (both: normal).
static func cd_speed(fx: Dictionary) -> float:
	return (0.5 if fx.has("slowed") else 1.0) * (2.0 if fx.has("hasted") else 1.0)


## A heal on the holder: Wounded cuts it, and a single heal (not food's heal over time) removes the
## Bleeding stack closest to running out. Returns the amount to add.
static func heal(fx: Dictionary, amount: float, single: bool) -> float:
	if single and fx.has("bleeding"):
		var list: Array = fx["bleeding"]["stacks"]
		var shortest := 0
		for j in range(1, list.size()):
			if float(list[j][0]) < float(list[shortest][0]):
				shortest = j
		list.remove_at(shortest)
		if list.is_empty():
			fx.erase("bleeding")
	return amount * (1.0 - amt(fx, "wounded"))


## Cleanse (and a fall): removes the negative statuses, except Wounded.
static func cleanse(fx: Dictionary) -> void:
	for id in NEGATIVE:
		fx.erase(id)


## The holder's status tags for the party card (STS-02): "Bleeding 2", "Warded 3", "Barrier 12"…
static func tags(fx: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for id: String in fx:
		if not NAMES.has(id):
			continue
		var t: String = NAMES[id]
		match id:
			"bleeding":
				t += " %d" % (fx[id]["stacks"] as Array).size()
			"warded":
				t += " %d" % roundi(float(fx[id]["amt"]))
			"barrier":
				t += " %d" % roundi(float(fx[id]["amt"]))
		out.append(t)
	return out
