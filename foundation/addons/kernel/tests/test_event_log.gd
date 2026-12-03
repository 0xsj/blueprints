extends TestCase


func _log_of(count: int, keep: int = 3) -> EventLog:
	var events := EventLog.new(keep)
	for index in count:
		events.add({"n": index})
	return events


func _numbers(entries: Array[Dictionary]) -> Array:
	return entries.map(func(entry: Dictionary) -> int: return entry["n"])


func test_it_keeps_the_most_recent_and_counts_them_all() -> void:
	var events := _log_of(5)
	check_eq(events.total, 5)
	check_eq(_numbers(events.recent()), [2, 3, 4], "oldest first, the first two dropped")
	check_eq(_log_of(2).recent().size(), 2)
	check(EventLog.new().recent().is_empty())


func test_what_was_added_since_a_count_was_noted() -> void:
	var events := _log_of(2, 10)
	var before := events.total
	check(events.since(before).is_empty(), "nothing yet")
	events.add({"n": 7})
	events.add({"n": 8})
	check_eq(_numbers(events.since(before)), [7, 8])
	check_eq(_numbers(events.since(0)), [0, 1, 7, 8])
	check(events.since(99).is_empty(), "a count from the future")
	check_eq(_numbers(events.since(-5)), [0, 1, 7, 8], "a count from before the start")


func test_more_than_it_holds_gives_what_is_left() -> void:
	var events := _log_of(0)
	var before := events.total
	for index in 10:
		events.add({"n": index})
	check_eq(_numbers(events.since(before)), [7, 8, 9], "the rest were dropped")


func test_entries_cannot_be_changed_from_outside() -> void:
	var events := EventLog.new()
	var entry := {"n": 1, "where": {"x": 2}}
	events.add(entry)
	entry["n"] = 50
	entry["where"]["x"] = 50
	check_eq(events.recent()[0], {"n": 1, "where": {"x": 2}}, "the entry was copied in")
	events.recent()[0]["n"] = 60
	events.since(0)[0]["n"] = 70
	check_eq(events.recent()[0]["n"], 1, "and is copied out")


func test_an_unusable_size_gives_the_default() -> void:
	for keep: int in [0, -3, EventLog.MAX_KEEP + 1]:
		var events := _log_of(EventLog.DEFAULT_KEEP + 5, keep)
		check_eq(events.recent().size(), EventLog.DEFAULT_KEEP, "keep %d" % keep)
	check_eq(_log_of(5, 1).recent().size(), 1)


func test_clearing_keeps_the_count() -> void:
	var events := _log_of(4)
	events.clear()
	check(events.recent().is_empty())
	check_eq(events.total, 4)
	events.add({"n": 9})
	check_eq(_numbers(events.since(4)), [9])
