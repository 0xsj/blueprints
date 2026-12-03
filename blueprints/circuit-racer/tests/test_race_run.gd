extends TestCase

const Small := preload("res://tests/test_race_definitions.gd")
const TPS := RaceRun.TICKS_PER_SECOND
const DATA_PATH := "res://data/race.json"


## The small square track: two laps, one slow rival, a second's countdown.
func _run() -> RaceRun:
	return RaceRun.create(Small.content(), 0)


func _steps(run: RaceRun, seconds: float) -> void:
	for step in int(round(seconds * TPS)):
		run.step()


func _kinds(run: RaceRun) -> Array:
	return run.events.recent().map(func(entry: Dictionary) -> StringName: return entry["kind"])


func test_the_cars_wait_on_the_grid_behind_the_line() -> void:
	var run := _run()
	check_eq(run.cars.size(), 2)
	check_eq(run.cars[0]["id"], &"slow")
	check_eq(run.player()["id"], &"player")
	var line: PackedVector2Array = run.track["line"]
	for car in run.cars:
		check(int(car["nearest"]) > line.size() / 2, "%s is behind the line" % car["id"])
		check_eq(car["lap"], -1)
		check(car["on_track"])
	check(run.cars[0]["nearest"] > run.player()["nearest"], "the player starts at the back")
	check_eq(run.place_of(run.player()), 2)
	check_near(run.countdown_left(), 1.0)
	_steps(run, 0.9)
	check_near(run.player()["speed"], 0.0, 1e-9, "nobody moves until the start")
	check_near(run.seconds(), 0.0)
	_steps(run, 0.2)
	check(run.player()["speed"] > 0.0)
	check_eq(_kinds(run), [&"go"])
	check_near(run.countdown_left(), 0.0)


func test_a_car_gathers_speed_up_to_its_most() -> void:
	var run := RaceRun.create(Small.content(), 1)
	_steps(run, 2.0)
	check_near(run.player()["speed"], 10.0, 0.3, "ten metres a second each second")
	run.player()["speed"] = 19.95
	_steps(run, 0.1)
	check_near(run.player()["speed"], 20.0, 0.01, "and no faster than flat out")


func test_steering_turns_the_car_and_costs_speed() -> void:
	var run := RaceRun.create(Small.content(), 1)
	_steps(run, 3.0)
	var heading: float = run.player()["heading"]
	run.steer(1.0)
	_steps(run, 0.5)
	check_near(wrapf(run.player()["heading"] - heading, -PI, PI), 1.0, 0.02, "two radians a second")
	check(run.player()["speed"] < 20.0, "and the corner took some speed")
	run.steer(-5.0)
	_steps(run, 0.5)
	check_near(wrapf(run.player()["heading"] - heading, -PI, PI), 0.0, 0.02, "held to full lock")
	run.steer(NAN)
	var before: float = run.player()["heading"]
	_steps(run, 0.5)
	check_near(run.player()["heading"], before, 1e-9, "what is not a number is straight on")


func test_the_brake_slows_the_car_to_a_stop() -> void:
	var run := _run()
	_steps(run, 1.5)
	run.player()["speed"] = 20.0
	run.brake(true)
	_steps(run, 0.5)
	check_near(run.player()["speed"], 10.0, 0.5)
	_steps(run, 1.0)
	check_near(run.player()["speed"], 0.0)
	run.brake(false)
	_steps(run, 0.5)
	check(run.player()["speed"] > 0.0)


func test_grass_slows_a_car_down() -> void:
	var run := RaceRun.create(Small.content(), 1)
	run.steer(1.0)
	_steps(run, 1.6)
	run.steer(0.0)
	_steps(run, 3.0)
	check(not run.player()["on_track"], "it drove off the side")
	check_near(run.player()["speed"], 20.0 * 0.4, 0.01, "to two fifths of flat out")


