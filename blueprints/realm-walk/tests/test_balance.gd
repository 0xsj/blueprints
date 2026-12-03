extends TestCase
## The automatic player behind `make balance` must keep working as the
## island changes, and must play the same game twice from the same seed.

const PLAYER := preload("res://tools/balance.gd")


func test_an_automatic_game_gives_something_to_measure() -> void:
	var measured: Dictionary = PLAYER.play(3)
	check(not measured.is_empty(), "a game was played")
	check(measured["felled"] > 20 and measured["finished the story"])
	var rows := BalanceStats.summarise([measured])
	check_eq(rows.size(), measured.size(), "and every measure is a number or true and false")
	check(not (PLAYER.TITLE as String).is_empty())


func test_the_same_seed_plays_the_same_game() -> void:
	check_eq(PLAYER.play(2), PLAYER.play(2))
