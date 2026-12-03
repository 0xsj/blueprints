extends RefCounted
## How an automatic go of this project is played, for `make balance`: one
## song a game, the songs taken in turn, tapped by a player whose timing
## wanders and who lets the odd note go. See addons/testing/run_balance.gd.

const TITLE := "Beat lanes, tapped by a player whose timing wanders"
const NOTES := (
	"Each game is one song, the songs taken in turn. Every tap comes up to 80 thousandths "
	+ "of a second early or late, by chance, and three notes in a hundred are let go by. "
	+ "That is a guess at a careful player's hands, not a measurement of anyone's; the "
	+ "stars it wins say what the windows and the star lines ask of timing that loose."
)
const DATA_PATH := "res://data/rhythm.json"
const ERROR := 0.08
const LETS_GO := 0.03


static func play(seed_value: int) -> Dictionary:
	var loaded := RhythmDefinitions.load_file(DATA_PATH)
	if loaded.is_failure():
		return {}
	var content: RhythmDefinitions = loaded.value()
	var run := RhythmRun.create(content, posmod(seed_value - 1, content.songs.size()))
	RhythmPilot.new(seed_value, ERROR, LETS_GO).play(run)
	return {
		"notes": run.note_count(),
		"in time, percent": int(round(run.accuracy() * 100.0)),
		"stars": run.stars(),
		"three stars": run.stars() == 3,
		"no stars": run.stars() == 0,
		"score": run.score,
		"longest run": run.best_combo,
		"missed": run.misses,
	}
