class_name CrawlView
extends Node3D
## Draws a floor: its rooms and passages as slabs over the dark, the hero
## and the enemies as plain figures, a ring on the ground under a blow
## that is coming, shots, what lies about, and the way down once it is
## open. It shows what it is given; it decides nothing.

const HERO := Color("#3a86d9")
const _HERO_TRIM := Color("#f1e4c8")
const _BLADE := Color("#dfe6ee")
const _ROOM := Color("#767d8c")
const _PASSAGE := Color("#636978")
const _RIM := Color("#2a2d36")
const _GOLD := Color("#f2c230")
const _SHOT := Color("#ff7a5c")
const _WARN := Color("#ff4b3a")
const _STAIRS := Color("#7ef0c2")
const _LIFE := Color("#e0503c")
const _SPIN := 2.4
## How long the sweep of a blow stays on the ground, in seconds.
const _SWEEP_SECONDS := 0.14

## When true nothing spins or bursts, for reduced motion.
var still := false

var _ground: Node3D
var _things: Node3D
var _effects: Node3D
var _hero: Node3D
var _sweep: MeshInstance3D
var _sweep_left := 0.0
var _stairs: MeshInstance3D
## Enemy id to {"node", "bar", "ring"}.
var _enemies := {}
var _shots: Array[MeshInstance3D] = []
var _drops: Array[MeshInstance3D] = []
var _shown_shots := 0
var _shown_drops := 0
var _slabs := 0
var _time := 0.0


func _ready() -> void:
	_ground = Node3D.new()
	add_child(_ground)
	_things = Node3D.new()
	add_child(_things)
	_effects = Node3D.new()
	add_child(_effects)
	_hero = figure(HERO, 0.45, true)
	add_child(_hero)
	_sweep = _disc(1.0, Color(1.0, 1.0, 1.0, 0.35))
	_sweep.visible = false
	add_child(_sweep)
	_stairs = _disc(CrawlRun.STAIRS_REACH, Color(_STAIRS, 0.75))
	_stairs.visible = false
	add_child(_stairs)


## Where a place of the rules is in the world.
static func spot(at: Vector2, height: float = 0.0) -> Vector3:
	return Vector3(at.x, height, at.y)


## Lays the slabs of a floor, and clears away the last one's figures.
func build(run: CrawlRun) -> void:
	for child in _ground.get_children():
		child.free()
	for id: int in _enemies:
		(_enemies[id]["node"] as Node3D).free()
	_enemies.clear()
	_slabs = 0
	var rooms := run.layout.rooms.size()
	for index in run.layout.open.size():
		var area := run.layout.open[index]
		var is_room := index < rooms
		_slab(area.grow(0.5), -0.5, 0.6, _RIM)
		_slab(area, -0.12 if is_room else -0.16, 0.3, _ROOM if is_room else _PASSAGE)
		_slabs += 1
	_stairs.visible = false
	_sweep.visible = false
	refresh(run)


## Shows the floor as it is now.
func refresh(run: CrawlRun) -> void:
	_hero.position = spot(run.at)
	_hero.rotation.y = atan2(run.facing.x, run.facing.y)
	_hero.visible = not run.is_dead
	_show_enemies(run)
	_show_pool(_shots, run.shots.size(), CrawlRun.SHOT_RADIUS * 2.0)
	for index in run.shots.size():
		(_shots[index].mesh as BoxMesh).material = LookMaterials.unshaded(_SHOT)
		_shots[index].position = spot(run.shots[index]["at"], 0.9)
	_shown_shots = run.shots.size()
	_show_pool(_drops, run.drops.size(), 0.42)
	for index in run.drops.size():
		var drop := run.drops[index]
		var color := _GOLD
		if not (drop["item"] as Dictionary).is_empty():
			color = run.content.gear.rarity(drop["item"]["rarity"])["color"]
		(_drops[index].mesh as BoxMesh).material = LookMaterials.flat(color)
		_drops[index].position = spot(drop["at"], 0.45)
	_shown_drops = run.drops.size()
	_stairs.visible = run.stairs_open
	_stairs.position = spot(run.stairs, 0.05)


## The sweep of a blow in front of the hero, or all round them.
func sweep(run: CrawlRun, reach: float, all_round: bool) -> void:
	if still:
		return
	_sweep.scale = Vector3(reach, 1.0, reach)
	var ahead := Vector2.ZERO if all_round else run.facing * reach * 0.45
	_sweep.position = spot(run.at + ahead, 0.08)
	_sweep.visible = true
	_sweep_left = _SWEEP_SECONDS


## A burst where something was struck or picked up.
func burst(at: Vector2, color: Color, reach: float = 0.6) -> void:
	if still or not is_inside_tree():
		return
	var particles := LookEffects.burst(color, reach, 2.0)
	particles.position = spot(at, 0.9)
	_effects.add_child(particles)
	particles.emitting = true


func hero_position() -> Vector3:
	return _hero.position


