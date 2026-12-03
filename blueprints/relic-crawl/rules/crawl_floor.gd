class_name CrawlFloor
extends RefCounted
## The shape of one floor: a chain of rooms joined by passages, laid out
## by chance from a seed. It answers where a body can stand and which way
## to go round a corner. It holds no enemies; the run puts those in.

## How far apart the middles of neighbouring rooms are.
const PITCH := 22.0
const _ROOM_LEAST := 11
const _ROOM_MOST := 16
const _PASSAGE := 4.4
## How finely a line is walked to see whether it is clear.
const _SIGHT_STEP := 0.5
const _EDGE := 0.001
## How far to either side an opening is looked for, nearest first.
const _EASE: Array[float] = [0.2, 0.4, 0.7]

## The rooms, in the order they are passed through; and with the passages
## between them, everywhere that can be stood on.
var rooms: Array[Rect2] = []
var open: Array[Rect2] = []


## Lays out a floor of this many rooms. Each room after the first lies
## east, north or south of the one before, never where a room already is.
static func build(room_count: int, rng: SeededRng) -> CrawlFloor:
	var floor := CrawlFloor.new()
	var cell := Vector2i.ZERO
	var taken := {cell: true}
	for index in maxi(room_count, 2):
		if index > 0:
			var ways: Array[Vector2i] = [Vector2i(1, 0)]
			for way: Vector2i in [Vector2i(0, 1), Vector2i(0, -1)]:
				if not taken.has(cell + way):
					ways.append(way)
			# East twice as often as not, so a floor mostly runs one way.
			ways.append(Vector2i(1, 0))
			cell += rng.pick(ways) as Vector2i
			taken[cell] = true
		var size := Vector2(
			rng.range_int(_ROOM_LEAST, _ROOM_MOST), rng.range_int(_ROOM_LEAST, _ROOM_MOST)
		)
		var middle := Vector2(cell) * PITCH
		floor.rooms.append(Rect2(middle - size / 2.0, size))
	floor.open = floor.rooms.duplicate()
	for index in range(1, floor.rooms.size()):
		var from := floor.rooms[index - 1].get_center()
		var to := floor.rooms[index].get_center()
		var corner := Vector2(minf(from.x, to.x), minf(from.y, to.y))
		var passage := Rect2(corner, (to - from).abs()).grow(_PASSAGE / 2.0)
		floor.open.append(passage)
	return floor


func middle(room: int) -> Vector2:
	return rooms[clampi(room, 0, rooms.size() - 1)].get_center()


## Whether a body of this radius can stand with its middle here.
func is_open(point: Vector2, radius: float = 0.0) -> bool:
	for area in open:
		if area.grow(-radius).has_point(point):
			return true
	return false


## Where a body gets to, moving from one place by [param step]: all the
## way if it can, else as far as it can along each wall. One stopped dead
## beside an opening it has just missed is eased sideways into it, so a
## doorway does not catch on its corners.
func slide(from: Vector2, step: Vector2, radius: float) -> Vector2:
	if is_open(from + step, radius):
		return from + step
	if step.x != 0.0 and is_open(from + Vector2(step.x, 0.0), radius):
		return from + Vector2(step.x, 0.0)
	if step.y != 0.0 and is_open(from + Vector2(0.0, step.y), radius):
		return from + Vector2(0.0, step.y)
	var across := step.orthogonal().normalized()
	for reach: float in _EASE:
		for side: float in [1.0, -1.0]:
			if is_open(from + across * side * reach + step, radius):
				var eased: Vector2 = from + across * side * minf(step.length(), reach)
				return eased if is_open(eased, radius) else from
	return from


## The nearest place to a point where a body of this radius can stand:
## the point itself when it can stand there.
func nearest_open(point: Vector2, radius: float = 0.0) -> Vector2:
	var best := point
	var least := INF
	for area in open:
		var inner := area.grow(-radius)
		if inner.size.x <= 0.0 or inner.size.y <= 0.0:
			continue
		# A rectangle does not hold its far edges, so stop just short of them.
		var held := point.clamp(inner.position, inner.end - Vector2(_EDGE, _EDGE))
		var away := held.distance_squared_to(point)
		if away < least:
			least = away
			best = held
	return best


## Which room a place is in, or the nearer room's when it is in a passage.
func room_at(point: Vector2) -> int:
	var nearest := 0
	var least := INF
	for index in rooms.size():
		if rooms[index].has_point(point):
			return index
		var away := rooms[index].get_center().distance_squared_to(point)
		if away < least:
			least = away
			nearest = index
	return nearest


## Whether nothing stands between two places.
func is_clear(from: Vector2, to: Vector2, radius: float = 0.0) -> bool:
	var steps := maxi(ceili(from.distance_to(to) / _SIGHT_STEP), 1)
	for index in steps + 1:
		if not is_open(from.lerp(to, float(index) / steps), radius):
			return false
	return true


## Where to head for to get from one place to another: the place itself
## when the way is clear, else the middle of the next room on the way, by
## way of the middle of this one if that is what can be reached.
func toward(from: Vector2, to: Vector2, radius: float = 0.0) -> Vector2:
	if is_clear(from, to, radius):
		return to
	var here := room_at(from)
	var there := room_at(to)
	if here == there:
		return to
	var next := here + signi(there - here)
	if is_clear(from, middle(next), radius):
		return middle(next)
	return middle(here)


## A place in a room by chance, this far in from its walls.
func spot_in(room: int, rng: SeededRng, inset: float = 1.5) -> Vector2:
	var area := rooms[clampi(room, 0, rooms.size() - 1)].grow(-inset)
	return area.position + Vector2(rng.next_float(), rng.next_float()) * area.size
