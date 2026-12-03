class_name RunnerRun
extends RefCounted
## One run down the track: a runner who never stops, changes lane, jumps
## and slides, and the rows of track coming at them. It is stepped a tick
## at a time, has no nodes and reads no input or clock; the scene calls it.
## The contract is contracts/behavior/lane-runner.md.

const TICKS_PER_SECOND := 60
const TICK_SECONDS := 1.0 / TICKS_PER_SECOND
## How far ahead of the runner the track is laid, and how far behind a row
## is kept, in metres.
const AHEAD := 90.0
const BEHIND := 12.0
const EDGE := &"edge"
const IN_THE_AIR := &"in_the_air"
const OVER := &"over"
const _MAX_COINS := 1000000000
const _TRACK_STREAM := 0

var definitions: RunnerDefinitions:
	get:
		return _content

## The seed this run was created from.
var run_seed: int:
	get:
		return _run_seed

## Ticks stepped so far.
var tick: int:
	get:
		return _tick

## Metres run.
var distance: float:
	get:
		return _distance

## Metres a second now.
var speed: float:
	get:
		return _content.speed_at(_distance)

## The lane the runner is in or heading for, 0 at the left.
var lane: int:
	get:
		return _lane

## Where the runner is across the track, in lanes: 1.5 is halfway between
## lanes 1 and 2.
var across: float:
	get:
		return _across

var coins: int:
	get:
		return _coins

var is_over: bool:
	get:
		return _over

## What ended the run: the Cell that was hit, or -1 while it goes on.
var ended_by: int:
	get:
		return _ended_by

## Everything that happened, for the view: each entry has a kind and what
## that kind needs. See the contract.
var events := EventLog.new(60)

## What a shield and a magnet last and a coin is worth in this run: the
## content's numbers and whatever the player's upgrades add.
var _shield_seconds := 0.0
var _magnet_seconds := 0.0
var _coin_points := 0
var _content: RunnerDefinitions
var _rng: SeededRng
var _run_seed := 0
var _tick := 0
var _distance := 0.0
var _lane := 0
var _across := 0.0
var _jump_ticks := 0
var _jump_left := 0
var _slide_left := 0
var _shield_left := 0
var _magnet_left := 0
var _coins := 0
var _over := false
var _ended_by := -1
## Rows not yet left behind, nearest first: {"index": int, "at": float,
## "cells": Array[int], "passed": bool}.
var _rows: Array[Dictionary] = []
var _next_index := 0
var _next_at := 0.0
## Rows of the chunk being laid that are still to come.
var _pending: Array = []


## Starts a run, in the middle lane. [param boosts] is what the player's
## upgrades add, as RunnerProgress.boosts gives it: an effect of
## RunnerDefinitions.EFFECTS to an amount. Anything else in it is ignored.
static func create(
	content: RunnerDefinitions, seed_value: int, boosts: Dictionary = {}
) -> RunnerRun:
	var run := RunnerRun.new()
	run._content = content
	run._shield_seconds = content.shield_seconds + _boost(boosts, "shield_seconds")
	run._magnet_seconds = content.magnet_seconds + _boost(boosts, "magnet_seconds")
	run._coin_points = content.coin_points + int(_boost(boosts, "coin_points"))
	var head_start := _boost(boosts, "head_start")
	if head_start > 0.0:
		run._shield_left = _ticks(head_start)
	run._run_seed = seed_value
	run._rng = SeededRng.new(seed_value, _TRACK_STREAM)
	run._lane = content.lanes / 2
	run._across = float(run._lane)
	run._next_at = content.start_clear
	run._lay_track()
	return run


