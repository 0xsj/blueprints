extends TestCase

const Small := preload("res://tests/test_rhythm_definitions.gd")
const DATA_PATH := "res://data/rhythm.json"


## The slow song: notes at 2 s in lane 0, 4 s in lane 1, 6 s in lanes 0
## and 1 together, and 9 s in lane 3; twelve seconds long. Perfect is
## within 0.05 s, good within 0.1, and a note is missed 0.2 late.
func _run() -> RhythmRun:
	return RhythmRun.create(Small.content(), 0)


func _kinds(run: RhythmRun) -> Array:
	return run.events.recent().map(func(entry: Dictionary) -> StringName: return entry["kind"])


func test_a_go_begins_at_the_start_with_nothing_struck() -> void:
	var run := _run()
	check_near(run.time, 0.0)
	check_eq(run.note_count(), 5)
	check_eq(run.score, 0)
	check_eq(run.multiplier(), 1)
	check_near(run.accuracy(), 1.0, 1e-9, "nothing has gone by to be judged")
	check_eq(run.stars(), 0, "no stars until the song is over")
	check_eq(run.mark(0), RhythmRun.Mark.WAITING)
	check_eq(run.mark(99), RhythmRun.Mark.WAITING)
	check_near(run.progress(), 0.0)


func test_a_tap_on_time_is_perfect_and_a_little_off_is_good() -> void:
	var run := _run()
	run.advance_to(2.03)
	var struck: Dictionary = run.tap(0).value()
	check_eq(struck["mark"], RhythmRun.Mark.PERFECT)
	check_eq(struck["note"], 0)
	check_near(struck["offset"], 0.03, 1e-6, "late by this much")
	check_eq(run.score, 100)
	check_eq(run.combo, 1)
	run.advance_to(3.92)
	struck = run.tap(1).value()
	check_eq(struck["mark"], RhythmRun.Mark.GOOD)
	check(struck["offset"] < 0.0, "early")
	check_eq(run.score, 150)
	check_eq(run.perfects, 1)
	check_eq(run.goods, 1)
	check_near(run.accuracy(), 0.75, 1e-9, "a good counts half")
	check_eq(_kinds(run), [&"struck", &"struck"])


func test_a_tap_near_nothing_strikes_nothing_and_breaks_the_run() -> void:
	var run := _run()
	run.advance_to(2.0)
	run.tap(0)
	check_eq(run.combo, 1)
	run.advance_to(3.0)
	check_eq(run.tap(1).code(), &"no_note", "a second too early")
	check_eq(run.combo, 0)
	check_eq(run.strays, 1)
	check_eq(run.mark(1), RhythmRun.Mark.WAITING, "the note is still to come")
	run.advance_to(4.0)
	check_eq(run.tap(0).code(), &"no_note", "the right time in the wrong lane")
	check(run.tap(1).is_ok())
	check_eq(run.tap(1).code(), &"no_note", "a note is struck once")
	check_eq(run.tap(4).code(), &"bad_lane")
	check_eq(run.tap(-1).code(), &"bad_lane")
	check_near(run.accuracy(), 1.0, 1e-9, "strays cost the run, not the accuracy")


func test_a_note_left_too_late_is_missed() -> void:
	var run := _run()
	run.advance_to(2.19)
	check_eq(run.mark(0), RhythmRun.Mark.WAITING)
	check(run.tap(0).is_failure(), "past good, though not yet missed")
	run.advance_to(2.21)
	check_eq(run.mark(0), RhythmRun.Mark.MISSED)
	check_eq(run.misses, 1)
	check_near(run.accuracy(), 0.0)
	check(_kinds(run).has(&"missed"))
	check(run.waiting(0.0, 20.0).all(func(note: Dictionary) -> bool: return note["index"] != 0))


func test_a_chord_takes_a_tap_in_each_lane() -> void:
	var run := _run()
	run.advance_to(6.0)
	check_eq(run.tap(0).value()["note"], 2)
	check_eq(run.tap(1).value()["note"], 3)
	check_eq(run.combo, 2)


