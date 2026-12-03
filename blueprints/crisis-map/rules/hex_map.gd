class_name HexMap
extends RefCounted
## A set of hexagonal regions and which ones touch. Regions are identified by
## their index; their axial coordinates (q, r) are kept for drawing. The
## contract is contracts/behavior/crisis-map.md.

## The six neighbour directions in axial coordinates, starting east and going
## anticlockwise. A wind direction is an index into this list.
const DIRECTIONS: Array[Vector2i] = [
	Vector2i(1, 0),
	Vector2i(1, -1),
	Vector2i(0, -1),
	Vector2i(-1, 0),
	Vector2i(-1, 1),
	Vector2i(0, 1),
]
const DIRECTION_NAMES: Array[String] = [
	"east", "north-east", "north-west", "west", "south-west", "south-east"
]
const MAX_RADIUS := 6
const MAX_CELLS := 200
const NONE := -1

var _cells: Array[Vector2i] = []
var _index: Dictionary = {}
var _neighbours := PackedInt32Array()


## A filled hexagon of regions: 1 at radius 0, 7 at radius 1, 19 at radius 2.
## The radius is clamped to 0…MAX_RADIUS.
static func disc(radius: int) -> HexMap:
	var size := clampi(radius, 0, MAX_RADIUS)
	var cells: Array[Vector2i] = []
	for r in range(-size, size + 1):
		for q in range(maxi(-size, -r - size), mini(size, -r + size) + 1):
			cells.append(Vector2i(q, r))
	return from_cells(cells).value()


## A map of exactly these coordinates, for fixtures and hand-made maps.
## Refuses an empty list, too many cells, or a coordinate given twice.
static func from_cells(cells: Array[Vector2i]) -> Outcome:
	if cells.is_empty() or cells.size() > MAX_CELLS:
		return Outcome.failure(&"invalid_map", "A map needs 1 to %d regions." % MAX_CELLS)
	var map := HexMap.new()
	for cell in cells:
		if map._index.has(cell):
			return Outcome.failure(&"invalid_map", "Region %s is listed twice." % cell)
		map._index[cell] = map._cells.size()
		map._cells.append(cell)
	map._neighbours.resize(map._cells.size() * DIRECTIONS.size())
	for index in map._cells.size():
		for direction in DIRECTIONS.size():
			var other: Vector2i = map._cells[index] + DIRECTIONS[direction]
			map._neighbours[index * DIRECTIONS.size() + direction] = map._index.get(other, NONE)
	return Outcome.success(map)


func size() -> int:
	return _cells.size()


func has(index: int) -> bool:
	return index >= 0 and index < _cells.size()


## The axial coordinate of a region; (0, 0) for an unknown index.
func cell(index: int) -> Vector2i:
	return _cells[index] if has(index) else Vector2i.ZERO


## The region at a coordinate, or NONE.
func index_of(coordinate: Vector2i) -> int:
	return _index.get(coordinate, NONE)


## The region next to this one in a direction (0…5), or NONE at the edge of
## the map or for an unknown index or direction.
func neighbour(index: int, direction: int) -> int:
	if not has(index) or direction < 0 or direction >= DIRECTIONS.size():
		return NONE
	return _neighbours[index * DIRECTIONS.size() + direction]


## Every region touching this one.
func neighbours(index: int) -> PackedInt32Array:
	var found := PackedInt32Array()
	for direction in DIRECTIONS.size():
		var other := neighbour(index, direction)
		if other != NONE:
			found.append(other)
	return found


## How many steps from one region to another across the grid, whether or
## not the regions between are part of the map; 0 for an unknown index.
func distance(from: int, to: int) -> int:
	if not has(from) or not has(to):
		return 0
	var gap := cell(to) - cell(from)
	return (absi(gap.x) + absi(gap.y) + absi(gap.x + gap.y)) / 2


## Where a region's centre sits on a flat plane, for pointy-topped hexagons
## whose corners are [param hex_size] from their centre.
func position(index: int, hex_size: float = 1.0) -> Vector2:
	var coordinate := cell(index)
	return Vector2(
		hex_size * sqrt(3.0) * (coordinate.x + coordinate.y * 0.5), hex_size * 1.5 * coordinate.y
	)
