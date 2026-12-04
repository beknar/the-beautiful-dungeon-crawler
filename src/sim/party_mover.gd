class_name PartyMover
extends RefCounted
## The party's place on the grid: one tile per step, 90° turns, strafing, blocked moves (MOV-01..05).
## The party moves as one unit with its own move cooldown, the step duration STEP_CD_S (TIM-04).
## A command given while a step or turn is still playing is buffered (one deep, the latest wins) and
## runs as soon as the current one ends, so input is never lost mid-tile (MOV-04).

enum Move { FORWARD, BACK, STRAFE_LEFT, STRAFE_RIGHT, TURN_LEFT, TURN_RIGHT }

const NONE := -1

var map: FloorMap
var pos: Vector2i
var facing: int
var step_s: float
var busy := 0.0          # seconds left of the current step or turn
var from_pos: Vector2i   # where the current step started, for the view to animate
var from_facing: int
var buffered := NONE
var events: Array[Dictionary] = []   # {type, text}; drained by WorldSim into the message log
var occupied: Dictionary = {}        # tile -> name of a creature standing there; kept by GridCombat


func _init(p_map: FloorMap, p_step_s: float) -> void:
	map = p_map
	pos = map.start
	facing = map.start_facing
	from_pos = pos
	from_facing = facing
	step_s = p_step_s


func ahead() -> Vector2i:
	return pos + FloorMap.DIRS[facing]


## Takes a movement command. Returns true if it started or was buffered. `lead_s` is how far real
## time already is into the current tick: the move then lasts that much longer in ticks, so its
## animation (progress() with the same lead) starts at 0 and runs a smooth STEP_CD_S.
func command(m: int, lead_s: float = 0.0) -> bool:
	if busy > 0.0:
		buffered = m
		return true
	return _start(m, lead_s)


## Advances the move cooldown by dt seconds of unpaused time. Returns true if the party's tile or
## facing changed (a buffered move started).
func tick(dt: float) -> bool:
	if busy <= 0.0:
		return false
	busy = maxf(0.0, busy - dt)
	if busy > 1e-9:
		return false
	busy = 0.0
	from_pos = pos
	from_facing = facing
	if buffered == NONE:
		return false
	var m := buffered
	buffered = NONE
	return _start(m)


## How far the current step or turn has played, from 0 to 1 (1 when idle). `extra_s` is game time
## since the last tick (GameClock.alpha() × tick), so a view can animate smoothly between ticks.
func progress(extra_s: float = 0.0) -> float:
	if step_s <= 0.0 or busy <= 0.0:
		return 1.0
	return clampf(1.0 - (busy - extra_s) / step_s, 0.0, 1.0)


func _start(m: int, lead_s: float = 0.0) -> bool:
	match m:
		Move.TURN_LEFT, Move.TURN_RIGHT:
			from_pos = pos
			from_facing = facing
			facing = (facing + (3 if m == Move.TURN_LEFT else 1)) % 4
			busy = step_s + lead_s
			return true
	var dir := _move_dir(m)
	var to := pos + FloorMap.DIRS[dir]
	if occupied.has(to):
		events.append({"type": "bump_creature", "pos": to, "text": "A %s blocks the way." % occupied[to]})
		return false
	match map.get_tile(to):
		FloorMap.Tile.WALL, FloorMap.Tile.SECRET:   # a hidden secret door is wall until found (TIL-02)
			events.append({"type": "bump", "text": "A wall blocks the way."})
			return false
		FloorMap.Tile.DOOR_CLOSED:
			events.append({"type": "bump", "text": "The door is closed."})
			return false
		FloorMap.Tile.SHRINE:   # DGN-09: a pillar; face it and press Space to use it
			events.append({"type": "bump", "text": "A shrine stands here."})
			return false
		FloorMap.Tile.OBJECT:   # a quest NPC or thing: face it and press Space (QST-01)
			events.append({"type": "bump", "text": "Someone or something is in the way."})
			return false
	from_pos = pos
	from_facing = facing
	pos = to
	busy = step_s + lead_s
	match map.get_tile(pos):
		FloorMap.Tile.STAIRS_DOWN:
			events.append({"type": "stairs", "text": "Stairs lead down."})
		FloorMap.Tile.STAIRS_UP:
			events.append({"type": "stairs_up", "text": "Stairs lead up."})
	return true


func _move_dir(m: int) -> int:
	match m:
		Move.BACK:
			return (facing + 2) % 4
		Move.STRAFE_LEFT:
			return (facing + 3) % 4
		Move.STRAFE_RIGHT:
			return (facing + 1) % 4
	return facing


## Opens or closes the door on the tile ahead (GDD §5: interactions target the tile ahead).
## Refused while a step or turn is playing, so the view and the sim agree on which tile is ahead and
## a door can't close on a party still leaving it. Returns true if something happened.
func interact() -> bool:
	if busy > 0.0:
		return false
	var p := ahead()
	match map.get_tile(p):
		FloorMap.Tile.DOOR_CLOSED:
			map.set_tile(p, FloorMap.Tile.DOOR_OPEN)
			events.append({"type": "door", "text": "The door opens."})
			return true
		FloorMap.Tile.DOOR_OPEN:
			if occupied.has(p):   # someone is standing in the doorway
				events.append({"type": "door", "text": "A %s is in the way." % occupied[p]})
				return false
			map.set_tile(p, FloorMap.Tile.DOOR_CLOSED)
			events.append({"type": "door", "text": "The door closes."})
			return true
	return false
