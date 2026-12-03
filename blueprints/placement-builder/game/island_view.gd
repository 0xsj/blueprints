class_name IslandView
extends Node3D
## Draws an IslandMap as sculpted low-poly ground rising out of the sea, with
## trees on forest cells. One cell is one metre; cell (x, y) covers x…x+1 and
## z = y…y+1. The sea surface is at height 0.

const SEA_FLOOR := -0.5
## Ground detail: this many facets across each cell.
const _STEPS_PER_CELL := 3
const _SHORE_PIXELS_PER_CELL := 4

## The height at the middle of a cell of each terrain.
const _HEIGHTS := {
	IslandMap.Terrain.WATER: SEA_FLOOR,
	IslandMap.Terrain.SAND: 0.12,
	IslandMap.Terrain.GRASS: 0.34,
	IslandMap.Terrain.FOREST: 0.4,
	IslandMap.Terrain.ROCK: 0.95,
}
const _COLORS := {
	IslandMap.Terrain.WATER: Color("#c9b98a"),
	IslandMap.Terrain.SAND: Color("#e3cf8f"),
	IslandMap.Terrain.GRASS: Color("#77b255"),
	IslandMap.Terrain.FOREST: Color("#5d9c4b"),
	IslandMap.Terrain.ROCK: Color("#8b9097"),
}
const _SEABED := Color("#3f8a93")
const _DEEP_WATER := Color("#2d7fb3")
const _SHALLOW_WATER := Color("#7fd6d2")
const MODEL_PATH := "res://art/models/%s.glb"
const _TREES_PER_CELL := 3
const _GRID_COLOR := Color(1.0, 1.0, 1.0, 0.16)

var _map: IslandMap
var _water: WaterPlane
var _grid: MeshInstance3D


## The ground height at the middle of a cell.
static func cell_height(map: IslandMap, cell: Vector2i) -> float:
	return _HEIGHTS[map.terrain_at(cell)]


## Where something standing on this cell should be placed.
static func cell_position(map: IslandMap, cell: Vector2i) -> Vector3:
	return Vector3(cell.x + 0.5, cell_height(map, cell), cell.y + 0.5)


## Replaces whatever was drawn with this map.
func show_map(map: IslandMap) -> void:
	for child in get_children():
		child.queue_free()
	_map = map
	var area := Rect2(0.0, 0.0, map.width, map.height)

	var ground := MeshInstance3D.new()
	ground.mesh = TerrainMesh.build(
		area, Vector2i(map.width, map.height) * _STEPS_PER_CELL, height_at, _color_at
	)
	ground.material_override = LookMaterials.vertex_colored()
	add_child(ground)

	_water = WaterPlane.new()
	add_child(_water)
	var shore := WaterPlane.shore_map_from(
		area, Vector2i(map.width, map.height) * _SHORE_PIXELS_PER_CELL, height_at, 0.0, -SEA_FLOOR
	)
	_water.cover(area, shore)
	_water.set_colors(_DEEP_WATER, _SHALLOW_WATER)

	_add_scenery(map)
	_add_grid(map)


## Holds the water still, for reduced motion.
func set_still(still: bool) -> void:
	if _water != null:
		_water.set_still(still)
	LookMaterials.set_still(still)
	Spinner.still = still
	if is_inside_tree():
		get_tree().call_group(LookEffects.SMOKE_GROUP, "set_emitting", not still)


## Shows or hides the lines that mark where buildings can stand.
func show_grid(shown: bool) -> void:
	if _grid != null:
		_grid.visible = shown


## The ground height at any point. Cell middles sit at their terrain's height
## and the ground slopes between them, flattening near each middle so that a
## building has somewhere level to stand.
func height_at(x: float, z: float) -> float:
	var fx := x - 0.5
	var fz := z - 0.5
	var x0 := floori(fx)
	var z0 := floori(fz)
	var tx := smoothstep(0.18, 0.82, fx - x0)
	var tz := smoothstep(0.18, 0.82, fz - z0)
	var near := lerpf(_height_of(x0, z0), _height_of(x0 + 1, z0), tx)
	var far := lerpf(_height_of(x0, z0 + 1), _height_of(x0 + 1, z0 + 1), tx)
	var height := lerpf(near, far, tz)
	# Dry land gets small bumps, more of them the higher it is, so that the
	# facets catch the light differently. The seabed stays smooth.
	var corner := TerrainMesh.jitter(roundi(x * _STEPS_PER_CELL), roundi(z * _STEPS_PER_CELL))
	var roughness := clampf(height, 0.0, 1.0) * 0.22 + 0.03
	return height + (corner - 0.5) * roughness * smoothstep(-0.05, 0.1, height)


func _height_of(x: int, z: int) -> float:
	return _HEIGHTS[_map.terrain_at(Vector2i(x, z))]


