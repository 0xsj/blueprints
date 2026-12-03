class_name DeckView
extends Node3D
## Draws a fight: the player on the left of a round floor, the enemies on
## the right, and a ring under the one aimed at. Everything is plain
## shapes made in code; return your own models from the two figure
## functions to replace them. It shows what it is given; it decides
## nothing.

const _FLOOR := Color("#8f86ad")
const _FLOOR_EDGE := Color("#6c648a")
const _BODY := Color("#3a86d9")
const _SKIN := Color("#f2d0a9")
const _CAP := Color("#f2c230")
const _DARK := Color("#23202e")
const _AIM := Color(1.0, 0.9, 0.4, 0.75)
const _FIRE := Color("#f2a13a")
const _LOG := Color("#6b4a34")
const _PLAYER_AT := Vector3(-3.4, 0.0, 0.0)
const _FIRST_ENEMY := 0.2
const _ENEMY_GAP := 2.3

## When true nothing flinches, for reduced motion.
var still := false

var _player: Node3D
var _enemy_parent: Node3D
var _enemies: Array[Node3D] = []
var _aim: MeshInstance3D
var _fire: Node3D


func _ready() -> void:
	_add_cylinder(self, 7.5, 0.3, _FLOOR, Vector3(0.0, -0.15, 0.0), 40)
	_add_cylinder(self, 8.0, 0.2, _FLOOR_EDGE, Vector3(0.0, -0.3, 0.0), 40)
	_player = player_figure()
	_player.position = _PLAYER_AT
	_player.rotation.y = -PI / 2.0
	add_child(_player)
	_enemy_parent = Node3D.new()
	add_child(_enemy_parent)
	_aim = _add_cylinder(self, 1.0, 0.03, Color.WHITE, Vector3.ZERO, 32)
	(_aim.mesh as CylinderMesh).material = LookMaterials.translucent(_AIM)
	_aim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_aim.visible = false
	_fire = Node3D.new()
	_add_box(_fire, Vector3(1.0, 0.18, 0.2), _LOG, Vector3(0.0, 0.09, 0.0)).rotation.y = 0.6
	_add_box(_fire, Vector3(1.0, 0.18, 0.2), _LOG, Vector3(0.0, 0.12, 0.0)).rotation.y = -0.6
	var flame := _add_cylinder(_fire, 0.3, 0.8, _FIRE, Vector3(0.0, 0.55, 0.0), 6)
	(flame.mesh as CylinderMesh).top_radius = 0.0
	(flame.mesh as CylinderMesh).material = LookMaterials.unshaded(_FIRE)
	_fire.position = Vector3(1.2, 0.0, 0.0)
	_fire.visible = false
	add_child(_fire)


## The player, facing towards negative z.
static func player_figure() -> Node3D:
	var node := Node3D.new()
	var body := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.36
	capsule.height = 1.1
	capsule.material = LookMaterials.flat(_BODY)
	body.mesh = capsule
	body.position.y = 0.55
	node.add_child(body)
	_add_sphere(node, 0.3, _SKIN, Vector3(0.0, 1.35, 0.0))
	_add_box(node, Vector3(0.56, 0.12, 0.56), _CAP, Vector3(0.0, 1.62, 0.0))
	_add_box(node, Vector3(0.1, 1.1, 0.1), _DARK, Vector3(0.48, 0.9, -0.2))
	return node


## An enemy of this size and colour, facing towards negative z.
static func enemy_figure(size: float, color: Color) -> Node3D:
	var node := Node3D.new()
	var radius := 0.6 * size
	var body := _add_sphere(node, radius, color, Vector3(0.0, radius * 0.9, 0.0))
	body.scale.y = 0.9
	_add_sphere(node, radius * 0.16, _DARK, Vector3(-radius * 0.35, radius * 1.15, -radius * 0.8))
	_add_sphere(node, radius * 0.16, _DARK, Vector3(radius * 0.35, radius * 1.15, -radius * 0.8))
	_add_box(
		node,
		Vector3(radius * 0.7, radius * 0.08, 0.05),
		_DARK,
		Vector3(0.0, radius * 0.7, -radius * 0.9)
	)
	return node


## Stands a fight's enemies on the floor, in place of whoever was there.
func show_battle(battle: DeckBattle) -> void:
	_fire.visible = false
	for child in _enemy_parent.get_children():
		child.free()
	_enemies.clear()
	var count := battle.enemies.size()
	for index in count:
		var described := battle.content.enemy(battle.enemies[index]["kind"])
		var made := enemy_figure(described["size"], described["color"])
		made.position = Vector3(_FIRST_ENEMY + index * _ENEMY_GAP, 0.0, (index % 2) * 0.8 - 0.3)
		made.rotation.y = PI / 2.0
		_enemy_parent.add_child(made)
		_enemies.append(made)
	refresh(battle)


## A rest: nobody to fight, and a fire to sit by.
func show_rest() -> void:
	for child in _enemy_parent.get_children():
		child.free()
	_enemies.clear()
	_aim.visible = false
	_fire.visible = true


## Shows who still stands and who is aimed at.
func refresh(battle: DeckBattle) -> void:
	if _enemies.size() != battle.enemies.size():
		show_battle(battle)
		return
	for index in _enemies.size():
		_enemies[index].visible = battle.enemies[index]["health"] > 0
	var aimed := battle.target
	var standing := aimed >= 0 and aimed < _enemies.size() and _enemies[aimed].visible
	_aim.visible = standing and not battle.is_over()
	if standing:
		var size: float = battle.content.enemy(battle.enemies[aimed]["kind"])["size"]
		_aim.position = _enemies[aimed].position + Vector3(0.0, 0.02, 0.0)
		_aim.scale = Vector3(size * 0.9, 1.0, size * 0.9)


## An enemy flinches at being hit.
func hit_enemy(index: int) -> void:
	if index >= 0 and index < _enemies.size():
		_flinch(_enemies[index], Vector3(0.25, 0.0, 0.0))


## The player flinches at being hit.
func hit_player() -> void:
	_flinch(_player, Vector3(-0.25, 0.0, 0.0))


func enemy_count() -> int:
	return _enemies.size()


## How many enemies are drawn standing.
func standing_count() -> int:
	var standing := 0
	for node in _enemies:
		standing += 1 if node.visible else 0
	return standing


func aim_shown() -> bool:
	return _aim.visible


func rest_shown() -> bool:
	return _fire.visible


func _flinch(node: Node3D, push: Vector3) -> void:
	if still or not is_inside_tree():
		return
	var home: Vector3 = node.get_meta(&"home", node.position)
	node.set_meta(&"home", home)
	node.position = home
	var tween := create_tween()
	tween.tween_property(node, "position", home + push, 0.06)
	tween.tween_property(node, "position", home, 0.12)


static func _add_box(parent: Node3D, size: Vector3, color: Color, at: Vector3) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = LookMaterials.flat(color)
	instance.mesh = mesh
	instance.position = at
	parent.add_child(instance)
	return instance


static func _add_sphere(parent: Node3D, radius: float, color: Color, at: Vector3) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.material = LookMaterials.flat(color)
	instance.mesh = mesh
	instance.position = at
	parent.add_child(instance)
	return instance


static func _add_cylinder(
	parent: Node3D, radius: float, height: float, color: Color, at: Vector3, sides: int
) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = sides
	mesh.rings = 1
	mesh.material = LookMaterials.flat(color)
	instance.mesh = mesh
	instance.position = at
	parent.add_child(instance)
	return instance
