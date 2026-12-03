extends RefCounted
## How an automatic run of this project is played, for `make balance`: the
## pilot plays, looking away now and then as a player does, until it hits
## something or five minutes have gone by. See addons/testing/run_balance.gd.

const TITLE := "Lane runner"
const NOTES := (
	"Played by the pilot, which sees every row coming and takes the action that keeps it "
	+ "running, but decides only nine times in ten. A run it survives for five minutes is "
	+ "stopped there. A person reads the track later than it does and reacts more slowly; "
	+ "the distances here say how soon the track gets hard, not how far a player gets."
)
const DATA_PATH := "res://data/runner.json"
const SKILL := 0.9
const _MOST_SECONDS := 300


static func play(seed_value: int) -> Dictionary:
	var loaded := RunnerDefinitions.load_file(DATA_PATH)
	if loaded.is_failure():
		return {}
	var run := RunnerRun.create(loaded.value(), seed_value)
	RunnerPilot.new(seed_value, SKILL).play(run, RunnerRun.TICKS_PER_SECOND * _MOST_SECONDS)
	return {
		"score": run.score(),
		"metres": int(run.distance),
		"coins": run.coins,
		"seconds": run.tick / RunnerRun.TICKS_PER_SECOND,
		"still running at five minutes": not run.is_over,
		"ended on a block": run.ended_by == RunnerDefinitions.Cell.BLOCK,
		"ended on a hurdle": run.ended_by == RunnerDefinitions.Cell.HURDLE,
		"ended on a beam": run.ended_by == RunnerDefinitions.Cell.BEAM,
	}
