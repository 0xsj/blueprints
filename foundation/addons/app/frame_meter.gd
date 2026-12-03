class_name FrameMeter
extends RefCounted
## Turns frame times into numbers worth writing down: frames a second, the
## average frame and the slowest frame, over each stretch of about a second,
## and the slowest frame since it was last reset. The contract is
## contracts/behavior/app.md.

## How long a stretch is measured before its numbers are published.
const WINDOW_SECONDS := 1.0
## A frame longer than this is a stall, such as the app being in the
## background, not a slow frame. It is left out.
const LONGEST_FRAME := 1.0

## Frames a second over the last whole stretch; 0 until one has passed.
var fps := 0.0
## The average and the slowest frame of the last whole stretch, in
## milliseconds.
var average_ms := 0.0
var worst_ms := 0.0
## The slowest frame since the meter was made or reset, in milliseconds.
var slowest_ms := 0.0

var _elapsed := 0.0
var _frames := 0
var _worst := 0.0


## Takes in one frame's length in seconds. Returns true when that completed
## a stretch, so the published numbers have just changed. A frame that is
## not a positive, finite length, or is a stall, is ignored.
func add(delta: float) -> bool:
	if not is_finite(delta) or delta <= 0.0 or delta > LONGEST_FRAME:
		return false
	_elapsed += delta
	_frames += 1
	_worst = maxf(_worst, delta)
	slowest_ms = maxf(slowest_ms, delta * 1000.0)
	if _elapsed < WINDOW_SECONDS:
		return false
	fps = _frames / _elapsed
	average_ms = _elapsed / _frames * 1000.0
	worst_ms = _worst * 1000.0
	_elapsed = 0.0
	_frames = 0
	_worst = 0.0
	return true


## Forgets everything, the slowest frame included.
func reset() -> void:
	fps = 0.0
	average_ms = 0.0
	worst_ms = 0.0
	slowest_ms = 0.0
	_elapsed = 0.0
	_frames = 0
	_worst = 0.0


## The numbers on one line, or a placeholder until a stretch has passed.
func text() -> String:
	if fps <= 0.0:
		return "measuring…"
	return (
		"%d fps  ·  %.1f ms  ·  worst %.1f  ·  slowest %.0f"
		% [roundi(fps), average_ms, worst_ms, slowest_ms]
	)
