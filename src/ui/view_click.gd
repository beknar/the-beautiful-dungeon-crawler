class_name ViewClick
extends RefCounted
## Mouse and touch movement on the first-person view (Q-29, CTL-05, GDD §15): a click or tap on the
## left third turns left, on the right third turns right, on the bottom quarter of the middle third
## steps back, and anywhere else in the middle third steps forward.

const BACK_SHARE := 0.25   # the bottom quarter of the middle third steps back


## The PartyMover.Move for a click at `p` inside a view of `size` (both in the view's own
## coordinates), or -1 if `p` is outside it.
static func move_for(p: Vector2, size: Vector2) -> int:
	if p.x < 0.0 or p.y < 0.0 or p.x >= size.x or p.y >= size.y:
		return -1
	if p.x < size.x / 3.0:
		return PartyMover.Move.TURN_LEFT
	if p.x >= size.x * 2.0 / 3.0:
		return PartyMover.Move.TURN_RIGHT
	if p.y >= size.y * (1.0 - BACK_SHARE):
		return PartyMover.Move.BACK
	return PartyMover.Move.FORWARD