## A separate run in the same state, which goes the same way from here.
## Nothing that happens to one changes the other. The copy starts with no
## events.
func copy() -> RunnerRun:
	var twin := RunnerRun.new()
	twin._content = _content
	twin._shield_seconds = _shield_seconds
	twin._magnet_seconds = _magnet_seconds
	twin._coin_points = _coin_points
	twin._run_seed = _run_seed
	twin._rng = SeededRng.new()
	twin._rng.restore(_rng.snapshot())
	twin._tick = _tick
	twin._distance = _distance
	twin._lane = _lane
	twin._across = _across
	twin._jump_ticks = _jump_ticks
	twin._jump_left = _jump_left
	twin._slide_left = _slide_left
	twin._shield_left = _shield_left
	twin._magnet_left = _magnet_left
	twin._coins = _coins
	twin._over = _over
	twin._ended_by = _ended_by
	twin._rows = _rows.duplicate(true)
	twin._next_index = _next_index
	twin._next_at = _next_at
	twin._pending = _pending.duplicate(true)
	return twin


## Points so far: for the metres run and the coins picked up.
func score() -> int:
	return int(_distance) * _content.metre_points + _coins * _coin_points


## How high the runner's feet are off the ground, in metres.
func height() -> float:
	if _jump_left <= 0 or _jump_ticks <= 0:
		return 0.0
	var progress := 1.0 - float(_jump_left) / float(_jump_ticks)
	return _content.jump_height * 4.0 * progress * (1.0 - progress)


func is_airborne() -> bool:
	return _jump_left > 0


func is_sliding() -> bool:
	return _slide_left > 0


## Seconds of shield and of magnet left; nothing when there is none.
func shield_seconds() -> float:
	return _shield_left * TICK_SECONDS


func magnet_seconds() -> float:
	return _magnet_left * TICK_SECONDS


## How long a shield and a magnet last when picked up in this run.
func shield_length() -> float:
	return _shield_seconds


func magnet_length() -> float:
	return _magnet_seconds


## The rows of track near the runner, nearest first, each as {"index": int,
## "at": float, "cells": Array[int]}. A row keeps its index for as long as
## it is listed, and its cells empty as things are picked up or broken.
func rows() -> Array[Dictionary]:
	var listed: Array[Dictionary] = []
	for row in _rows:
		listed.append({"index": row["index"], "at": row["at"], "cells": row["cells"].duplicate()})
	return listed


## Moves one lane left (-1) or right (1). Fails at the edge of the track and
## once the run is over.
func steer(direction: int) -> Outcome:
	if _over:
		return Outcome.failure(OVER, "The run is over.")
	var target := _lane + signi(direction)
	if direction == 0 or target < 0 or target >= _content.lanes:
		return Outcome.failure(EDGE, "There is no lane there.")
	_lane = target
	events.add({"kind": &"steer", "lane": _lane})
	return Outcome.success(_lane)


## Jumps. A jump ends a slide. Fails in the air and once the run is over.
func jump() -> Outcome:
	if _over:
		return Outcome.failure(OVER, "The run is over.")
	if _jump_left > 0:
		return Outcome.failure(IN_THE_AIR, "Already in the air.")
	_slide_left = 0
	_jump_ticks = _ticks(_content.jump_seconds)
	_jump_left = _jump_ticks
	events.add({"kind": &"jump"})
	return Outcome.success()


## Slides. In the air it comes straight down into the slide. Fails once the
## run is over.
func slide() -> Outcome:
	if _over:
		return Outcome.failure(OVER, "The run is over.")
	_jump_left = 0
	_slide_left = _ticks(_content.slide_seconds)
	events.add({"kind": &"slide"})
	return Outcome.success()


## Advances the run by one tick. Does nothing once it is over.
func step() -> void:
	if _over:
		return
	_tick += 1
	_distance += _content.speed_at(_distance) * TICK_SECONDS
	_across = move_toward(_across, float(_lane), TICK_SECONDS / _content.lane_seconds)
	_jump_left = maxi(_jump_left - 1, 0)
	_slide_left = maxi(_slide_left - 1, 0)
	_count_down_pickups()
	_lay_track()
	for row in _rows:
		if _over:
			break
		if not row["passed"] and row["at"] <= _distance:
			row["passed"] = true
			_meet(row)
	while not _rows.is_empty() and _rows[0]["at"] < _distance - BEHIND:
		_rows.pop_front()


