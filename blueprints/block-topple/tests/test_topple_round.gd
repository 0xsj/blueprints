extends TestCase

const Small := preload("res://tests/test_topple_definitions.gd")


func _content() -> ToppleDefinitions:
	return ToppleDefinitions.from_dictionary(Small.small()).value()


## The first small level: piece 0 is wood, 1 is gold, 2 is blue; 2 balls.
func _round() -> ToppleRound:
	return ToppleRound.create(_content(), 0)


func _kinds(played: ToppleRound) -> Array:
	return played.events.recent().map(func(entry: Dictionary) -> StringName: return entry["kind"])


func test_a_round_begins_with_the_levels_balls_and_gold() -> void:
	var played := _round()
	check_eq(played.state, ToppleRound.State.AIMING)
	check_eq(played.balls_left, 2)
	check_eq(played.gold_left, 1)
	check_eq(played.balls_thrown(), 0)
	check_eq(played.stars(), 0, "no stars before it is won")
	check_eq(ToppleRound.create(_content(), 99).level_index, 1, "a level past the end is the last")


func test_a_throw_takes_a_ball_and_gives_its_velocity() -> void:
	var played := _round()
	var thrown := played.throw(0.0, 1.0)
	check(thrown.is_ok())
	check_near((thrown.value() as Vector3).length(), played.content.most_speed, 0.001)
	check_eq(played.balls_left, 1)
	check_eq(played.state, ToppleRound.State.MOVING)
	check_eq(played.throw(0.0, 1.0).code(), &"moving", "one throw at a time")
	check_eq(played.balls_left, 1)


func test_an_aim_that_is_not_one_is_refused() -> void:
	var played := _round()
	for aim: Vector2 in [Vector2(1.5, 0.5), Vector2(0, -0.1), Vector2(0, 1.2), Vector2(NAN, 0.5)]:
		check_eq(played.throw(aim.x, aim.y).code(), &"bad_aim", str(aim))
	check_eq(played.throw(0.0, INF).code(), &"bad_aim")
	check_eq(played.balls_left, 2, "and costs no ball")


func test_knocking_off_the_gold_wins_when_everything_is_at_rest() -> void:
	var played := _round()
	played.throw(0.0, 0.5)
	played.piece_fell(1)
	check_eq(played.gold_left, 0)
	check_eq(played.state, ToppleRound.State.MOVING, "not decided until the blocks are still")
	played.came_to_rest()
	check_eq(played.state, ToppleRound.State.WON)
	check_eq(played.stars(), 3, "within par")
	check_eq(_kinds(played), [&"thrown", &"fell", &"won"])
	check_eq(played.throw(0.0, 0.5).code(), &"over")


func test_stars_fall_with_each_ball_over_par() -> void:
	var content := _content()
	content.levels[0]["balls"] = 4
	for thrown: int in [1, 2, 3, 4]:
		var played := ToppleRound.create(content, 0)
		for ball in thrown:
			played.throw(0.0, 0.5)
			if ball == thrown - 1:
				played.piece_fell(1)
			played.came_to_rest()
		check_eq(played.stars(), [3, 2, 1, 1][thrown - 1], "%d balls" % thrown)


func test_a_miss_leaves_another_throw_until_the_balls_run_out() -> void:
	var played := _round()
	played.throw(0.0, 0.5)
	played.came_to_rest()
	check_eq(played.state, ToppleRound.State.AIMING)
	played.throw(0.0, 0.5)
	played.piece_fell(0)
	played.came_to_rest()
	check_eq(played.state, ToppleRound.State.LOST)
	check_eq(played.events.recent().back()["reason"], &"no_balls")
	check_eq(played.stars(), 0)


func test_the_last_ball_can_still_win() -> void:
	var played := _round()
	played.throw(0.0, 0.5)
	played.came_to_rest()
	played.throw(0.0, 0.5)
	played.piece_fell(1)
	played.came_to_rest()
	check_eq(played.state, ToppleRound.State.WON)
	check_eq(played.stars(), 2)


func test_a_blue_block_falling_loses_even_with_the_gold_gone() -> void:
	var played := _round()
	played.throw(0.0, 0.5)
	played.piece_fell(1)
	played.piece_fell(2)
	played.came_to_rest()
	check_eq(played.state, ToppleRound.State.LOST)
	check_eq(played.keeps_lost, 1)
	check_eq(played.events.recent().back()["reason"], &"keep_fell")


func test_a_block_falls_once_and_strangers_are_ignored() -> void:
	var played := _round()
	played.throw(0.0, 0.5)
	played.piece_fell(1)
	played.piece_fell(1)
	played.piece_fell(-1)
	played.piece_fell(40)
	check_eq(played.gold_left, 0)
	check(played.has_fallen(1) and not played.has_fallen(0))
	check_eq(_kinds(played), [&"thrown", &"fell"])
	played.came_to_rest()
	played.piece_fell(2)
	check_eq(played.keeps_lost, 0, "nothing counts after the end")
	played.came_to_rest()
	check_eq(played.state, ToppleRound.State.WON)


func test_coming_to_rest_without_a_throw_changes_nothing() -> void:
	var played := _round()
	played.came_to_rest()
	check_eq(played.state, ToppleRound.State.AIMING)
	check_eq(played.events.total, 0)
