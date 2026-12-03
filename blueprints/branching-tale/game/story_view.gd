class_name StoryView
extends Node3D
## Draws where a passage is set: one of a few small scenes built from
## plain shapes, with whoever is in it standing there. Add a scene to
## [method _build] for a new place in the story, and a figure to
## [constant PEOPLE] for a new person. It shows what it is given; it
## decides nothing.

## Who can stand in a scene: the colour of their coat and of their hair.
const PEOPLE := {
	&"you": [Color("#3a86d9"), Color("#5b4636")],
	&"maren": [Color("#6c7a89"), Color("#e9edf2")],
	&"tobias": [Color("#8a5a3c"), Color("#2b2118")],
}
const SCENES: Array[StringName] = [&"cottage", &"shore", &"headland", &"tower"]
const _SEA := Color("#3d7ea6")
const _GRASS := Color("#7fa867")
const _SAND := Color("#d9c9a0")
const _ROCK := Color("#7c8794")
const _WALL := Color("#efe6d2")
const _THATCH := Color("#b08d57")
const _WOOD := Color("#7a5a3c")
const _DARK := Color("#2b2f38")
const _GLASS := Color("#cfe9f5")
const _FLAME := Color("#ffb347")
const _SKIN := Color("#f2d0a9")
## Where the people stand, the reader first.
const _PLACES: Array[Vector3] = [
	Vector3(-1.4, 0.0, 1.6), Vector3(0.2, 0.0, 1.9), Vector3(1.5, 0.0, 2.2)
]

var _set: Node3D
var _people: Node3D
var _scene := &""
var _cast: Array[StringName] = []
var _lit := false


func _ready() -> void:
	var sea := _box(self, Vector3(400.0, 0.2, 400.0), _SEA, Vector3(0.0, -0.7, -120.0))
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_people = Node3D.new()
	add_child(_people)


## Shows a scene with these people in it, the reader always among them.
## [param lit] is whether a fire or a lamp there is burning.
func show_scene(scene: StringName, cast: Array[StringName], lit: bool = false) -> void:
	if scene != _scene or lit != _lit:
		_scene = scene
		_lit = lit
		if _set != null:
			_set.free()
		_set = Node3D.new()
		add_child(_set)
		move_child(_set, 0)
		_build(scene, lit)
	_cast = cast.duplicate()
	for child in _people.get_children():
		child.free()
	var standing: Array[StringName] = [&"you"]
	standing.append_array(cast)
	for index in mini(standing.size(), _PLACES.size()):
		var made := person(standing[index])
		made.position = _PLACES[index]
		made.rotation.y = 0.5 - index * 0.5
		_people.add_child(made)


## A person, facing towards positive z; someone the story names and this
## does not know is given the reader's colours.
static func person(who: StringName) -> Node3D:
	var colours: Array = PEOPLE.get(who, PEOPLE[&"you"])
	var node := Node3D.new()
	var body := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.3
	capsule.height = 1.2
	capsule.material = LookMaterials.flat(colours[0])
	body.mesh = capsule
	body.position.y = 0.6
	node.add_child(body)
	_ball(node, 0.24, _SKIN, Vector3(0.0, 1.4, 0.0))
	_ball(node, 0.25, colours[1], Vector3(0.0, 1.5, -0.06))
	return node


func scene_shown() -> StringName:
	return _scene


## How many people are standing in the scene, the reader included.
func people_count() -> int:
	return _people.get_child_count()


func is_lit() -> bool:
	return _lit


## How many shapes the scene is built from, for a test that there is one.
func piece_count() -> int:
	return 0 if _set == null else _set.get_child_count()


