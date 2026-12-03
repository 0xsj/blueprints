extends RefCounted
## How an automatic race of this project is run, for `make balance`: one
## track a game, the tracks taken in turn, with the player's car driven by
## the driver the rivals have, at full pace, from the back of the grid.
## See addons/testing/run_balance.gd.

const TITLE := "Circuit racer, with the player's car driving itself"
const NOTES := (
	"Each game is one track, the tracks taken in turn, with the player's car driven by the "
	+ "same driver as the rivals but at full pace, from the back of the grid. Nothing is "
	+ "left to chance, so every race on a track is the same. That driver brakes and steers "
	+ "without a mistake, which a thumb does not; where it finishes says how much room the "
	+ "rivals leave, not where a person would come."
)
const DATA_PATH := "res://data/race.json"


static func play(seed_value: int) -> Dictionary:
	var loaded := RaceDefinitions.load_file(DATA_PATH)
	if loaded.is_failure():
		return {}
	var content: RaceDefinitions = loaded.value()
	var run := RaceRun.create(content, posmod(seed_value - 1, content.tracks.size()))
	run.drive_itself(true)
	var off := 0
	for tick in RaceRun.TICKS_PER_SECOND * 600:
		if run.is_over:
			break
		run.step()
		off += 0 if run.player()["on_track"] else 1
	var car := run.player()
	return {
		"finished": car["finished"] >= 0,
		"place": run.place_of(car),
		"seconds": int(run.seconds()),
		"best lap, seconds": int(round(car["best_lap"])),
		"metres round": int(run.track["length"]),
		"ticks off the track": off,
	}
