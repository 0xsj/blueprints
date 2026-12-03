extends TestCase
## The physics itself: every test here builds real bodies, lets the engine
## move them and waits. A step is the same sixtieth of a second as in
## play, so what happens here is what a player sees.

## A block that has moved less than this, in metres, has stood still.
const STILL := 0.03


func test_every_level_stands_by_itself() -> void:
	var content := ToppleBench.content()
	var world := ToppleBench.open(content)
	var fell: Array = []
	world.piece_fell.connect(func(piece: int) -> void: fell.append(piece))
	for level in content.levels:
		world.build(level)
		world.wake()
		await SceneHarness.simulate(2.0, ToppleBench.SPEED)
		var moved := world.most_moved(level)
		check(moved < STILL, "%s moved %.3f m with nothing thrown at it" % [level["id"], moved])
	check(fell.is_empty(), "and nothing fell off: %s" % [fell])
	SceneHarness.close(world)


func test_a_ball_that_misses_comes_to_rest_with_nothing_fallen() -> void:
	var content := ToppleBench.content()
	var world := ToppleBench.open(content)
	# As far to one side as a ball goes, and as hard: past the first level.
	var played := await ToppleBench.play(world, content, 0, [Vector2(1.0, 1.0)])
	check_eq(played.state, ToppleRound.State.AIMING, "another throw is waited for")
	check_eq(played.gold_left, 1)
	check(not world.is_moving())
	check(world.ball() == null, "the ball is taken away")
	check(world.most_moved(played.level) < STILL)
	SceneHarness.close(world)


func test_the_ball_takes_the_path_the_dots_show() -> void:
	var content := ToppleBench.content()
	var world := ToppleBench.open(content)
	var velocity := ToppleAim.velocity(content, 1.0, 1.0)
	world.throw(velocity)
	await SceneHarness.simulate(0.5, ToppleBench.SPEED)
	var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
	var expected := ToppleAim.path(content.throw_from, velocity, gravity, 0.5, 1)[0]
	var actual := world.ball().position
	check(actual.distance_to(expected) < 0.25, "ball at %s, dots at %s" % [actual, expected])
	SceneHarness.close(world)


func test_a_block_pushed_off_the_table_is_reported_once() -> void:
	var content := ToppleBench.content()
	var world := ToppleBench.open(content)
	var level := content.levels[0]
	world.build(level)
	var fell: Array = []
	world.piece_fell.connect(func(piece: int) -> void: fell.append(piece))
	var gold := (level["pieces"] as Array).size() - 1
	world.piece(gold).position = Vector3(content.table_width, 1.0, 0.0)
	world.piece(gold).sleeping = false
	await SceneHarness.simulate(3.0, ToppleBench.SPEED)
	check_eq(fell, [gold])
	check(world.piece(gold) == null, "and it is taken away once it is far below")
	SceneHarness.close(world)


## The throws written beside each level as its solution do clear it, within
## its par, so a level cannot be shipped that three stars cannot be won on.
func test_every_levels_solution_clears_it_within_par() -> void:
	var content := ToppleBench.content()
	var world := ToppleBench.open(content)
	for index in content.levels.size():
		var level := content.levels[index]
		var played := await ToppleBench.play(world, content, index, level["solution"])
		check_eq(played.state, ToppleRound.State.WON, "%s is cleared" % level["id"])
		check(played.balls_thrown() <= int(level["par"]), "%s within par" % level["id"])
	SceneHarness.close(world)