func test_a_car_that_drives_itself_laps_and_finishes() -> void:
	var run := _run()
	run.drive_itself(true)
	var laps := 0
	for second in 120:
		_steps(run, 1.0)
		laps = maxi(laps, run.player()["lap"])
		if run.is_over:
			break
	check(run.is_over)
	check_eq(run.player()["lap"], 2)
	check(run.player()["finished"] > 0)
	check_eq(run.place_of(run.player()), 1, "past the slow rival")
	check_eq(run.stars(), 3)
	check(run.player()["best_lap"] > 5.0)
	var said := run.events.recent().filter(
		func(entry: Dictionary) -> bool: return entry.get("car") == &"player"
	)
	check_eq(
		said.map(func(entry: Dictionary) -> StringName: return entry["kind"]),
		[&"lap", &"lap", &"finished"]
	)
	check_eq(said[0]["lap"], 1)
	check_eq(_kinds(run).back(), &"over")
	var tick := run.tick
	run.step()
	check_eq(run.tick, tick, "nothing moves once it is over")


func test_which_lap_and_place_a_car_is_at() -> void:
	var run := _run()
	check_eq(run.lap_of(run.player()), 1, "the first lap, even before the line")
	run.player()["lap"] = 1
	check_eq(run.lap_of(run.player()), 2)
	check_eq(run.place_of(run.player()), 1, "a lap ahead")
	check_eq(run.place_of(run.cars[0]), 2)
	run.player()["lap"] = 5
	check_eq(run.lap_of(run.player()), 2, "never more than there are")
	run.cars[0]["finished"] = 100
	check_eq(run.place_of(run.cars[0]), 1, "whoever has finished is ahead of whoever has not")


func test_a_player_who_does_not_finish_is_not_waited_for_for_ever() -> void:
	var content := Small.content()
	content.rival(&"slow")["pace"] = 1.0
	var run := RaceRun.create(content, 0)
	run.brake(true)
	for second in 200:
		_steps(run, 1.0)
		if run.is_over:
			break
	check(run.is_over)
	check_eq(run.player()["finished"], -1)
	check(run.cars[0]["finished"] > 0)
	check_eq(run.stars(), 0)
	check_eq(run.events.recent().back()["place"], 2)
	var waited := (run.tick - int(run.cars[0]["finished"])) / TPS
	check_eq(waited, RaceRun.WAIT_SECONDS)


func test_a_race_alone_ends_at_its_time_limit() -> void:
	var content := Small.content()
	content.tracks[1]["time_limit"] = 12.0
	var run := RaceRun.create(content, 1)
	run.brake(true)
	_steps(run, 14.0)
	check(run.is_over)
	check_eq(run.stars(), 0)


func test_two_cars_do_not_sit_on_top_of_each_other() -> void:
	var run := _run()
	_steps(run, 1.5)
	run.player()["at"] = run.cars[0]["at"] + Vector2(0.4, 0.0)
	run.step()
	var apart: float = (run.player()["at"] as Vector2).distance_to(run.cars[0]["at"])
	check(apart >= run.content.car_radius * 2.0 - 0.3, "pushed apart: %.2f" % apart)
	check(_kinds(run).has(&"bumped"))


func test_stars_go_by_place() -> void:
	var content: RaceDefinitions = RaceDefinitions.load_file(DATA_PATH).value()
	var run := RaceRun.create(content, 0)
	check_eq(run.stars(), 0, "none before the end")
	run.is_over = true
	run.player()["finished"] = 500
	check_eq(run.stars(), 3)
	run.cars[0]["finished"] = 400
	check_eq(run.stars(), 2)
	run.cars[1]["finished"] = 401
	check_eq(run.stars(), 1)
	run.cars[2]["finished"] = 402
	check_eq(run.stars(), 0, "fourth wins nothing")


func test_the_same_steering_drives_the_same_race() -> void:
	var content: RaceDefinitions = RaceDefinitions.load_file(DATA_PATH).value()
	var first := RaceRun.create(content, 2)
	var second := RaceRun.create(content, 2)
	for run: RaceRun in [first, second]:
		run.drive_itself(true)
		_steps(run, 30.0)
	check(first.player()["nearest"] != first.cars[0]["nearest"])
	check_eq(first.cars, second.cars)
