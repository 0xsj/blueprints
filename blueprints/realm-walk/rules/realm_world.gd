class_name RealmWorld
extends RefCounted
## The lie of the land: an island whose height at any place comes from its
## seed by arithmetic alone, so it is the same every time and needs no
## file. It answers how high the ground is, where a body can stand, and
## where it gets to when it walks. The sea is the edge of the world.

## How far apart the points are that the hills are drawn between.
const _GRAIN := 34.0
const _HILLS := 7.0
const _RIPPLE := 1.6
## How much of the way out from the middle the land begins to fall away,
## and how far under the sea its rim is.
const _SHELF := 0.62
const _DROP := 26.0
## How high the land stands before its hills: enough that no hollow
## inland is under the sea, so the sea is only ever the island's edge.
const _BASE := 9.4
## A body stands only where the ground is this far above the sea.
const _DRY := 0.25

## How far across the island's square is, its seed, and the sea's height.
var size := 300.0
var world_seed := 1
var sea := 0.0


static func create(across: float, seed_value: int, sea_level: float = 0.0) -> RealmWorld:
	var world := RealmWorld.new()
	world.size = maxf(across, 40.0)
	world.world_seed = seed_value
	world.sea = sea_level
	return world


## How high the ground is at a place.
func height(point: Vector2) -> float:
	var hills := (
		_noise(point / _GRAIN) * _HILLS
		+ _noise(point / (_GRAIN * 0.31) + Vector2(91, 17)) * _RIPPLE
	)
	var out := maxf(absf(point.x), absf(point.y)) / (size / 2.0)
	var fall := clampf((out - _SHELF) / (1.0 - _SHELF), 0.0, 1.0)
	return hills + _BASE - fall * fall * _DROP


## Whether a body can stand with its middle here: on dry ground, and on
## all sides of it for one with a radius.
func is_open(point: Vector2, radius: float = 0.0) -> bool:
	if maxf(absf(point.x), absf(point.y)) >= size / 2.0:
		return false
	if height(point) < sea + _DRY:
		return false
	if radius <= 0.0:
		return true
	for way: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		if height(point + way * radius) < sea + _DRY:
			return false
	return true


## Where a body gets to, moving from one place by [param step]: all the
## way if it can, else as far as it can along the shore.
func slide(from: Vector2, step: Vector2, radius: float) -> Vector2:
	if is_open(from + step, radius):
		return from + step
	if step.x != 0.0 and is_open(from + Vector2(step.x, 0.0), radius):
		return from + Vector2(step.x, 0.0)
	if step.y != 0.0 and is_open(from + Vector2(0.0, step.y), radius):
		return from + Vector2(0.0, step.y)
	return from


## Whether the straight way between two places stays on dry ground.
func is_clear(from: Vector2, to: Vector2) -> bool:
	var steps := maxi(ceili(from.distance_to(to) / 2.0), 1)
	for index in steps + 1:
		if not is_open(from.lerp(to, float(index) / steps)):
			return false
	return true


## Where to head for to get from one place to another: the place itself,
## since nothing stands inland to go round.
func toward(_from: Vector2, to: Vector2, _radius: float = 0.0) -> Vector2:
	return to


## Smooth hills from -1 to 1, the same for the same place and seed.
func _noise(at: Vector2) -> float:
	var cell := at.floor()
	var part := at - cell
	var ease := part * part * (Vector2(3, 3) - 2.0 * part)
	var x0 := int(cell.x)
	var y0 := int(cell.y)
	var top := lerpf(_corner(x0, y0), _corner(x0 + 1, y0), ease.x)
	var bottom := lerpf(_corner(x0, y0 + 1), _corner(x0 + 1, y0 + 1), ease.x)
	return lerpf(top, bottom, ease.y) * 2.0 - 1.0


## A number from 0 to 1 for a corner of the grid, by mixing its place
## with the seed.
func _corner(x: int, y: int) -> float:
	var mixed := (x * 374761393 + y * 668265263 + world_seed * 2147483647) & 0x7fffffff
	mixed = ((mixed ^ (mixed >> 13)) * 1274126177) & 0x7fffffff
	mixed = mixed ^ (mixed >> 16)
	return float(mixed & 0xffff) / 65535.0
