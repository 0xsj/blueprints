class_name SimClock
extends RefCounted
## Converts frame time into a bounded number of fixed simulation ticks.
##
## The owner calls [method advance] once per frame and runs its rules that
## many times. The clock never touches the scene tree and never reads the wall
## clock itself. The contract is contracts/behavior/kernel.md.

const DEFAULT_TICK_RATE := 30
const MAX_TICK_RATE := 240
const DEFAULT_MAX_STEPS := 16
## Frame time above this is discarded, so a stall is not replayed as a burst.
const MAX_ELAPSED_SECONDS := 0.1
const MAX_SPEED := 8.0

## Ticks per simulated second.
var tick_rate: int:
	get:
		return _tick_rate

## Seconds of simulated time in one tick.
var tick_seconds: float:
	get:
		return _tick_seconds

## Ticks completed since creation.
var tick: int:
	get:
		return _tick

## Simulation speed multiplier, clamped to 0…[constant MAX_SPEED]. A
## non-finite value becomes 1.
var speed: float = 1.0:
	set(value):
		speed = clampf(value, 0.0, MAX_SPEED) if is_finite(value) else 1.0

## While true, [method advance] does nothing.
var paused: bool = false

var _tick_rate: int
var _tick_seconds: float
var _max_steps: int
var _tick: int = 0
var _accumulated: float = 0.0


func _init(rate: int = DEFAULT_TICK_RATE, max_steps_per_advance: int = DEFAULT_MAX_STEPS) -> void:
	_tick_rate = rate if rate >= 1 and rate <= MAX_TICK_RATE else DEFAULT_TICK_RATE
	_tick_seconds = 1.0 / _tick_rate
	_max_steps = maxi(max_steps_per_advance, 1)


## Admits [param elapsed_seconds] of frame time and returns how many ticks the
## owner must run now. Ticks owed beyond the per-call limit are dropped.
func advance(elapsed_seconds: float) -> int:
	if paused or not is_finite(elapsed_seconds) or elapsed_seconds <= 0.0:
		return 0
	_accumulated += minf(elapsed_seconds, MAX_ELAPSED_SECONDS) * speed
	var steps := 0
	while _accumulated >= _tick_seconds and steps < _max_steps:
		_accumulated -= _tick_seconds
		steps += 1
	if _accumulated >= _tick_seconds:
		_accumulated = fmod(_accumulated, _tick_seconds)
	_tick += steps
	return steps


## How far the clock is into the next tick, from 0 to below 1, for smoothing
## what is drawn between ticks.
func interpolation() -> float:
	return _accumulated / _tick_seconds


## Forgets the partial tick. Call when the game returns to the foreground or
## resumes, so time spent away is not simulated.
func reset_baseline() -> void:
	_accumulated = 0.0
