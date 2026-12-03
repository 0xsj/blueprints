extends TestCase
## The automatic player behind `make balance` must keep working as the rules
## change, and must play the same game twice from the same seed.

const PLAYER := preload("res://tools/balance.gd")


func test_an_automatic_game_gives_something_to_measure() -> void:
	var measured: Dictionary = PLAYER.play(3)
	check(not measured.is_empty(), "a game was played")
	var rows := BalanceStats.summarise([measured])
	check_eq(rows.size(), measured.size(), "and every measure is a number or true and false")
	check(not (PLAYER.TITLE as String).is_empty())


func test_the_same_seed_plays_the_same_game() -> void:
	check_eq(PLAYER.play(11), PLAYER.play(11))


func test_a_careful_player_does_no_worse_than_a_plain_one() -> void:
	var plain := 0
	var careful := 0
	for seed_value in range(1, 7):
		var measured: Dictionary = PLAYER.play(seed_value)
		plain += int(measured["towns lost by road"])
		careful += int(measured["towns lost by road, careful"])
		for travel: int in PLAYER.TRAVELS:
			check(measured.has("survived by road, careful, %d a region" % travel))
	check(careful <= plain, "by road, care lost %d towns and none lost %d" % [careful, plain])
