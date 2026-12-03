class_name Inventory
extends RefCounted
## The party's items (GDD §11.1, Q-54): each member's pack of 25 slots and 8 equipment slots, the 60
## shared equipment slots, and the party's gold.
##
## - A pack holds anything; its weight counts toward its owner's 240 limit (INV-07). Worn gear doesn't.
## - The shared slots hold only equipment, weigh nothing, and can't be used in a fight (INV-01).
## - Potions, food and ammunition stack to 30, crafting materials to 60 (INV-02).
## - Equipping follows ItemDB.equip_block (INV-08). A two-handed weapon empties the Off Hand into the
##   pack and locks it.
##
## A place is a Dictionary: {"where": "pack" | "worn" | "shared", "member": i, "slot": int or slot name}.
## move() is the one way items change place, for every drag and drop (INV-04).

class Stack:
	var id: String
	var count: int
	var rarity: int

	func _init(p_id: String, p_count: int = 1, p_rarity: int = 0) -> void:
		id = p_id
		count = p_count
		rarity = p_rarity

	func same_kind(o: Stack) -> bool:
		return o != null and o.id == id and o.rarity == rarity


var db: ItemDB
var classes: Array[String] = []   # each member's class, for the gear limits
var packs: Array = []             # per member: Array of Stack or null, pack_slots long
var worn: Array = []              # per member: Dictionary slot name -> Stack
var shared: Array = []            # Stack or null, shared_slots long
var gold := 0


func _init(p_db: ItemDB, p_classes: Array) -> void:
	db = p_db
	for cls in p_classes:
		classes.append(String(cls))
		var pack: Array = []
		pack.resize(int(db.rules["pack_slots"]))
		packs.append(pack)
		worn.append({})
	shared.resize(int(db.rules["shared_slots"]))


## A new member (a recruit, PTY-04): an empty pack and no gear yet. Returns their index.
func add_member(cls: String) -> int:
	classes.append(cls)
	var pack: Array = []
	pack.resize(int(db.rules["pack_slots"]))
	packs.append(pack)
	worn.append({})
	return classes.size() - 1


static func pack_at(member: int, slot: int) -> Dictionary:
	return {"where": "pack", "member": member, "slot": slot}


static func worn_at(member: int, slot: String) -> Dictionary:
	return {"where": "worn", "member": member, "slot": slot}


static func shared_at(slot: int) -> Dictionary:
	return {"where": "shared", "member": -1, "slot": slot}


## The stack at a place, or null.
func at(place: Dictionary) -> Stack:
	match String(place["where"]):
		"pack":
			return packs[int(place["member"])][int(place["slot"])]
		"worn":
			return worn[int(place["member"])].get(String(place["slot"]))
		"shared":
			return shared[int(place["slot"])]
	return null


func _put(place: Dictionary, s: Stack) -> void:
	match String(place["where"]):
		"pack":
			packs[int(place["member"])][int(place["slot"])] = s
		"worn":
			if s == null:
				worn[int(place["member"])].erase(String(place["slot"]))
			else:
				worn[int(place["member"])][String(place["slot"])] = s
		"shared":
			shared[int(place["slot"])] = s


## Adds `count` of an item to a member's pack, filling stacks of it first, then empty slots. Returns
## how many didn't fit.
func add(member: int, id: String, count: int = 1, rarity: int = 0) -> int:
	var left := count
	var cap := db.stack_max(id)
	var pack: Array = packs[member]
	for s: Stack in pack:
		if left > 0 and s != null and s.id == id and s.rarity == rarity and s.count < cap:
			var n := mini(left, cap - s.count)
			s.count += n
			left -= n
	for i in pack.size():
		if left <= 0:
			break
		if pack[i] == null:
			var n := mini(left, cap)
			pack[i] = Stack.new(id, n, rarity)
			left -= n
	return left


## Puts one piece of equipment in the first empty shared slot (INV-01; found loot). Returns false if
## it isn't equipment or every shared slot is taken. Callers keep it out of fights.
func add_shared(id: String, rarity: int = 0) -> bool:
	if not db.is_equipment(id):
		return false
	for i in shared.size():
		if shared[i] == null:
			shared[i] = Stack.new(id, 1, rarity)
			return true
	return false


## Puts an item straight into an equipment slot (the starting gear). Returns the reason it can't.
func equip_new(member: int, id: String, slot: String, rarity: int = 0) -> String:
	var why := db.equip_block(classes[member], id, slot, _worn_ids(member))
	if why == "":
		worn[member][slot] = Stack.new(id, 1, rarity)
	return why


