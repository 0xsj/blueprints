class_name DefenceView
extends Node3D
## Draws a level: its map, the towers and the enemies on the path, with
## the middle of the map at the origin and each square one unit across.
## It shows what it is given; it decides nothing.

const _SELECT := Color(1.0, 1.0, 1.0, 0.45)
const _REACH := Color(1.0, 1.0, 1.0, 0.16)
const _SHOT_SECONDS := 0.09

## When true nothing is added for show: no bursts.
var still := false

var _level: Dictionary = {}
var _tiles: Node3D
var _tower_parent: Node3D
var _enemy_parent: Node3D
var _effects: Node3D
var _marker: MeshInstance3D
var _reach: MeshInstance3D
## Enemy id to the node drawn for it.
var _enemies: Dictionary = {}
var _tower_count := 0


func _ready() -> void:
	_tiles = Node3D.new()
	add_child(_tiles)
	_tower_parent = Node3D.new()
	add_child(_tower_parent)
	_enemy_parent = Node3D.new()
	add_child(_enemy_parent)
	_effects = Node3D.new()
	add_child(_effects)
	_marker = DefenceFigures.box(self, Vector3(0.96, 0.04, 0.96), Color.WHITE, Vector3.ZERO)
	(_marker.mesh as BoxMesh).material = LookMaterials.translucent(_SELECT)
	_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_marker.visible = false
	_reach = DefenceFigures.cylinder(self, 1.0, 0.02, Color.WHITE, Vector3.ZERO)
	(_reach.mesh as CylinderMesh).material = LookMaterials.translucent(_REACH)
	(_reach.mesh as CylinderMesh).radial_segments = 48
	_reach.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_reach.visible = false


## Lays a level's map, with nothing on it yet.
func build(game: DefenceGame) -> void:
	_level = game.level
	for child in _tiles.get_children():
		child.free()
	for row in int(_level["height"]):
		for column in int(_level["width"]):
			var at := Vector2i(column, row)
			var made := DefenceFigures.tile(
				DefenceDefinitions.tile(_level, at), (row + column) % 2 == 1
			)
			made.position = spot(Vector2(at))
			_tiles.add_child(made)
	var path: Array[Vector2i] = _level["path"]
	var gate := DefenceFigures.gate()
	gate.position = spot(Vector2(path[0]))
	gate.rotation.y = _facing(path[0], path[1])
	_tiles.add_child(gate)
	var keep := DefenceFigures.keep()
	keep.position = spot(Vector2(path[-1]))
	_tiles.add_child(keep)
	clear_selection()
	show_towers(game)
	refresh(game)


## Stands every tower the game has where it is, at the level it has
## reached: after one is built, upgraded or sold.
func show_towers(game: DefenceGame) -> void:
	for child in _tower_parent.get_children():
		child.free()
	_tower_count = 0
	for at in game.tower_squares():
		var held := game.tower_at(at)
		var described := game.content.tower(held["kind"])
		var made := DefenceFigures.tower(held["kind"], described["color"], held["level"])
		made.position = spot(Vector2(at))
		_tower_parent.add_child(made)
		_tower_count += 1


## Puts every enemy where the game has it, with its health showing.
func refresh(game: DefenceGame) -> void:
	var seen := {}
	for enemy in game.enemies:
		var id: int = enemy["id"]
		seen[id] = true
		var node: Node3D = _enemies.get(id)
		if node == null:
			var described := game.content.enemy(enemy["kind"])
			node = DefenceFigures.enemy(described["size"], described["color"])
			_enemy_parent.add_child(node)
			_enemies[id] = node
		node.position = spot(game.place(enemy["distance"]))
		DefenceFigures.show_enemy(node, enemy["health"] / enemy["full"], enemy["slow_ticks"] > 0)
	for id: int in _enemies.keys():
		if not seen.has(id):
			(_enemies[id] as Node3D).queue_free()
			_enemies.erase(id)


## Draws a shot as a [code]shot[/code] event from the game says: a line
## from the tower to where it landed, and a burst if it splashed.
func show_shot(entry: Dictionary, color: Color) -> void:
	if not is_inside_tree():
		return
	var from := spot(Vector2(entry["from"])) + Vector3(0.0, 1.0, 0.0)
	var to := spot(entry["to"]) + Vector3(0.0, 0.3, 0.0)
	var line := DefenceFigures.box(
		_effects, Vector3(0.06, 0.06, from.distance_to(to)), color, Vector3.ZERO
	)
	line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	line.position = (from + to) / 2.0
	if not from.is_equal_approx(to):
		line.look_at_from_position(line.position, to, Vector3.UP)
	get_tree().create_timer(_SHOT_SECONDS, false).timeout.connect(line.queue_free)
	if entry["splash"] > 0.0 and not still:
		burst(entry["to"], color, entry["splash"] * 0.5)


## A burst at a place on the map, for a splash or an enemy stopped.
func burst(at: Vector2, color: Color, reach: float = 0.5) -> void:
	if still or not is_inside_tree():
		return
	var particles := LookEffects.burst(color, reach, 2.0)
	particles.position = spot(at) + Vector3(0.0, 0.3, 0.0)
	_effects.add_child(particles)
	particles.emitting = true


## Marks a square as chosen, with a ring showing how far a tower there
## reaches; no ring for a reach of 0.
func select(at: Vector2i, reach: float) -> void:
	_marker.position = spot(Vector2(at)) + Vector3(0.0, 0.03, 0.0)
	_marker.visible = true
	_reach.position = spot(Vector2(at)) + Vector3(0.0, 0.05, 0.0)
	_reach.scale = Vector3(reach, 1.0, reach)
	_reach.visible = reach > 0.0


func clear_selection() -> void:
	_marker.visible = false
	_reach.visible = false


func selection_shown() -> bool:
	return _marker.visible


## How far the ring round the chosen square reaches, 0 when none shows.
func reach_shown() -> float:
	return _reach.scale.x if _reach.visible else 0.0


## Where a place on the map is in the world; the place is in squares, and
## may be between two.
func spot(at: Vector2) -> Vector3:
	var width: int = _level.get("width", 1)
	var height: int = _level.get("height", 1)
	return Vector3(at.x - (width - 1) / 2.0, 0.0, at.y - (height - 1) / 2.0)


## The square under a point on the screen, as this camera sees it. It may
## be off the map.
func square_at(camera: Camera3D, screen: Vector2) -> Vector2i:
	var from := camera.project_ray_origin(screen)
	var along := camera.project_ray_normal(screen)
	if absf(along.y) < 0.0001:
		return Vector2i(-1, -1)
	var hit := from + along * (-from.y / along.y)
	var width: int = _level.get("width", 1)
	var height: int = _level.get("height", 1)
	return Vector2i(roundi(hit.x + (width - 1) / 2.0), roundi(hit.z + (height - 1) / 2.0))


## How many squares across and down the map drawn is.
func map_size() -> Vector2i:
	return Vector2i(_level.get("width", 0), _level.get("height", 0))


func tower_count() -> int:
	return _tower_count


func enemy_count() -> int:
	return _enemies.size()


static func _facing(from: Vector2i, to: Vector2i) -> float:
	var step := to - from
	return atan2(float(step.x), float(step.y))
