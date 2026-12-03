class_name RhythmPilot
extends RefCounted
## Plays a song by itself, for tests, captures and `make balance`: it taps
## every note, each a little early or late by chance, and lets some go by.
## With no error and no notes let go it plays a song perfectly. It never
## lifts a finger from a held note, so every one it strikes it keeps.

## How finely it steps the song, in seconds.
const STEP := 1.0 / 120.0

## The most a tap is early or late, in seconds, and the share of notes it
## does not tap at all.
var error := 0.0
var lets_go := 0.0
## How late every tap is besides, in seconds, as a slow screen makes them.
var late := 0.0

var _rng: SeededRng
## For each note of the song, when it will tap it; INF for one it lets go.
var _plan: PackedFloat64Array = PackedFloat64Array()
var _planned_for := -1


func _init(
	seed_value: int = 1, tap_error: float = 0.0, share_let_go: float = 0.0, lateness: float = 0.0
) -> void:
	late = lateness
	_rng = SeededRng.new(seed_value)
	error = tap_error
	lets_go = share_let_go


## Plays [param run] to the end of its song.
func play(run: RhythmRun) -> void:
	for step in 1000000:
		if run.is_over:
			return
		play_to(run, run.time + STEP)


## Moves [param run] on to a time in its song, tapping what falls due on
## the way.
func play_to(run: RhythmRun, seconds: float) -> void:
	if _planned_for != run.get_instance_id():
		_plan_for(run)
	var notes: Array = run.song["notes"]
	var due: Array = []
	for index in notes.size():
		if _plan[index] <= seconds and run.mark(index) == RhythmRun.Mark.WAITING:
			due.append([_plan[index], index])
	due.sort()
	for pair: Array in due:
		run.advance_to(pair[0])
		if run.mark(pair[1]) == RhythmRun.Mark.WAITING:
			run.tap(notes[pair[1]]["lane"])
		_plan[pair[1]] = INF
	run.advance_to(seconds)


func _plan_for(run: RhythmRun) -> void:
	_planned_for = run.get_instance_id()
	var notes: Array = run.song["notes"]
	_plan.resize(notes.size())
	for index in notes.size():
		if _rng.chance(lets_go):
			_plan[index] = INF
		else:
			var off := lerpf(-error, error, _rng.next_float()) + late
			_plan[index] = maxf(float(notes[index]["time"]) + off, 0.0)
