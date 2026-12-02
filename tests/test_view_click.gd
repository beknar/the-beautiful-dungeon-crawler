extends GutTest
## Mouse and touch movement on the first-person view (Q-29, ViewClick).

const M := PartyMover.Move
const SIZE := Vector2(1052, 642)


func test_thirds_and_the_bottom_strip() -> void:
	assert_eq(ViewClick.move_for(Vector2(10, 300), SIZE), M.TURN_LEFT)
	assert_eq(ViewClick.move_for(Vector2(1040, 300), SIZE), M.TURN_RIGHT)
	assert_eq(ViewClick.move_for(Vector2(526, 300), SIZE), M.FORWARD)
	assert_eq(ViewClick.move_for(Vector2(526, 600), SIZE), M.BACK, "bottom quarter of the middle")
	assert_eq(ViewClick.move_for(Vector2(10, 600), SIZE), M.TURN_LEFT, "the sides turn at any height")


func test_outside_the_view() -> void:
	assert_eq(ViewClick.move_for(Vector2(-1, 300), SIZE), -1)
	assert_eq(ViewClick.move_for(Vector2(526, 642), SIZE), -1)
