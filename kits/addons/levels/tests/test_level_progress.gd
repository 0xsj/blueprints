extends TestCase

const IDS: Array[StringName] = [&"one", &"two"]


func test_only_the_first_level_is_open_to_begin_with() -> void:
	var progress := LevelProgress.create(IDS)
	check(progress.is_open(0))
	check(not progress.is_open(1))
	check(not progress.is_open(-1) and not progress.is_open(2))
	check_eq(progress.next_index(), 0)
	check_eq(progress.total_stars(), 0)
	check_eq(progress.most_stars(), 6)
	check_eq(progress.cleared(), 0)
	check_eq(progress.level_count(), 2)


func test_clearing_a_level_opens_the_next() -> void:
	var progress := LevelProgress.create(IDS)
	check(progress.record(&"one", 2))
	check_eq(progress.stars(&"one"), 2)
	check(progress.is_open(1))
	check_eq(progress.next_index(), 1)
	progress.record(&"two", 1)
	check_eq(progress.next_index(), 1, "with every level cleared, the last")
	check_eq(progress.total_stars(), 3)
	check_eq(progress.cleared(), 2)


func test_only_more_stars_replace_what_was_won() -> void:
	var progress := LevelProgress.create(IDS)
	progress.record(&"one", 2)
	check(not progress.record(&"one", 1))
	check(not progress.record(&"one", 2))
	check_eq(progress.stars(&"one"), 2)
	check(progress.record(&"one", 7), "more than there are counts as all of them")
	check_eq(progress.stars(&"one"), 3)
	check(not progress.record(&"one", 0))
	check(not progress.record(&"none", 3))
	check_eq(progress.cleared(), 1)


func test_progress_survives_saving() -> void:
	var progress := LevelProgress.create(IDS)
	progress.record(&"one", 3)
	var saved: Variant = JSON.parse_string(JSON.stringify(progress.to_dictionary()))
	var restored := LevelProgress.restore(IDS, saved)
	check(restored.is_ok())
	var again: LevelProgress = restored.value()
	check_eq(again.stars(&"one"), 3)
	check(again.is_open(1))
	check_eq(again.to_dictionary(), progress.to_dictionary())


func test_stars_for_a_level_that_is_gone_are_dropped() -> void:
	var restored := LevelProgress.restore(IDS, {"stars": {"old": 2, "one": 1}})
	check(restored.is_ok())
	check_eq((restored.value() as LevelProgress).total_stars(), 1)


func test_a_save_that_does_not_fit_is_refused() -> void:
	for bad: Dictionary in [{}, {"stars": []}, {"stars": {"one": 4}}, {"stars": {"one": "x"}}]:
		var restored := LevelProgress.restore(IDS, bad)
		check_eq(restored.code(), &"save_incompatible", str(bad))
		check(not (restored.details()["problems"] as Array).is_empty())


func test_the_ids_given_are_not_shared() -> void:
	var ids: Array[StringName] = [&"one"]
	var progress := LevelProgress.create(ids)
	ids.append(&"two")
	check_eq(progress.level_count(), 1)
