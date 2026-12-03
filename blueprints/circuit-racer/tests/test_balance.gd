extends TestCase
## The automatic player behind `make balance` must keep working as the
## tracks change, and must drive the same race twice from the same seed.

const PLAYER := preload("res://tools/balance.gd")


func test_an_automatic_game_gives_something_to_measure() -> void:
	var measured: Dictionary = PLAYER.play(3)
	check(not measured.is_empty(), "a race was run")
	check(measured["finished"])
	var rows := BalanceStats.summarise([measured])
	check_eq(rows.size(), measured.size(), "and every measure is a number or true and false")
	check(not (PLAYER.TITLE as String).is_empty())


func test_the_same_seed_runs_the_same_race() -> void:
	check_eq(PLAYER.play(2), PLAYER.play(2))
