class_name SurvivorView
extends Node3D
## Draws a run: the arena, the player, and everything that moves in it.
## The run is stepped fewer times a second than the screen is drawn, so
## each thing is eased towards where the run has it. It shows what it is
## given; it decides nothing.

## How quickly a thing drawn catches up with where the run has it.
const _EASE := 22.0
const _PULSE := Color(0.23, 0.53, 0.85, 0.2)
const _PULSE_SECONDS := 0.3

## When true things are put where they belong at once and nothing bursts,
## for reduced motion.
var still := false

var _content: SurvivorDefinitions
var _ground: Node3D
var _player: Node3D
var _enemy_parent: Node3D
var _bolt_parent: Node3D
var _blade_parent: Node3D
var _gem_parent: Node3D
var _effects: Node3D
## Enemy id to the node drawn for it, and where it is heading.
var _enemies: Dictionary = {}
var _targets: Dictionary = {}
var _player_target := Vector3.ZERO
var _bolt_color := Color.WHITE
var _blade_color := Color.WHITE


func _ready() -> void:
	_enemy_parent = Node3D.new()
	add_child(_enemy_parent)
	_bolt_parent = Node3D.new()
	add_child(_bolt_parent)
	_blade_parent = Node3D.new()
	add_child(_blade_parent)
	_gem_parent = Node3D.new()
	add_child(_gem_parent)
	_effects = Node3D.new()
	add_child(_effects)
	_player = SurvivorFigures.player()
	add_child(_player)


## Lays the arena for this content, with nothing in it.
func build(content: SurvivorDefinitions) -> void:
	_content = content
	if _ground != null:
		_ground.free()
	_ground = SurvivorFigures.arena(content.arena_radius)
	add_child(_ground)
	move_child(_ground, 0)
	for id in content.weapon_ids:
		var described := content.weapon(id)
		if described["kind"] == &"bolt":
			_bolt_color = described["color"]
		elif described["kind"] == &"blades":
			_blade_color = described["color"]
	for parent: Node3D in [_enemy_parent, _bolt_parent, _blade_parent, _gem_parent]:
		for child in parent.get_children():
			child.free()
	_enemies.clear()
	_targets.clear()
	_player.position = Vector3.ZERO
	_player_target = Vector3.ZERO


## Takes in where the run has everything now. Enemies and the player are
## eased there over the next frames; the rest is put there.
func refresh(run: SurvivorRun) -> void:
	var before := _player_target
	_player_target = spot(run.position)
	var heading := _player_target - before
	if heading.length() > 0.001:
		_player.rotation.y = atan2(-heading.x, -heading.z)
	var seen := {}
	for enemy in run.enemies:
		var id: int = enemy["id"]
		seen[id] = true
		var node: Node3D = _enemies.get(id)
		if node == null:
			var described := _content.enemy(enemy["kind"])
			node = SurvivorFigures.enemy(described["radius"], described["color"])
			node.position = spot(enemy["at"])
			_enemy_parent.add_child(node)
			_enemies[id] = node
		_targets[id] = spot(enemy["at"])
		var facing: Vector3 = _player_target - node.position
		if facing.length() > 0.01:
			node.rotation.y = atan2(-facing.x, -facing.z)
	for id: int in _enemies.keys():
		if not seen.has(id):
			(_enemies[id] as Node3D).queue_free()
			_enemies.erase(id)
			_targets.erase(id)
	_match(_bolt_parent, run.bolts.size(), SurvivorFigures.bolt.bind(_bolt_color))
	for index in run.bolts.size():
		(_bolt_parent.get_child(index) as Node3D).position = spot(run.bolts[index]["at"])
	var blades := run.blade_positions()
	_match(_blade_parent, blades.size(), SurvivorFigures.blade.bind(_blade_color))
	for index in blades.size():
		var blade := _blade_parent.get_child(index) as Node3D
		blade.position = spot(blades[index])
		blade.rotation.y = -(blades[index] - run.position).angle()
	_match(_gem_parent, run.gems.size(), SurvivorFigures.gem)
	for index in run.gems.size():
		(_gem_parent.get_child(index) as Node3D).position = spot(run.gems[index]["at"])
	if still:
		settle()


## Puts everything where it is heading, at once.
func settle() -> void:
	_player.position = _player_target
	for id: int in _enemies:
		(_enemies[id] as Node3D).position = _targets[id]


## A ring spreading from a place, as a [code]pulsed[/code] event says.
func show_pulse(at: Vector2, radius: float) -> void:
	if still or not is_inside_tree():
		return
	var ring := SurvivorFigures.cylinder(_effects, 1.0, 0.04, Color.WHITE, spot(at), 40)
	(ring.mesh as CylinderMesh).material = LookMaterials.translucent(_PULSE)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.position.y = 0.06
	ring.scale = Vector3(0.3, 1.0, 0.3)
	var tween := create_tween()
	tween.tween_property(ring, "scale", Vector3(radius, 1.0, radius), _PULSE_SECONDS)
	tween.tween_callback(ring.queue_free)


## A burst where an enemy was stopped.
func burst(at: Vector2, color: Color) -> void:
	if still or not is_inside_tree():
		return
	var particles := LookEffects.burst(color, 0.3, 2.0)
	particles.position = spot(at) + Vector3(0.0, 0.4, 0.0)
	_effects.add_child(particles)
	particles.emitting = true


## Where a place in the run is in the world.
func spot(at: Vector2) -> Vector3:
	return Vector3(at.x, 0.0, at.y)


## Where the player is drawn now.
func player_position() -> Vector3:
	return _player.position


func enemy_count() -> int:
	return _enemies.size()


func bolt_count() -> int:
	return _bolt_parent.get_child_count()


func blade_count() -> int:
	return _blade_parent.get_child_count()


func gem_count() -> int:
	return _gem_parent.get_child_count()


func _process(delta: float) -> void:
	if still:
		return
	var weight := clampf(delta * _EASE, 0.0, 1.0)
	_player.position = _player.position.lerp(_player_target, weight)
	for id: int in _enemies:
		var node: Node3D = _enemies[id]
		node.position = node.position.lerp(_targets[id], weight)


## Makes a parent hold exactly [param count] children, made by
## [param maker] or freed as needed.
static func _match(parent: Node3D, count: int, maker: Callable) -> void:
	while parent.get_child_count() < count:
		parent.add_child(maker.call())
	while parent.get_child_count() > count:
		parent.get_child(parent.get_child_count() - 1).free()
