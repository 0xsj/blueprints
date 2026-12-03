extends TestCase

const Small := preload("res://tests/test_story_definitions.gd")
const DATA_PATH := "res://data/story.json"


func _run() -> StoryRun:
	return StoryRun.create(Small.content())


func _texts(run: StoryRun) -> Array:
	return run.choices().map(func(choice: Dictionary) -> String: return choice["text"])


func test_a_reading_begins_at_the_start_with_the_stats_as_written() -> void:
	var run := _run()
	check_eq(run.at, &"door")
	check_eq(run.stat(&"coins"), 1)
	check_eq(run.stat(&"luck"), 0)
	check_eq(run.stat(&"none"), 0)
	check_eq(run.steps, 0)
	check(not run.is_over())
	check_eq(run.passage()["text"], "A door.")
	check_eq(_texts(run), ["Knock.", "Pay the guard.", "Walk away."])


func test_a_choice_does_what_it_says_and_leads_on() -> void:
	var run := _run()
	check_eq(run.choose(0).value(), &"hall")
	check_eq(run.at, &"hall")
	check(run.has_flag(&"knocked"))
	check_eq(run.stat(&"coins"), 2)
	check_eq(run.steps, 1)
	check_eq(run.events.recent().back()["kind"], &"chose")


func test_choices_whose_conditions_are_not_met_are_not_offered() -> void:
	var run := _run()
	run.choose(0)
	check_eq(_texts(run), ["Go down.", "Go back."], "up needs the guard paid")
	check_eq(run.choices()[0]["index"], 1, "and each keeps its own place")
	check_eq(run.choose(0).code(), &"not_open")
	check_eq(run.at, &"hall")
	run = _run()
	run.choose(1)
	check(run.has_flag(&"paid"))
	check_eq(run.stat(&"coins"), 0)
	check_eq(_texts(run), ["Go up.", "Go back."], "down is shut to one who paid")
	run.choose(2)
	check_eq(_texts(run), ["Knock.", "Walk away."], "no coins left to pay with")


func test_a_stat_bound_shuts_a_choice_and_stats_stay_in_their_bounds() -> void:
	var run := _run()
	run.choose(0)
	run.choose(2)
	check(not run.has_flag(&"knocked"), "going back cleared it")
	run.choose(0)
	check_eq(run.stat(&"coins"), 3)
	check_eq(_texts(run), ["Go back."], "three coins is more than down allows")
	run.choose(2)
	run.choose(0)
	check_eq(run.stat(&"coins"), 3, "held at the most")


func test_an_ending_ends_the_reading() -> void:
	var run := _run()
	check_eq(run.choose(2).value(), &"left")
	check(run.is_over())
	check(run.choices().is_empty())
	check_eq(run.passage()["ending"], "Never mind")
	check_eq(run.events.recent().back(), {"kind": &"ended", "ending": &"left"})
	check_eq(run.choose(0).code(), &"over")
	check_eq(_run().choose(9).code(), &"no_choice")
	check_eq(_run().choose(-1).code(), &"no_choice")


func test_two_readings_that_cannot_be_told_apart_have_the_same_key() -> void:
	var one := _run()
	var other := _run()
	check_eq(one.key(), other.key())
	one.choose(0)
	check(one.key() != other.key())
	other.choose(0)
	check_eq(one.key(), other.key())
	var branch := one.copy()
	branch.choose(2)
	check_eq(one.at, &"hall", "a copy goes its own way")
	check(branch.key() != one.key())


func test_a_reading_survives_saving() -> void:
	var run := _run()
	run.choose(1)
	var saved: Variant = JSON.parse_string(JSON.stringify(run.to_dictionary()))
	var restored := StoryRun.restore(Small.content(), saved)
	check(restored.is_ok(), str(restored.details()))
	var again: StoryRun = restored.value()
	check_eq(again.key(), run.key())
	check_eq(again.steps, 1)
	check_eq(_texts(again), _texts(run))


func test_a_save_that_does_not_fit_is_refused() -> void:
	var content := Small.content()
	var good := _run().to_dictionary()
	check(StoryRun.restore(content, good).is_ok())
	var changes: Array = [
		["at", "attic"], ["flags", ["flew"]], ["stats", {"coins": 9, "luck": 0}], ["stats", {}]
	]
	for change: Array in changes:
		var bad := good.duplicate(true)
		bad[change[0]] = change[1]
		check_eq(StoryRun.restore(content, bad).code(), &"save_incompatible", str(change))
	check_eq(StoryRun.restore(content, {}).code(), &"save_incompatible")


func test_endings_found_are_kept() -> void:
	var content := Small.content()
	var progress := StoryProgress.create(content)
	check_eq(progress.ending_count(), 3)
	check_eq(progress.found_count(), 0)
	check(progress.find(&"cellar"))
	check(not progress.find(&"cellar"), "found once")
	check(not progress.find(&"door"), "a passage that is no ending")
	check(progress.has_found(&"cellar") and not progress.has_found(&"tower"))
	var saved: Variant = JSON.parse_string(JSON.stringify(progress.to_dictionary()))
	var again: StoryProgress = StoryProgress.restore(content, saved).value()
	check_eq(again.found_count(), 1)
	check(again.has_found(&"cellar"))
	var old: StoryProgress = StoryProgress.restore(content, {"endings": ["cellar", "moon"]}).value()
	check_eq(old.found_count(), 1, "an ending the story no longer has is dropped")
	check_eq(StoryProgress.restore(content, {}).code(), &"save_incompatible")
	check_eq(StoryProgress.restore(content, {"endings": [3]}).code(), &"save_incompatible")


func test_the_shipped_story_shuts_a_choice_until_it_is_earned() -> void:
	var story: StoryDefinitions = StoryDefinitions.load_file(DATA_PATH).value()
	var run := StoryRun.create(story)
	for index: int in [0, 0, 1]:
		run.choose(index)
	check_eq(run.at, &"radio", "asked, fetched wood, tried the radio")
	run.choose(0)
	run.choose(0)
	check_eq(run.at, &"headland")
	check_eq(run.stat(&"fuel"), 1)
	check_eq(
		_texts(run), ["Light it with what you have."], "one barrow is not enough to keep it fed"
	)