func _build(scene: StringName, lit: bool) -> void:
	match scene:
		&"cottage":
			_box(_set, Vector3(26.0, 0.6, 12.0), _GRASS, Vector3(0.0, -0.3, 0.0))
			_box(_set, Vector3(4.2, 2.4, 3.0), _WALL, Vector3(-0.6, 1.2, -1.6))
			_roof(Vector3(-0.6, 2.4, -1.6), 4.8, 3.6)
			_box(_set, Vector3(0.8, 1.5, 0.1), _WOOD, Vector3(-0.2, 0.75, -0.06))
			_box(
				_set,
				Vector3(0.7, 0.7, 0.1),
				_GLASS if not lit else _FLAME,
				Vector3(-1.7, 1.4, -0.06)
			)
			_box(_set, Vector3(0.6, 1.2, 0.6), _ROCK, Vector3(0.9, 3.4, -1.9))
			_box(_set, Vector3(2.0, 1.4, 1.6), _WOOD, Vector3(4.0, 0.7, -1.8))
			_box(_set, Vector3(2.3, 0.2, 1.9), _THATCH, Vector3(4.0, 1.5, -1.8))
		&"shore":
			_box(_set, Vector3(26.0, 0.5, 9.0), _SAND, Vector3(0.0, -0.4, 1.5))
			for rock: Vector3 in [
				Vector3(-4.2, 0.2, -1.0), Vector3(4.6, 0.3, 0.4), Vector3(3.4, 0.1, -2.0)
			]:
				_box(_set, Vector3(1.4, 0.9, 1.1), _ROCK, rock)
			var hull := _box(_set, Vector3(3.0, 0.6, 1.1), _WOOD, Vector3(-2.6, 0.2, -0.6))
			hull.rotation = Vector3(0.0, 0.4, 0.5)
			_box(_set, Vector3(0.08, 0.08, 2.2), _DARK, Vector3(-0.8, 0.0, -0.2)).rotation.y = 0.9
		&"headland":
			_box(_set, Vector3(12.0, 1.6, 8.0), _ROCK, Vector3(0.0, -0.8, 0.5))
			_box(_set, Vector3(5.0, 1.2, 4.0), _ROCK.darkened(0.15), Vector3(-5.5, -0.9, -2.0))
			_box(_set, Vector3(2.4, 2.0, 2.0), _ROCK.lightened(0.1), Vector3(3.6, 0.6, -1.8))
			_fire(Vector3(1.2, 0.0, -0.4), lit)
		&"tower":
			_box(_set, Vector3(14.0, 1.2, 8.0), _ROCK, Vector3(0.0, -0.6, 0.5))
			_round(_set, 1.5, 6.0, _WALL, Vector3(1.0, 3.0, -2.0))
			_round(_set, 1.2, 1.3, _FLAME if lit else _GLASS, Vector3(1.0, 6.65, -2.0))
			var cap := _round(_set, 1.5, 1.0, _DARK, Vector3(1.0, 7.8, -2.0))
			(cap.mesh as CylinderMesh).top_radius = 0.0
			_box(_set, Vector3(0.8, 1.6, 0.1), _WOOD, Vector3(1.0, 0.8, -0.5))
		_:
			_box(_set, Vector3(26.0, 0.6, 12.0), _GRASS, Vector3(0.0, -0.3, 0.0))


func _roof(at: Vector3, width: float, depth: float) -> void:
	var roof := MeshInstance3D.new()
	var prism := PrismMesh.new()
	prism.size = Vector3(depth, 1.5, width)
	prism.material = LookMaterials.flat(_THATCH)
	roof.mesh = prism
	roof.position = at + Vector3(0.0, 0.75, 0.0)
	roof.rotation.y = PI / 2.0
	_set.add_child(roof)


func _fire(at: Vector3, lit: bool) -> void:
	for turn: float in [0.0, 1.0, 2.0]:
		var log_piece := _box(_set, Vector3(1.3, 0.2, 0.22), _WOOD, at + Vector3(0.0, 0.12, 0.0))
		log_piece.rotation.y = turn * PI / 3.0
	if not lit:
		return
	var flame := _round(_set, 0.42, 1.3, _FLAME, at + Vector3(0.0, 0.85, 0.0))
	(flame.mesh as CylinderMesh).top_radius = 0.0
	(flame.mesh as CylinderMesh).radial_segments = 6
	(flame.mesh as CylinderMesh).material = LookMaterials.unshaded(_FLAME)
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var glow := OmniLight3D.new()
	glow.light_color = _FLAME
	glow.light_energy = 2.5
	glow.omni_range = 9.0
	glow.position = at + Vector3(0.0, 1.2, 0.0)
	_set.add_child(glow)


static func _box(parent: Node3D, size: Vector3, color: Color, at: Vector3) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = LookMaterials.flat(color)
	instance.mesh = mesh
	instance.position = at
	parent.add_child(instance)
	return instance


static func _ball(parent: Node3D, radius: float, color: Color, at: Vector3) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.material = LookMaterials.flat(color)
	instance.mesh = mesh
	instance.position = at
	parent.add_child(instance)
	return instance


static func _round(
	parent: Node3D, radius: float, height: float, color: Color, at: Vector3
) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 20
	mesh.rings = 1
	mesh.material = LookMaterials.flat(color)
	instance.mesh = mesh
	instance.position = at
	parent.add_child(instance)
	return instance