func _color_at(x: float, z: float, height: float) -> Color:
	var cell := Vector2i(floori(x), floori(z))
	var color: Color = _COLORS[_map.terrain_at(cell)]
	if height < 0.0:
		# Under water the sand darkens toward the open sea.
		color = _COLORS[IslandMap.Terrain.WATER].lerp(_SEABED, clampf(height / SEA_FLOOR, 0.0, 1.0))
	elif height < 0.1:
		# A strip of wet sand rings the island whatever the terrain above it.
		color = color.lerp(_COLORS[IslandMap.Terrain.SAND], 1.0 - height / 0.1)
	# Each facet is a touch lighter or darker than its neighbours.
	var shade := 0.94 + 0.12 * TerrainMesh.jitter(roundi(x * 31.0), roundi(z * 37.0))
	return Color(color.r * shade, color.g * shade, color.b * shade)


## Trees on forest cells and boulders on rock cells, each kind drawn as one
## batch however many there are.
func _add_scenery(map: IslandMap) -> void:
	var spots := {"tree_pine": [], "tree_round": [], "rock": []}
	for y in map.height:
		for x in map.width:
			var terrain := map.terrain_at(Vector2i(x, y))
			if terrain == IslandMap.Terrain.FOREST:
				for tree in _TREES_PER_CELL:
					var kind := "tree_round" if _chance(x, y, tree, 3) < 0.3 else "tree_pine"
					spots[kind].append(_scatter(x, y, tree, 0.75, 1.25))
			elif terrain == IslandMap.Terrain.ROCK:
				spots["rock"].append(_scatter(x, y, 0, 1.3, 2.1))
	for kind: String in spots:
		_add_batch(kind, spots[kind])


## A position inside a cell, a turn and a size for one piece of scenery, all
## fixed by the cell so the island looks the same every time it is drawn.
func _scatter(x: int, y: int, item: int, smallest: float, largest: float) -> Transform3D:
	var at := Vector2(
		x + 0.18 + 0.64 * _chance(x, y, item, 0), y + 0.18 + 0.64 * _chance(x, y, item, 1)
	)
	var size := lerpf(smallest, largest, _chance(x, y, item, 2))
	var turned := Basis(Vector3.UP, TAU * _chance(x, y, item, 4)).scaled(Vector3.ONE * size)
	return Transform3D(turned, Vector3(at.x, height_at(at.x, at.y) - 0.02, at.y))


func _chance(x: int, y: int, item: int, salt: int) -> float:
	return TerrainMesh.jitter(x * 7 + item * 131 + salt * 17, y * 13 + salt * 29 + item)


func _add_batch(kind: String, placements: Array) -> void:
	if placements.is_empty():
		return
	var model := LookModels.instantiate(MODEL_PATH % kind)
	if model == null:
		return
	# Only the mesh is needed; the model it came in is not kept.
	var mesh := LookModels.first_mesh(model)
	model.free()
	if mesh == null:
		return
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = LookModels.swaying_copy(mesh) if kind.begins_with("tree") else mesh
	batch.instance_count = placements.size()
	for index in placements.size():
		batch.set_instance_transform(index, placements[index])
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = batch
	add_child(instance)


## Lines along the edges of every cell that is not water, following the
## ground. Hidden until a building is being placed.
func _add_grid(map: IslandMap) -> void:
	var lines := ImmediateMesh.new()
	lines.surface_begin(Mesh.PRIMITIVE_LINES)
	var drawn := false
	for y in map.height + 1:
		for x in map.width + 1:
			var here := _is_land(map, x, y)
			# The edge above this corner separates (x, y-1) from (x, y).
			if x < map.width and (_is_land(map, x, y - 1) or here):
				_add_edge(lines, Vector2(x, y), Vector2(x + 1, y))
				drawn = true
			if y < map.height and (_is_land(map, x - 1, y) or here):
				_add_edge(lines, Vector2(x, y), Vector2(x, y + 1))
				drawn = true
	if not drawn:
		return
	lines.surface_end()
	_grid = MeshInstance3D.new()
	_grid.mesh = lines
	_grid.material_override = LookMaterials.translucent(_GRID_COLOR)
	_grid.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_grid.visible = false
	add_child(_grid)


func _add_edge(lines: ImmediateMesh, from: Vector2, to: Vector2) -> void:
	for step in _STEPS_PER_CELL:
		for end: int in [step, step + 1]:
			var point := from.lerp(to, float(end) / _STEPS_PER_CELL)
			lines.surface_add_vertex(
				Vector3(point.x, maxf(height_at(point.x, point.y), 0.0) + 0.03, point.y)
			)


func _is_land(map: IslandMap, x: int, y: int) -> bool:
	return map.terrain_at(Vector2i(x, y)) != IslandMap.Terrain.WATER
