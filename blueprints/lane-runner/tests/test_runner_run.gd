extends TestCase

const DATA_PATH := "res://data/runner.json"
const CELL := RunnerDefinitions.Cell


## Content whose track is one chunk over and over, so a test knows what is
## coming: rows 8 metres apart from 16 metres on, at a steady 8 metres a
## second, which is a row a second.
func _content(rows: Array, extra: Dictionary = {}) -> RunnerDefinitions:
	var data := {
		"track": {"row_spacing": 8.0, "start_clear": 16.0, "chunk_gap": 0},
		"runner": {"start_speed": 8.0, "max_speed": 8.0, "speed_gain": 0.0},
		"chunks": [{"id": "only", "rows": rows}],
	}
	data.merge(extra, true)
	var loaded := RunnerDefinitions.from_dictionary(data)
	check(loaded.is_ok(), loaded.message())
	return loaded.value()


func _run(rows: Array, extra: Dictionary = {}) -> RunnerRun:
	return RunnerRun.create(_content(rows, extra), 1)


func _step(run: RunnerRun, ticks: int) -> void:
	for tick in ticks:
		run.step()


func _kinds(run: RunnerRun) -> Array:
	return run.events.recent().map(func(entry: Dictionary) -> StringName: return entry["kind"])


func test_a_run_starts_in_the_middle_with_track_ahead() -> void:
	var run := _run(["..."])
	check_eq(run.lane, 1)
	check_near(run.across, 1.0)
	check_eq(run.score(), 0)
	check(not run.is_over)
	check_eq(run.ended_by, -1)
	var rows := run.rows()
	check_near(rows[0]["at"], 16.0)
	check_near(rows[1]["at"], 24.0)
	check(rows[-1]["at"] >= RunnerRun.AHEAD - 8.0, "the track is laid well ahead")


func test_the_runner_never_stops() -> void:
	var run := _run(["..."])
	_step(run, 60)
	check_near(run.distance, 8.0, 1e-6, "a second at 8 metres a second")
	check_eq(run.tick, 60)
	check_eq(run.score(), 8, "a point a metre")


func test_steering_crosses_one_lane_at_a_time_and_stops_at_the_edge() -> void:
	var run := _run(["..."])
	check(run.steer(-1).is_ok())
	check_eq(run.lane, 0)
	check(run.across > 0.0, "it takes a moment to get there")
	_step(run, 20)
	check_near(run.across, 0.0)
	check_eq(run.steer(-1).code(), RunnerRun.EDGE)
	check_eq(run.steer(0).code(), RunnerRun.EDGE)
	check(run.steer(5).is_ok(), "any push to the right is one lane")
	check_eq(run.lane, 1)


func test_a_block_ends_the_run() -> void:
	var run := _run([".#."])
	_step(run, 121)
	check(run.is_over)
	check_eq(run.ended_by, CELL.BLOCK)
	check(_kinds(run).has(&"hit"))
	var stopped_at := run.distance
	run.step()
	check_near(run.distance, stopped_at, 1e-9, "nothing moves after the end")
	check_eq(run.steer(1).code(), RunnerRun.OVER)
	check_eq(run.jump().code(), RunnerRun.OVER)
	check_eq(run.slide().code(), RunnerRun.OVER)


func test_changing_lane_avoids_a_block() -> void:
	var run := _run([".#."])
	run.steer(1)
	_step(run, 121)
	check(not run.is_over)


func test_a_hurdle_is_jumped() -> void:
	var grounded := _run(["---"])
	_step(grounded, 121)
	check_eq(grounded.ended_by, CELL.HURDLE)
	var jumper := _run(["---"])
	_step(jumper, 100)
	check(jumper.jump().is_ok())
	check_eq(jumper.jump().code(), RunnerRun.IN_THE_AIR)
	_step(jumper, 18)
	check(jumper.is_airborne() and jumper.height() > 1.0, "near the top of the jump")
	_step(jumper, 3)
	check(not jumper.is_over, "over the hurdle")
	_step(jumper, 20)
	check(not jumper.is_airborne())
	check_near(jumper.height(), 0.0)


func test_a_jump_taken_too_early_comes_down_on_the_hurdle() -> void:
	var run := _run(["---"])
	_step(run, 80)
	run.jump()
	_step(run, 41)
	check_eq(run.ended_by, CELL.HURDLE)


func test_a_beam_is_slid_under() -> void:
	var upright := _run(["==="])
	_step(upright, 121)
	check_eq(upright.ended_by, CELL.BEAM)
	var jumper := _run(["==="])
	_step(jumper, 100)
	jumper.jump()
	_step(jumper, 21)
	check_eq(jumper.ended_by, CELL.BEAM, "a jump does not clear a beam")
	var slider := _run(["==="])
	_step(slider, 100)
	check(slider.slide().is_ok())
	check(slider.is_sliding())
	_step(slider, 21)
	check(not slider.is_over)
	_step(slider, 30)
	check(not slider.is_sliding(), "and gets up again")


func test_sliding_in_the_air_comes_straight_down() -> void:
	var run := _run(["..."])
	run.jump()
	_step(run, 10)
	check(run.height() > 0.0)
	run.slide()
	check(not run.is_airborne())
	check(run.is_sliding())
	check(run.jump().is_ok(), "and a jump ends a slide")
	check(not run.is_sliding())


