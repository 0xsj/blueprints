extends TestCase
## The automatic reader behind `make balance` must keep working as the
## story changes, and must read the same way twice from the same seed.

const PLAYER := preload("res://tools/balance.gd")


func test_an_automatic_reading_gives_something_to_measure() -> void:
	var measured: Dictionary = PLAYER.play(3)
	check(not measured.is_empty(), "the story was read")
	check(measured["choices made"] >= 4)
	check_eq(measured.values().count(true), 1, "it came to exactly one ending")
	var rows := BalanceStats.summarise([measured])
	check_eq(rows.size(), measured.size(), "and every measure is a number or true and false")
	check(not (PLAYER.TITLE as String).is_empty())


func test_the_same_seed_reads_the_same_way() -> void:
	check_eq(PLAYER.play(6), PLAYER.play(6))
