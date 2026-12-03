extends RefCounted
## How an automatic game of this project is played, for `make balance`: four
## computer players, each doing what the rules suggest, with the heroes
## dealt to the seats in a different order each game. See
## addons/testing/run_balance.gd.

const TITLE := "Board heroes"
const NOTES := (
	"Four computer players doing what the rules suggest. With four seats, each should "
	+ "win about a quarter of the games; a seat far from that is an advantage of turn "
	+ "order. Each hero's line is how often it won among the games it was in."
)
const DATA_PATH := "res://data/board.json"
const _MOST_ACTIONS := 20000


static func play(seed_value: int) -> Dictionary:
	var loaded := BoardDefinitions.load_file(DATA_PATH)
	if loaded.is_failure():
		return {}
	var definitions: BoardDefinitions = loaded.value()
	var heroes: Array = definitions.hero_ids.duplicate()
	SeededRng.new(seed_value).shuffle(heroes)
	var seats := []
	for index in BoardGame.MAX_PLAYERS:
		seats.append({"hero": heroes[index % heroes.size()], "bot": true})
	var created := BoardGame.create(definitions, seed_value, seats)
	if created.is_failure():
		return {}
	var game: BoardGame = created.value()
	for action in _MOST_ACTIONS:
		if game.phase == BoardGame.Phase.OVER or game.play_suggested().is_failure():
			break
	var first := game.winner()
	var out := 0
	for index in game.player_count():
		if game.player(index)["out"]:
			out += 1
	var measured := {
		"finished": game.phase == BoardGame.Phase.OVER,
		"rounds": game.round_number,
		"players out": out,
		"winner's worth": game.player(first).get("worth", 0),
	}
	for index in game.player_count():
		measured["seat %d wins" % (index + 1)] = index == first
	for index in game.player_count():
		var hero: StringName = game.player(index)["hero"]
		measured["%s wins" % hero] = index == first
	return measured
