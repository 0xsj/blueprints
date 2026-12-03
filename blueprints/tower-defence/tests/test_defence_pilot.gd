extends TestCase
## The pilot, and through it the levels: each can be held by a plain plan,
## and none by building nothing.

const DATA_PATH := "res://data/defence.json"
const MOST_TICKS := DefenceGame.TICKS_PER_SECOND * 900


func _content() -> DefenceDefinitions:
	return DefenceDefinitions.load_file(DATA_PATH).value()


func test_the_pilot_holds_every_level() -> void:
	var content := _content()
	for index in content.levels.size():
		var game := DefenceGame.create(content, index)
		DefencePilot.new().play(game, MOST_TICKS)
		check(game.is_won, "%s is held" % game.level["id"])
		check(game.stars() >= 1)
		check_eq(game.waves_sent, game.wave_count())


func test_nobody_holds_a_level_by_building_nothing() -> void:
	var content := _content()
	for index in content.levels.size():
		var game := DefenceGame.create(content, index)
		var idle := DefencePilot.new()
		idle.builds = false
		idle.play(game, MOST_TICKS)
		check(game.is_lost, "%s falls with no towers" % game.level["id"])
		check(game.tower_squares().is_empty())


func test_the_first_level_is_held_with_most_of_its_lives() -> void:
	var game := DefenceGame.create(_content(), 0)
	DefencePilot.new().play(game, MOST_TICKS)
	check(game.stars() >= 2, "a plain plan wins two stars at least on the first level")


func test_the_pilot_builds_in_the_order_it_is_given() -> void:
	var content := _content()
	var game := DefenceGame.create(content, 0)
	game.gold = 10000
	var pilot := DefencePilot.new()
	pilot.plan = [&"frost", &"arrow"]
	pilot.spend(game)
	var squares := game.tower_squares()
	check(squares.size() >= 3)
	check_eq(game.tower_at(squares[0])["kind"], &"frost")
	check_eq(game.tower_at(squares[1])["kind"], &"arrow")
	check_eq(game.tower_at(squares[2])["kind"], &"frost")
	var raised := 0
	for at in squares:
		raised += game.tower_at(at)["level"]
	check(raised > 0, "with gold to spare it upgrades")
	for at in squares:
		var near := false
		for step: Vector2i in game.level["path"]:
			near = near or Vector2(at).distance_to(Vector2(step)) <= 3.0
		check(near, "every tower can reach the path")
