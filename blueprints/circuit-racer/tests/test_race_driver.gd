extends TestCase
## The driver, and through it the tracks: each can be driven round and
## won, and none by a car nobody steers.

const DATA_PATH := "res://data/race.json"
const Small := preload("res://tests/test_race_definitions.gd")
const TPS := RaceRun.TICKS_PER_SECOND


func _content() -> RaceDefinitions:
	return RaceDefinitions.load_file(DATA_PATH).value()


func test_the_driver_places_on_every_track_and_stays_on_it() -> void:
	var content := _content()
	for index in content.tracks.size():
		var run := RaceRun.create(content, index)
		run.drive_itself(true)
		var off := 0
		for tick in TPS * 300:
			if run.is_over:
				break
			run.step()
			off += 0 if run.player()["on_track"] else 1
		var id: StringName = run.track["id"]
		check(run.player()["finished"] > 0, "%s is finished" % id)
		check(run.place_of(run.player()) <= 2, "%s: first or second from the back" % id)
		check(off < TPS, "%s: on the track all but a moment: %d ticks off" % [id, off])
		for car in run.cars:
			check(int(car["lap"]) >= run.laps() - 1, "%s: %s kept up" % [id, car["id"]])


func test_a_car_nobody_steers_does_not_finish() -> void:
	var content := _content()
	for index in content.tracks.size():
		var run := RaceRun.create(content, index)
		for tick in TPS * 300:
			if run.is_over:
				break
			run.step()
		check(run.is_over, "%s is called off" % run.track["id"])
		check_eq(run.player()["finished"], -1)
		check_eq(run.stars(), 0)


func test_the_driver_steers_at_the_line_ahead_and_brakes_for_a_bend() -> void:
	var content := Small.content()
	var track := content.tracks[0]
	var along := RaceDefinitions.direction(track, 8)
	var car := {
		"id": &"x",
		"at": RaceDefinitions.point(track, 5),
		"heading": along,
		"speed": 5.0,
		"nearest": 5,
		"pace": 1.0,
	}
	var wants := RaceDriver.drive(content, track, car)
	check_near(wants["steer"], 0.0, 0.35, "pointing along the track, it holds its line")
	check(not wants["brake"])
	car["heading"] = along - 0.7
	check(RaceDriver.drive(content, track, car)["steer"] > 0.5, "pointing left, it steers right")
	car["heading"] = along + 0.7
	check(RaceDriver.drive(content, track, car)["steer"] < -0.5)
	car["heading"] = along
	car["speed"] = 60.0
	check(RaceDriver.drive(content, track, car)["brake"], "far too fast for the bend coming")


func test_the_driver_goes_round_a_car_close_ahead() -> void:
	var content := Small.content()
	var track := content.tracks[0]
	var car := {
		"id": &"x",
		"at": RaceDefinitions.point(track, 5),
		"heading": 0.0,
		"speed": 15.0,
		"nearest": 5,
		"pace": 1.0,
	}
	var other := car.duplicate()
	other["id"] = &"y"
	other["at"] = car["at"] + Vector2(6.0, 0.0)
	var others: Array[Dictionary] = [car, other]
	var alone: float = RaceDriver.drive(content, track, car)["steer"]
	var behind: float = RaceDriver.drive(content, track, car, others)["steer"]
	check(absf(behind - alone) > 0.2, "it aims to one side: %.2f against %.2f" % [behind, alone])
	other["at"] = car["at"] + Vector2(-6.0, 0.0)
	check_near(
		RaceDriver.drive(content, track, car, others)["steer"], alone, 1e-9, "not for one behind"
	)
