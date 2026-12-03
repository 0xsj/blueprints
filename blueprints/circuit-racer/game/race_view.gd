class_name RaceView
extends Node3D
## Draws a race: the track laid on grass, trees beside it, and the cars.
## Everything is plain shapes made in code; return your own model from
## [method car_figure] to replace the cars. It shows what it is given; it
## decides nothing.

const PLAYER := Color("#d1495b")
const _GRASS := Color("#79ad5c")
const _ROAD := Color("#5a5f6b")
const _KERB := Color("#e9edf2")
const _KERB_OTHER := Color("#d1495b")
const _LINE := Color("#f4f6f8")
const _TRUNK := Color("#6b4a34")
const _LEAF := Color("#3f8f4f")
const _DARK := Color("#23262d")
const _GLASS := Color("#9fd8f0")
const _KERB_WIDTH := 0.7
## A tree stands beside every so many points of the line.
const _TREE_EVERY := 9
const _TREE_CLEAR := 4.0

var _track: Dictionary = {}
var _ground: Node3D
var _car_parent: Node3D
## Car id to the node drawn for it.
var _cars: Dictionary = {}
var _tree_count := 0


func _ready() -> void:
	_car_parent = Node3D.new()
	add_child(_car_parent)


## A car in this colour, facing towards negative z.
static func car_figure(color: Color) -> Node3D:
	var node := Node3D.new()
	_add_box(node, Vector3(1.9, 0.5, 4.0), color, Vector3(0.0, 0.55, 0.0))
	_add_box(node, Vector3(1.6, 0.45, 1.8), _GLASS, Vector3(0.0, 1.0, 0.3))
	_add_box(node, Vector3(1.7, 0.08, 1.9), color, Vector3(0.0, 1.26, 0.3))
	_add_box(node, Vector3(1.9, 0.14, 0.5), _DARK, Vector3(0.0, 0.95, 1.85))
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var wheel := MeshInstance3D.new()
		var tyre := CylinderMesh.new()
		tyre.top_radius = 0.38
		tyre.bottom_radius = 0.38
		tyre.height = 0.3
		tyre.radial_segments = 12
		tyre.material = LookMaterials.flat(_DARK)
		wheel.mesh = tyre
		wheel.rotation.z = PI / 2.0
		wheel.position = Vector3(corner.x * 0.98, 0.38, corner.y * 1.25)
		node.add_child(wheel)
	return node


## Lays a race's track and stands its cars on the grid.
func build(run: RaceRun) -> void:
	_track = run.track
	if _ground != null:
		_ground.free()
	_ground = Node3D.new()
	add_child(_ground)
	move_child(_ground, 0)
	var grass := _add_box(_ground, Vector3(1200.0, 0.2, 1200.0), _GRASS, Vector3(0.0, -0.12, 0.0))
	grass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lay_road()
	_plant_trees()
	for child in _car_parent.get_children():
		child.free()
	_cars.clear()
	for car in run.cars:
		var made := car_figure(PLAYER if car["id"] == &"player" else (car["color"] as Color))
		_car_parent.add_child(made)
		_cars[car["id"]] = made
	refresh(run)


## Puts every car where the race has it.
func refresh(run: RaceRun) -> void:
	for car in run.cars:
		var node: Node3D = _cars.get(car["id"])
		if node == null:
			continue
		node.position = spot(car["at"])
		node.rotation.y = -float(car["heading"]) - PI / 2.0


## Where a place in the race is in the world.
static func spot(at: Vector2) -> Vector3:
	return Vector3(at.x, 0.0, at.y)


func car_node(id: StringName) -> Node3D:
	return _cars.get(id)


func car_count() -> int:
	return _cars.size()


func tree_count() -> int:
	return _tree_count


## The road as one mesh: a strip of tarmac along the line with a kerb down
## each side, striped, and a line across at the start.
func _lay_road() -> void:
	var line: PackedVector2Array = _track["line"]
	var half: float = float(_track["width"]) / 2.0
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index in line.size():
		var next := (index + 1) % line.size()
		var across_here := _across(index)
		var across_next := _across(next)
		_quad(surface, line[index], line[next], across_here, across_next, -half, half, 0.0, _ROAD)
		var stripe := _KERB if (index / 2) % 2 == 0 else _KERB_OTHER
		for side: float in [-1.0, 1.0]:
			var inner := side * half
			var outer := side * (half + _KERB_WIDTH)
			_quad(
				surface,
				line[index],
				line[next],
				across_here,
				across_next,
				minf(inner, outer),
				maxf(inner, outer),
				0.01,
				stripe
			)
	surface.generate_normals()
	var road := MeshInstance3D.new()
	var mesh := surface.commit()
	mesh.surface_set_material(0, LookMaterials.vertex_colored())
	road.mesh = mesh
	road.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ground.add_child(road)
	var start := _add_box(_ground, Vector3(half * 2.0, 0.02, 0.9), _LINE, spot(line[0]))
	start.position.y = 0.02
	start.rotation.y = -RaceDefinitions.direction(_track, 0) - PI / 2.0
	start.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## The way across the track at a point of its line, as a unit vector.
func _across(index: int) -> Vector2:
	return Vector2.from_angle(RaceDefinitions.direction(_track, index) + PI / 2.0)


static func _quad(
	surface: SurfaceTool,
	here: Vector2,
	next: Vector2,
	across_here: Vector2,
	across_next: Vector2,
	from: float,
	to: float,
	height: float,
	color: Color
) -> void:
	var corners: Array[Vector2] = [
		here + across_here * from,
		here + across_here * to,
		next + across_next * to,
		next + across_next * from,
	]
	surface.set_color(color)
	for corner: int in [0, 2, 1, 0, 3, 2]:
		surface.set_color(color)
		surface.add_vertex(Vector3(corners[corner].x, height, corners[corner].y))


## Trees along both sides of the track, wherever one would not stand on
## another stretch of it.
func _plant_trees() -> void:
	_tree_count = 0
	var line: PackedVector2Array = _track["line"]
	var half: float = float(_track["width"]) / 2.0
	for index in range(0, line.size(), _TREE_EVERY):
		for side: float in [-1.0, 1.0]:
			# The same every time, and different from one tree to the next.
			var out := half + 5.0 + float((index * 7 + int(side) * 3) % 11)
			var at := line[index] + _across(index) * side * out
			if _is_clear(at, half + _TREE_CLEAR):
				_add_tree(at, 3.0 + float(index % 5) * 0.6)
				_tree_count += 1


func _is_clear(at: Vector2, room: float) -> bool:
	for point in _track["line"] as PackedVector2Array:
		if at.distance_to(point) < room:
			return false
	return true


func _add_tree(at: Vector2, height: float) -> void:
	_add_box(
		_ground, Vector3(0.4, height * 0.4, 0.4), _TRUNK, spot(at) + Vector3(0, height * 0.2, 0)
	)
	var leaves := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = height * 0.38
	cone.height = height * 0.8
	cone.radial_segments = 7
	cone.rings = 1
	cone.material = LookMaterials.flat(_LEAF)
	leaves.mesh = cone
	leaves.position = spot(at) + Vector3(0.0, height * 0.75, 0.0)
	_ground.add_child(leaves)


static func _add_box(parent: Node3D, size: Vector3, color: Color, at: Vector3) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = LookMaterials.flat(color)
	instance.mesh = mesh
	instance.position = at
	parent.add_child(instance)
	return instance
