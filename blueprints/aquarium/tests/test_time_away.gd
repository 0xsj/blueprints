extends TestCase
## Time away is worked out from two readings of a clock the game does not
## control.


func test_time_away_becomes_ticks() -> void:
	check_eq(TimeAway.ticks(1000.0, 1090.0, 1), 90)
	check_eq(TimeAway.ticks(1000.0, 1090.5, 2), 181, "at the scene's tick rate")
	check_eq(TimeAway.ticks(1000.0, 1000.4, 1), 0, "less than a tick is nothing")


func test_a_clock_that_cannot_be_trusted_gives_nothing_or_a_limit() -> void:
	check_eq(TimeAway.ticks(2000.0, 1000.0, 1), 0, "the clock went backwards")
	check_eq(TimeAway.ticks(0.0, 1000.0, 1), 0, "no time was noted on leaving")
	check_eq(TimeAway.ticks(-5.0, 1000.0, 1), 0)
	check_eq(TimeAway.ticks(1000.0, 2000.0, 0), 0)
	check_eq(TimeAway.ticks(NAN, 2000.0, 1), 0)
	check_eq(TimeAway.ticks(1000.0, INF, 1), 0)
	check_eq(
		TimeAway.ticks(1000.0, 1.0e12, 1), TimeAway.LONGEST_SECONDS, "years away count as a month"
	)


func test_a_length_of_time_is_said_in_hours_and_minutes() -> void:
	check_eq(TimeAway.describe(0), "under a minute")
	check_eq(TimeAway.describe(59), "under a minute")
	check_eq(TimeAway.describe(60), "1 min")
	check_eq(TimeAway.describe(45 * 60 + 30), "45 min")
	check_eq(TimeAway.describe(3600), "1 h")
	check_eq(TimeAway.describe(3 * 3600 + 20 * 60), "3 h 20 min")
	check_eq(TimeAway.describe(72 * 3600), "3 days")
	check_eq(TimeAway.describe(-10), "under a minute")


func test_the_report_says_when_only_part_of_the_time_counted() -> void:
	var whole := TimeAway.report({"asked": 600, "ticks": 600, "earned": 42}, 1)
	check_eq(whole, "You were away for 10 min.\nVisitors paid 42 coins.")
	var capped := TimeAway.report({"asked": 7200, "ticks": 3600, "earned": 900}, 1)
	check(capped.contains("away for 2 h"), "the whole time away is named")
	check(capped.contains("first 1 h"), "and how much of it the aquarium ran for")
	check(capped.contains("900 coins"))
	check(TimeAway.report({"asked": 240, "ticks": 240, "earned": 1}, 2).contains("2 min"))


func test_the_report_matches_what_catching_up_returns() -> void:
	var content: AquariumDefinitions = (
		AquariumDefinitions.load_file("res://data/aquarium.json").value()
	)
	var game := AquariumGame.create(content, 1)
	game.buy_creature(content.species_ids[0], 0)
	var result := game.catch_up(content.catch_up_limit + 500)
	var text := TimeAway.report(result, 1)
	check(text.contains("Visitors paid %d coins." % result["earned"]))
	check(text.contains("kept going for the first"), "a long absence is cut short")
