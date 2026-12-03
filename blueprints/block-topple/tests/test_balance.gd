extends TestCase
## The automatic player behind `make balance` must keep working as the
## levels change. It throws real balls, so the test waits for it.

const PLAYER := preload("res://tools/balance.gd")


func test_an_automatic_game_gives_something_to_measure() -> void:
	var measured: Dictionary = await PLAYER.play(3)
	check(not measured.is_empty(), "a game was played")
	var rows := BalanceStats.summarise([measured])
	check_eq(rows.size(), measured.size(), "and every measure is a number or true and false")
	check(not (PLAYER.TITLE as String).is_empty())
	check(measured["balls thrown"] >= 1)
