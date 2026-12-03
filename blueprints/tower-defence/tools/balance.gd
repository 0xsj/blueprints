extends RefCounted
## How an automatic game of this project is played, for `make balance`:
## one level a game, the levels taken in turn, played by the pilot. See
## addons/testing/run_balance.gd.

const TITLE := "Tower defence, played by the pilot"
const NOTES := (
	"Each game is one level, the levels taken in turn, played by a pilot that builds where "
	+ "most of the path is in reach, in a fixed order of towers, then upgrades, and sends "
	+ "each wave the moment the last is done. Nothing is left to chance, so every game of a "
	+ "level is the same. A person places towers with more thought and may wait between "
	+ "waves; the lives left say how much a level has to spare for a plain plan."
)
const DATA_PATH := "res://data/defence.json"
const _MOST_SECONDS := 900


static func play(seed_value: int) -> Dictionary:
	var loaded := DefenceDefinitions.load_file(DATA_PATH)
	if loaded.is_failure():
		return {}
	var content: DefenceDefinitions = loaded.value()
	var index := posmod(seed_value - 1, content.levels.size())
	var game := DefenceGame.create(content, index)
	DefencePilot.new().play(game, DefenceGame.TICKS_PER_SECOND * _MOST_SECONDS)
	return {
		"held": game.is_won,
		"stars": game.stars(),
		"lives left": game.lives,
		"waves sent": game.waves_sent,
		"towers": game.tower_squares().size(),
		"gold unspent": game.gold,
		"seconds": game.tick / DefenceGame.TICKS_PER_SECOND,
	}