func slab_count() -> int:
	return _slabs


func enemy_count() -> int:
	return _enemies.size()


## How many enemies have a ring on the ground under a blow that is coming.
func warning_count() -> int:
	var count := 0
	for id: int in _enemies:
		count += 1 if (_enemies[id]["ring"] as Node3D).visible else 0
	return count


func shot_count() -> int:
	return _shown_shots


func drop_count() -> int:
	return _shown_drops


func stairs_shown() -> bool:
	return _stairs.visible


func _process(delta: float) -> void:
	_time += delta
	if _sweep_left > 0.0:
		_sweep_left -= delta
		_sweep.visible = _sweep_left > 0.0
	if still:
		return
	for index in _shown_drops:
		_drops[index].rotation.y = _time * _SPIN


func _show_enemies(run: CrawlRun) -> void:
	var seen := {}
	for enemy in run.enemies:
		var id: int = enemy["id"]
		seen[id] = true
		if not _enemies.has(id):
			_enemies[id] = _build_enemy(run.content.enemy(enemy["kind"]), enemy["boss"])
		var held: Dictionary = _enemies[id]
		var node: Node3D = held["node"]
		node.position = spot(enemy["at"])
		var to: Vector2 = run.at - enemy["at"]
		if enemy["state"] != &"asleep" and to != Vector2.ZERO:
			node.rotation.y = atan2(to.x, to.y)
		var bar: MeshInstance3D = held["bar"]
		bar.visible = enemy["life"] < enemy["full"]
		bar.scale.x = clampf(enemy["life"] / enemy["full"], 0.02, 1.0)
		var ring: MeshInstance3D = held["ring"]
		ring.visible = enemy["state"] == &"winding" and not enemy["shoots"]
		if ring.visible:
			var share := 1.0 - float(enemy["ticks"]) / float(enemy["whole"])
			var shown := Color(_WARN, 0.2 + 0.5 * share)
			(ring.mesh as CylinderMesh).material = LookMaterials.translucent(shown)
	for id: int in _enemies.keys():
		if not seen.has(id):
			(_enemies[id]["node"] as Node3D).queue_free()
			_enemies.erase(id)


func _build_enemy(made: Dictionary, is_boss: bool) -> Dictionary:
	var radius: float = made["radius"]
	var node := figure(made["color"], radius, false)
	_things.add_child(node)
	var bar := MeshInstance3D.new()
	var strip := BoxMesh.new()
	strip.size = Vector3(radius * 2.4, 0.12, 0.12)
	strip.material = LookMaterials.unshaded(_LIFE)
	bar.mesh = strip
	bar.position.y = radius * 4.2 + (0.5 if is_boss else 0.3)
	bar.visible = false
	node.add_child(bar)
	var ring := _disc(float(made["reach"]) + 0.5, Color(_WARN, 0.3))
	ring.position.y = 0.06
	ring.visible = false
	node.add_child(ring)
	return {"node": node, "bar": bar, "ring": ring}


func _show_pool(pool: Array[MeshInstance3D], wanted: int, size: float) -> void:
	while pool.size() < wanted:
		var made := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3.ONE * size
		made.mesh = mesh
		made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_things.add_child(made)
		pool.append(made)
	for index in pool.size():
		pool[index].visible = index < wanted


func _slab(area: Rect2, top: float, thick: float, color: Color) -> void:
	var instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(area.size.x, thick, area.size.y)
	mesh.material = LookMaterials.flat(color)
	instance.mesh = mesh
	var middle := area.get_center()
	instance.position = Vector3(middle.x, top - thick / 2.0, middle.y)
	_ground.add_child(instance)


## A figure made of plain shapes: a body, a head and, for the hero, a
## blade held out in front. It faces along +z until it is turned.
static func figure(color: Color, radius: float, armed: bool) -> Node3D:
	var node := Node3D.new()
	var body := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = radius
	capsule.height = radius * 3.2
	capsule.material = LookMaterials.flat(color)
	body.mesh = capsule
	body.position.y = radius * 1.6
	node.add_child(body)
	var head := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = radius * 0.62
	ball.height = radius * 1.24
	ball.material = LookMaterials.flat(_HERO_TRIM if armed else color.lightened(0.25))
	head.mesh = ball
	head.position.y = radius * 3.5
	node.add_child(head)
	if armed:
		var blade := MeshInstance3D.new()
		var bar := BoxMesh.new()
		bar.size = Vector3(0.12, 0.12, 1.3)
		bar.material = LookMaterials.flat(_BLADE)
		blade.mesh = bar
		blade.position = Vector3(radius * 0.9, radius * 2.0, 0.75)
		node.add_child(blade)
	return node


static func _disc(radius: float, color: Color) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = 0.03
	mesh.radial_segments = 28
	mesh.rings = 1
	mesh.material = LookMaterials.translucent(color)
	instance.mesh = mesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return instance
