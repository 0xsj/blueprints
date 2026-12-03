extends RefCounted
## How an automatic game of this project is played, for `make balance`:
## the pilot plays for an hour of the game's time. See
## addons/testing/run_balance.gd.

const TITLE := "Merge board, an hour played by the pilot"
const NOTES := (
	"Played by the pilot for an hour of the game's time without a break: it hands over "
	+ "any order it can, merges what is alike towards what orders want, and takes a new "
	+ "thing whenever there is energy. Nobody plays an hour without stopping, and a person "
	+ "who comes back to full energy gets more from a visit; the level reached says how "
	+ "fast the game can go, with energy the limit."
)
const DATA_PATH := "res://data/merge.json"
const _SECONDS := 3600.0


static func play(seed_value: int) -> Dictionary:
	var loaded := MergeDefinitions.load_file(DATA_PATH)
	if loaded.is_failure():
		return {}
	var game := MergeGame.create(loaded.value(), seed_value)
	MergePilot.new().play(game, _SECONDS)
	return {
		"level": game.level,
		"orders handed over": game.delivered,
		"coins": game.coins,
		"highest tier made": game.best_tier,
		"squares free": game.free_cells(),
		"energy left": game.energy,
	}