func test_a_run_of_notes_multiplies_the_points() -> void:
	var run := _run()
	for hit: Array in [[2.0, 0], [4.0, 1]]:
		run.advance_to(hit[0])
		run.tap(hit[1])
	check_eq(run.score, 200)
	check_eq(run.multiplier(), 2, "two in a row, with a step of two")
	run.advance_to(6.0)
	run.tap(0)
	check_eq(run.score, 400, "the third is worth double")
	run.tap(1)
	check_eq(run.multiplier(), 3)
	run.advance_to(9.0)
	run.tap(3)
	check_eq(run.score, 600 + 300)
	check_eq(run.multiplier(), 3, "and no more than the most")
	check_eq(run.best_combo, 5)


func test_the_notes_still_to_come_can_be_asked_for() -> void:
	var run := _run()
	var soon := run.waiting(0.0, 4.5)
	check_eq(soon.size(), 2)
	check_eq(soon[0]["lane"], 0)
	check_near(soon[1]["time"], 4.0)
	run.advance_to(2.0)
	run.tap(0)
	check_eq(run.waiting(0.0, 4.5).size(), 1, "one struck is no longer waiting")
	check_eq(run.waiting(5.9, 6.1).size(), 2)
	check(run.waiting(30.0, 40.0).is_empty())


func test_time_only_goes_forwards() -> void:
	var run := _run()
	run.advance_to(3.0)
	run.advance_to(1.0)
	check_near(run.time, 3.0)
	run.advance_to(NAN)
	check_near(run.time, 3.0)
	check_near(run.progress(), 0.25)


func test_the_song_ends_and_stars_go_by_accuracy() -> void:
	var run := _run()
	for hit: Array in [[2.0, 0], [4.0, 1], [6.0, 0], [6.0, 1]]:
		run.advance_to(hit[0])
		run.tap(hit[1])
	run.advance_to(11.9)
	check(not run.is_over)
	check_eq(run.misses, 1, "the last was let go by")
	run.advance_to(12.0)
	check(run.is_over)
	check_near(run.accuracy(), 0.8)
	check_eq(run.stars(), 2)
	check_eq(_kinds(run).back(), &"over")
	check_eq(run.tap(0).code(), &"over")
	run.advance_to(20.0)
	check_near(run.time, 12.0, 1e-9, "nothing moves once it is over")


func test_a_song_nobody_plays_wins_nothing() -> void:
	var run := _run()
	run.advance_to(50.0)
	check(run.is_over)
	check_eq(run.misses, 5)
	check_eq(run.stars(), 0)
	check_eq(run.score, 0)


## The song of held notes: lane 0 from 0 s to 1.5 s, lanes 0 and 1 from
## 3 s to 4 s, and a tap in lane 3 at 7 s.
func _held() -> RhythmRun:
	return RhythmRun.create(Small.held_content(), 0)


func test_a_note_held_to_its_end_is_kept_and_adds_to_the_score() -> void:
	var run := _held()
	run.advance_to(0.01)
	check(run.tap(0).is_ok())
	check(run.is_held(0))
	check_eq(run.holding().size(), 1)
	check_near(run.holding()[0]["end"], 1.5)
	check_eq(run.score, 100)
	run.advance_to(1.49)
	check(run.is_held(0))
	run.advance_to(1.5)
	check(not run.is_held(0), "it ends by itself with the finger still down")
	check_eq(run.holds_kept, 1)
	check_eq(run.score, 150)
	check_eq(_kinds(run), [&"struck", &"held"])
	check(not run.release(0), "and lifting afterwards is nothing")


func test_letting_go_too_soon_drops_it_and_breaks_the_run() -> void:
	var run := _held()
	run.advance_to(0.01)
	run.tap(0)
	run.advance_to(1.0)
	check(run.release(0))
	check_eq(run.holds_dropped, 1)
	check_eq(run.combo, 0)
	check_eq(run.score, 100, "the note struck is kept; the rest of it is not")
	check_near(run.accuracy(), 1.0, 1e-9, "and the accuracy is the strike's")
	check_eq(_kinds(run).back(), &"dropped")
	check(not run.is_held(0))