## Moves what's at `from` to `to` (INV-04): merges with a matching stack there, or swaps with what's
## there. Returns "" on success, or why it can't (nothing changes then). `in_fight` blocks the shared
## slots (INV-01).
func move(from: Dictionary, to: Dictionary, in_fight: bool = false) -> String:
	var s := at(from)
	if s == null:
		return "Nothing there"
	if _same_place(from, to):
		return ""
	if in_fight and (from["where"] == "shared" or to["where"] == "shared"):
		return "Not during a fight"
	var d := at(to)
	if d != null and d.same_kind(s) and d.count < db.stack_max(s.id):   # merge into the stack there
		var n := mini(s.count, db.stack_max(s.id) - d.count)
		d.count += n
		s.count -= n
		if s.count <= 0:
			_put(from, null)
		return ""
	var why := _can_hold(to, s, from)
	if why == "" and d != null:
		why = _can_hold(from, d, to)
	if why != "":
		return why
	_put(from, d)
	_put(to, s)
	# A two-handed weapon arriving in a Main Hand (from either side of a swap) empties that member's
	# Off Hand into their pack; with no room there, the whole move is undone.
	for place: Dictionary in [to, from]:
		if place["where"] != "worn" or String(place["slot"]) != "main_hand":
			continue
		var held := at(place)
		var m := int(place["member"])
		var off_hand := at(worn_at(m, "off_hand"))
		if held == null or off_hand == null or not db.two_handed(held.id):
			continue
		var free := _free_pack_slot(m, {})
		if free < 0:
			_put(to, d)
			_put(from, s)
			return "No room in the pack for the Off Hand item"
		_put(worn_at(m, "off_hand"), null)
		packs[m][free] = off_hand
	return ""


## Gives the stack at `from` to a member: into their pack, merging first (a drop on a party card).
## Returns "" or why not; if only part fits, the rest stays where it was.
func give(from: Dictionary, member: int, in_fight: bool = false) -> String:
	var s := at(from)
	if s == null:
		return "Nothing there"
	if in_fight and from["where"] == "shared":
		return "Not during a fight"
	if from["where"] == "pack" and int(from["member"]) == member:
		return ""
	var left := add(member, s.id, s.count, s.rarity)
	if left == s.count:
		return "%s's pack is full" % classes[member]
	s.count = left
	if left <= 0:
		_put(from, null)
	return ""


## Takes one item from the stack at `place` (using a potion or food).
## The place of the first stack of item `id` in any pack (pack 0 first), or {} if no one carries it.
func find_first(id: String) -> Dictionary:
	for i in packs.size():
		for slot in packs[i].size():
			var s: Stack = packs[i][slot]
			if s != null and s.id == id:
				return pack_at(i, slot)
	return {}


func take_one(place: Dictionary) -> void:
	var s := at(place)
	if s == null:
		return
	s.count -= 1
	if s.count <= 0:
		_put(place, null)


## The weight a member carries in their pack (INV-07); worn gear doesn't count.
func weight(member: int) -> float:
	var w := 0.0
	for s: Stack in packs[member]:
		if s != null:
			w += db.weight(s.id) * s.count
	return w


func weight_limit() -> float:
	return float(db.rules["weight_limit"])


## True if any member is over the weight limit (MOV-11): the whole party slows down.
func encumbered() -> bool:
	for i in packs.size():
		if weight(i) > weight_limit():
			return true
	return false


## The item ids a member wears, by slot.
func _worn_ids(member: int) -> Dictionary:
	var out := {}
	for slot: String in worn[member]:
		out[slot] = (worn[member][slot] as Stack).id
	return out


## Why stack s can't go to `place` (which `other` is about to leave), or "".
func _can_hold(place: Dictionary, s: Stack, other: Dictionary) -> String:
	match String(place["where"]):
		"shared":
			if not db.is_equipment(s.id):
				return "Only equipment goes in the shared slots"
		"worn":
			var m := int(place["member"])
			var ids := _worn_ids(m)
			if other["where"] == "worn" and int(other["member"]) == m:
				ids.erase(String(other["slot"]))
			return db.equip_block(classes[m], s.id, String(place["slot"]), ids)
	return ""


## The first empty slot in a member's pack, not counting `except` (a place about to be filled), or -1.
func _free_pack_slot(member: int, except: Dictionary) -> int:
	var pack: Array = packs[member]
	for i in pack.size():
		if pack[i] == null and not _same_place(except, pack_at(member, i)):
			return i
	return -1


static func _same_place(a: Dictionary, b: Dictionary) -> bool:
	return not a.is_empty() and not b.is_empty() and a["where"] == b["where"] \
		and int(a["member"]) == int(b["member"]) and str(a["slot"]) == str(b["slot"])