func _count_down_pickups() -> void:
	if _shield_left > 0:
		_shield_left -= 1
		if _shield_left == 0:
			events.add({"kind": &"shield_ended"})
	if _magnet_left > 0:
		_magnet_left -= 1
		if _magnet_left == 0:
			events.add({"kind": &"magnet_ended"})


## What happens as the runner crosses a row.
func _meet(row: Dictionary) -> void:
	var cells: Array = row["cells"]
	var here := clampi(roundi(_across), 0, cells.size() - 1)
	for at in cells.size():
		var mine := at == here
		match cells[at]:
			RunnerDefinitions.Cell.COIN:
				if mine or _magnet_left > 0:
					cells[at] = RunnerDefinitions.Cell.EMPTY
					_coins = mini(_coins + 1, _MAX_COINS)
					events.add({"kind": &"coin", "row": row["index"], "lane": at})
			RunnerDefinitions.Cell.SHIELD:
				if mine:
					cells[at] = RunnerDefinitions.Cell.EMPTY
					_shield_left = _ticks(_shield_seconds)
					events.add({"kind": &"shield", "row": row["index"], "lane": at})
			RunnerDefinitions.Cell.MAGNET:
				if mine:
					cells[at] = RunnerDefinitions.Cell.EMPTY
					_magnet_left = _ticks(_magnet_seconds)
					events.add({"kind": &"magnet", "row": row["index"], "lane": at})
	if _struck_by(cells[here]):
		_strike(row, here)


func _struck_by(cell: int) -> bool:
	match cell:
		RunnerDefinitions.Cell.BLOCK:
			return true
		RunnerDefinitions.Cell.HURDLE:
			return height() < _content.hurdle_height
		RunnerDefinitions.Cell.BEAM:
			return _slide_left <= 0
	return false


func _strike(row: Dictionary, at: int) -> void:
	var cell: int = row["cells"][at]
	if _shield_left > 0:
		_shield_left = 0
		row["cells"][at] = RunnerDefinitions.Cell.EMPTY
		events.add({"kind": &"shield_broken", "row": row["index"], "lane": at, "cell": cell})
		return
	_over = true
	_ended_by = cell
	events.add({"kind": &"hit", "row": row["index"], "lane": at, "cell": cell})


## Lays rows until the track reaches far enough ahead: the rows of a chunk,
## then the gap, then the next chunk the seed picks.
func _lay_track() -> void:
	while _next_at <= _distance + AHEAD:
		if _pending.is_empty():
			_pending = _next_chunk_rows()
		var cells: Array = _pending.pop_front()
		_rows.append(
			{"index": _next_index, "at": _next_at, "cells": cells.duplicate(), "passed": false}
		)
		_next_index += 1
		_next_at += _content.row_spacing


func _next_chunk_rows() -> Array:
	var open: Array[Dictionary] = []
	var total := 0
	for candidate in _content.chunks:
		if candidate["min_distance"] <= _next_at:
			open.append(candidate)
			total += candidate["weight"]
	var rows: Array = []
	if total > 0:
		var drawn := _rng.range_int(1, total)
		for candidate in open:
			drawn -= candidate["weight"]
			if drawn <= 0:
				rows = (candidate["rows"] as Array).duplicate(true)
				break
	var empty: Array[int] = []
	empty.resize(_content.lanes)
	empty.fill(RunnerDefinitions.Cell.EMPTY)
	for gap in maxi(_content.chunk_gap, 1 if rows.is_empty() else 0):
		rows.append(empty.duplicate())
	return rows


static func _boost(boosts: Dictionary, effect: String) -> float:
	var value: Variant = boosts.get(effect, boosts.get(StringName(effect), 0.0))
	if (value is float or value is int) and is_finite(value) and value > 0.0:
		return minf(float(value), 100000.0)
	return 0.0


static func _ticks(seconds: float) -> int:
	return maxi(roundi(seconds * TICKS_PER_SECOND), 1)