func test_letting_go_a_touch_early_still_keeps_it() -> void:
	var run := _held()
	run.advance_to(0.01)
	run.tap(0)
	run.advance_to(1.42)
	check(run.release(0))
	check_eq(run.holds_kept, 1, "within the good window of its end")


func test_a_chord_is_held_a_lane_at_a_time() -> void:
	var run := _held()
	run.advance_to(3.0)
	run.tap(0)
	run.tap(1)
	check_eq(run.holding().size(), 2)
	run.advance_to(3.5)
	run.release(1)
	check_eq(run.holds_dropped, 1)
	check(run.is_held(0))
	run.advance_to(4.0)
	check_eq(run.holds_kept, 1)
	check(run.holding().is_empty())


func test_a_held_note_never_struck_is_only_missed() -> void:
	var run := _held()
	run.advance_to(2.0)
	check_eq(run.misses, 1)
	check(not run.is_held(0))
	check_eq(run.holds_dropped, 0)
	check(not run.release(0))
	check_eq(run.waiting(0.0, 20.0)[0]["length"], 1.0, "what is waiting says how long it is")


func test_a_tap_can_be_judged_as_though_it_came_sooner() -> void:
	var run := _run()
	run.advance_to(2.09)
	var struck: Dictionary = run.tap(0, 0.08).value()
	check_eq(struck["mark"], RhythmRun.Mark.PERFECT, "ninety late, less the eighty allowed for")
	check_near(struck["offset"], 0.01, 1e-6)
	run.advance_to(4.0)
	check_eq(run.tap(1, NAN).value()["mark"], RhythmRun.Mark.PERFECT, "nonsense allows nothing")
	check_near(run.mean_lateness(), 0.005, 1e-6)
	check_near(_run().mean_lateness(), 0.0, 1e-9, "none before a note is struck")


func test_the_pilot_can_be_late_and_keeps_what_it_holds() -> void:
	var content: RhythmDefinitions = RhythmDefinitions.load_file(DATA_PATH).value()
	var index := content.song_index(&"holds")
	var run := RhythmRun.create(content, index)
	RhythmPilot.new().play(run)
	check_eq(run.perfects, run.note_count())
	check_eq(run.holds_kept, int(run.song["holds"]), "every held note kept")
	check(run.holds_kept > 10)
	var late := RhythmRun.create(content, 0)
	RhythmPilot.new(1, 0.01, 0.0, 0.06).play(late)
	check_near(late.mean_lateness(), 0.06, 0.01)
	check(late.goods > late.perfects)


func test_the_pilot_plays_perfectly_or_as_badly_as_it_is_told() -> void:
	var content: RhythmDefinitions = RhythmDefinitions.load_file(DATA_PATH).value()
	for index in content.songs.size():
		var run := RhythmRun.create(content, index)
		RhythmPilot.new().play(run)
		check(run.is_over)
		check_eq(run.perfects, run.note_count(), "%s: every note perfect" % run.song["id"])
		check_eq(run.stars(), 3)
		check_eq(run.strays, 0)
		check_eq(run.best_combo, run.note_count())
	var loose := RhythmRun.create(content, 1)
	RhythmPilot.new(3, 0.09, 0.05).play(loose)
	check(loose.goods > 5 and loose.perfects > 5, "some of each when its timing wanders")
	check(loose.stars() < 3)
	var same := RhythmRun.create(content, 1)
	RhythmPilot.new(3, 0.09, 0.05).play(same)
	check_eq(same.score, loose.score, "the same seed plays the same way")
	var other := RhythmRun.create(content, 1)
	RhythmPilot.new(4, 0.09, 0.05).play(other)
	check(other.score != loose.score)
