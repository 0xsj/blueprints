class_name IslandMap
extends RefCounted
## A rectangular grid of terrain cells, generated from a seed or read from
## rows of text. The contract is contracts/behavior/placement-builder.md.

enum Terrain { WATER, SAND, GRASS, FOREST, ROCK }

const TERRAIN_NAMES: Array[StringName] = [&"water", &"sand", &"grass", &"forest", &"rock"]
const MIN_SIZE := 8
const MAX_SIZE := 64

const _SYMBOLS := "~.gfr"
const _LATTICE := 5
const _MAX_ATTEMPTS := 8
## A generated island has at least this share of its cells as grass.
const _MIN_GRASS_SHARE := 0.18

var width: int:
	get:
		return _width

var height: int:
	get:
		return _height

var _width: int = 0
var _height: int = 0
var _cells := PackedByteArray()


## Builds a map from equal-length rows using ~ water, . sand, g grass,
## f forest and r rock. Intended for fixtures and hand-made levels.
static func from_rows(rows: PackedStringArray) -> Outcome:
	if rows.is_empty() or rows.size() > MAX_SIZE:
		return Outcome.failure(&"invalid_map", "A map needs 1 to %d rows." % MAX_SIZE)
	var row_width := rows[0].length()
	if row_width == 0 or row_width > MAX_SIZE:
		return Outcome.failure(&"invalid_map", "A row needs 1 to %d cells." % MAX_SIZE)
	var map := IslandMap.new()
	map._width = row_width
	map._height = rows.size()
	map._cells.resize(row_width * rows.size())
	for y in rows.size():
		var row := rows[y]
		if row.length() != row_width:
			return Outcome.failure(&"invalid_map", "Row %d has a different length." % y)
		for x in row_width:
			var terrain := _SYMBOLS.find(row[x])
			if terrain < 0:
				return Outcome.failure(
					&"invalid_map", "Row %d has unknown cell '%s'." % [y, row[x]]
				)
			map._cells[y * row_width + x] = terrain
	return Outcome.success(map)


## Generates an island surrounded by water. The same stream position always
## gives the same island. Sizes are clamped to MIN_SIZE…MAX_SIZE.
static func generate(map_width: int, map_height: int, rng: SeededRng) -> IslandMap:
	var map := IslandMap.new()
	map._width = clampi(map_width, MIN_SIZE, MAX_SIZE)
	map._height = clampi(map_height, MIN_SIZE, MAX_SIZE)
	map._cells.resize(map._width * map._height)
	var needed := int(map._width * map._height * _MIN_GRASS_SHARE)
	for attempt in _MAX_ATTEMPTS:
		map._fill(rng)
		if map.count_of(Terrain.GRASS) >= needed:
			break
	return map


static func terrain_from_name(terrain_name: StringName) -> int:
	return TERRAIN_NAMES.find(terrain_name)


func contains(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < _width and cell.y < _height


## The terrain at a cell; cells outside the map are water.
func terrain_at(cell: Vector2i) -> Terrain:
	if not contains(cell):
		return Terrain.WATER
	return _cells[cell.y * _width + cell.x] as Terrain


func count_of(terrain: Terrain) -> int:
	return _cells.count(terrain)


func to_rows() -> PackedStringArray:
	var rows := PackedStringArray()
	for y in _height:
		var row := ""
		for x in _width:
			row += _SYMBOLS[_cells[y * _width + x]]
		rows.append(row)
	return rows


func _fill(rng: SeededRng) -> void:
	var land_noise := _lattice(rng)
	var forest_noise := _lattice(rng)
	for y in _height:
		for x in _width:
			var u := (x + 0.5) / _width
			var v := (y + 0.5) / _height
			var terrain := Terrain.WATER
			var on_border := x == 0 or y == 0 or x == _width - 1 or y == _height - 1
			if not on_border:
				var offset := Vector2(u - 0.5, v - 0.5) * 2.0
				var elevation := (1.0 - offset.length()) * 0.8 + _sample(land_noise, u, v) * 0.5
				if elevation > 1.02:
					terrain = Terrain.ROCK
				elif elevation > 0.52:
					terrain = Terrain.GRASS
					if _sample(forest_noise, u, v) > 0.6:
						terrain = Terrain.FOREST
				elif elevation > 0.42:
					terrain = Terrain.SAND
			_cells[y * _width + x] = terrain


static func _lattice(rng: SeededRng) -> PackedFloat32Array:
	var values := PackedFloat32Array()
	var side := _LATTICE + 1
	values.resize(side * side)
	for index in values.size():
		values[index] = rng.next_float()
	return values


## Smoothly interpolated lattice value at u, v in 0…1.
static func _sample(lattice: PackedFloat32Array, u: float, v: float) -> float:
	var side := _LATTICE + 1
	var fx := clampf(u, 0.0, 1.0) * _LATTICE
	var fy := clampf(v, 0.0, 1.0) * _LATTICE
	var x0 := mini(int(fx), _LATTICE - 1)
	var y0 := mini(int(fy), _LATTICE - 1)
	var tx := smoothstep(0.0, 1.0, fx - x0)
	var ty := smoothstep(0.0, 1.0, fy - y0)
	var top := lerpf(lattice[y0 * side + x0], lattice[y0 * side + x0 + 1], tx)
	var bottom := lerpf(lattice[(y0 + 1) * side + x0], lattice[(y0 + 1) * side + x0 + 1], tx)
	return lerpf(top, bottom, ty)
