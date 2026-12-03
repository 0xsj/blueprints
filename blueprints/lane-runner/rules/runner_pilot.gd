class_name RunnerPilot
extends RefCounted
## Plays a run by itself: it tries each thing the runner could do on a copy
## of the run, looks a little way ahead, and does what keeps the runner
## going longest, with the most coins. It stands in for a player in tests,
## captures and `make balance`. The contract is
## contracts/behavior/lane-runner.md.

const NOTHING := &""
const LEFT := &"left"
const RIGHT := &"right"
const JUMP := &"jump"
const SLIDE := &"slide"
const ACTIONS: Array[StringName] = [NOTHING, LEFT, RIGHT, JUMP, SLIDE]
## Ticks between one decision and the next, and how many decisions ahead
## each is judged by.
const EVERY := 8
const _LOOK := 3
const _PILOT_STREAM := 7

## How often the pilot decides at all when it is its turn to, from 0 to 1.
## Below 1 it sometimes does nothing, as a player who looked away would.
var skill := 1.0

var _lapses: SeededRng


func _init(seed_value: int = 0, how_skilled: float = 1.0) -> void:
	skill = clampf(how_skilled, 0.0, 1.0)
	_lapses = SeededRng.new(seed_value, _PILOT_STREAM)


## Does [param action] in [param run]. False when it could not be done.
static func act(run: RunnerRun, action: StringName) -> bool:
	match action:
		LEFT:
			return run.steer(-1).is_ok()
		RIGHT:
			return run.steer(1).is_ok()
		JUMP:
			return run.jump().is_ok()
		SLIDE:
			return run.slide().is_ok()
	return action == NOTHING


## The best thing to do in [param run] now. The run is not changed.
static func choose(run: RunnerRun) -> StringName:
	var best := NOTHING
	var best_worth := -1.0
	for action in ACTIONS:
		var trial := run.copy()
		if not act(trial, action):
			continue
		var worth := _worth(trial, _LOOK)
		# Doing nothing is tried first and wins a tie, so the pilot does
		# not fidget.
		if worth > best_worth:
			best = action
			best_worth = worth
	return best


## Steps [param run] one tick, deciding first when it is time to. Returns
## what it did.
func play_tick(run: RunnerRun) -> StringName:
	var done := NOTHING
	if run.tick % EVERY == 0 and not run.is_over:
		if _lapses.chance(skill):
			done = choose(run)
			act(run, done)
	run.step()
	return done


## Plays until the run ends or [param most_ticks] have gone by. Returns the
## ticks played.
func play(run: RunnerRun, most_ticks: int) -> int:
	var played := 0
	while played < most_ticks and not run.is_over:
		play_tick(run)
		played += 1
	return played


## How good a state is: the ticks survived over the decisions still to
## look at, a little for each coin, and a little more for a shield or a
## magnet in hand.
static func _worth(run: RunnerRun, decisions: int) -> float:
	var before := run.tick
	for step in EVERY:
		run.step()
	var survived := float(run.tick - before)
	if run.is_over or decisions <= 1:
		return survived + run.coins * 0.01 + _held(run)
	var best := -1.0
	for action in ACTIONS:
		var trial := run.copy()
		if act(trial, action):
			best = maxf(best, _worth(trial, decisions - 1))
	return survived + best


static func _held(run: RunnerRun) -> float:
	var held := 0.0
	held += 0.1 if run.shield_seconds() > 0.0 else 0.0
	held += 0.1 if run.magnet_seconds() > 0.0 else 0.0
	return held