func test_coins_are_picked_up_in_the_runner_s_lane() -> void:
	var run := _run(["ooo"])
	_step(run, 121)
	check_eq(run.coins, 1)
	check_eq(run.score(), 16 + 5, "the metres and the coin")
	var first: Array = run.rows()[0]["cells"]
	check_eq(first, [CELL.COIN, CELL.EMPTY, CELL.COIN], "the one taken is gone")
	var entry: Dictionary = run.events.recent()[-1]
	check_eq(entry["kind"], &"coin")
	check_eq(entry["lane"], 1)
	check_eq(entry["row"], 0)


func test_a_magnet_draws_in_every_lane_for_a_while() -> void:
	var rows := [".M.", "ooo", "ooo", "...", "...", "...", "...", "...", "...", "...", "...", "..."]
	var run := _run(rows, {"pickups": {"magnet_seconds": 1.5}})
	_step(run, 121)
	check(run.magnet_seconds() > 1.4)
	_step(run, 60)
	check_eq(run.coins, 3, "all three of the next row")
	_step(run, 60)
	check_near(run.magnet_seconds(), 0.0)
	check(_kinds(run).has(&"magnet_ended"))
	check_eq(run.coins, 4, "then only the runner's own lane")


func test_a_shield_takes_one_blow() -> void:
	var run := _run([".S.", ".#.", ".#."])
	_step(run, 121)
	check(run.shield_seconds() > 7.0)
	_step(run, 60)
	check(not run.is_over, "the first block breaks on the shield")
	check_near(run.shield_seconds(), 0.0)
	check(_kinds(run).has(&"shield_broken"))
	check_eq(run.rows()[1]["cells"][1], CELL.EMPTY, "and is gone")
	_step(run, 60)
	check_eq(run.ended_by, CELL.BLOCK, "the second is not forgiven")


func test_a_shield_runs_out() -> void:
	var run := _run([".S.", "...", ".#."], {"pickups": {"shield_seconds": 1.0}})
	_step(run, 121 + 61)
	check(_kinds(run).has(&"shield_ended"))
	_step(run, 60)
	check(run.is_over)


func test_rows_behind_are_dropped_and_keep_their_numbers() -> void:
	var run := _run(["..."])
	_step(run, 600)
	var rows := run.rows()
	check(rows[0]["at"] >= run.distance - RunnerRun.BEHIND)
	check(rows[0]["index"] > 0)
	for at in range(1, rows.size()):
		check_eq(rows[at]["index"], rows[at - 1]["index"] + 1)
	check(rows[-1]["at"] >= run.distance + RunnerRun.AHEAD - 8.0)


func test_the_seed_decides_the_track() -> void:
	var content: RunnerDefinitions = RunnerDefinitions.load_file(DATA_PATH).value()
	var first := RunnerRun.create(content, 5)
	var again := RunnerRun.create(content, 5)
	var other := RunnerRun.create(content, 6)
	check_eq(first.rows(), again.rows())
	check(first.rows() != other.rows(), "another seed lays another track")
	check_eq(first.run_seed, 5)


func test_harder_chunks_wait_for_their_distance() -> void:
	var content: RunnerDefinitions = RunnerDefinitions.load_file(DATA_PATH).value()
	for seed_value in 20:
		var run := RunnerRun.create(content, seed_value)
		for row in run.rows():
			var blocked := 0
			for cell: int in row["cells"]:
				blocked += 1 if cell != CELL.EMPTY and cell != CELL.COIN else 0
			check(blocked <= 2, "seed %d: nothing fills a row in the first stretch" % seed_value)


func test_a_copy_goes_its_own_way() -> void:
	var content: RunnerDefinitions = RunnerDefinitions.load_file(DATA_PATH).value()
	var run := RunnerRun.create(content, 3)
	RunnerPilot.new(3).play(run, 200)
	var twin := run.copy()
	check_eq(twin.rows(), run.rows())
	check_near(twin.distance, run.distance)
	check_eq(twin.events.total, 0, "a copy starts with nothing to report")
	RunnerPilot.new(3).play(twin, 300)
	RunnerPilot.new(3).play(run, 300)
	check_eq(twin.rows(), run.rows(), "the same track from the same state")
	check_near(twin.distance, run.distance)
	check_eq(twin.coins, run.coins)
	var before := run.lane
	check(twin.steer(1).is_ok() or twin.steer(-1).is_ok())
	check_eq(run.lane, before, "steering one leaves the other where it was")


func test_the_pilot_gets_a_long_way_down_the_shipped_track() -> void:
	var content: RunnerDefinitions = RunnerDefinitions.load_file(DATA_PATH).value()
	for seed_value in 3:
		var run := RunnerRun.create(content, seed_value)
		RunnerPilot.new(seed_value).play(run, 60 * 90)
		check(
			not run.is_over,
			"seed %d: ended by %d at %d m" % [seed_value, run.ended_by, run.distance]
		)
		check(run.distance > 1000.0, "past every chunk's first distance")
		check(run.coins > 20, "picking up coins on the way")


func test_a_careless_pilot_does_not_last() -> void:
	var content: RunnerDefinitions = RunnerDefinitions.load_file(DATA_PATH).value()
	var run := RunnerRun.create(content, 4)
	RunnerPilot.new(4, 0.0).play(run, 60 * 120)
	check(run.is_over, "doing nothing ends a run")


func test_the_pilot_plays_the_same_run_twice() -> void:
	var content: RunnerDefinitions = RunnerDefinitions.load_file(DATA_PATH).value()
	var results: Array = []
	for attempt in 2:
		var run := RunnerRun.create(content, 9)
		RunnerPilot.new(9, 0.8).play(run, 60 * 40)
		results.append([run.tick, run.coins, run.is_over, run.score()])
	check_eq(results[0], results[1])
