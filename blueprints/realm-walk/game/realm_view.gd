class_name RealmView
extends Node3D
## Draws the island around the hero: the ground in squares that are made
## as the hero nears and let go behind them, the sea, trees, the places
## and their people, the things to gather, enemies with a ring under a
## blow that is coming, shots, what lies about, and a beam of light where
## the quest in hand leads. It shows what it is given; it decides nothing.

const HERO := Color("#3a86d9")
## How far across a square of ground is, how many strips it is cut into,
## and how many squares out from the hero's own are kept.
const CHUNK := 32.0
const _CELLS := 12
const KEEP := 2
const _TRIM := Color("#f1e4c8")
const _BLADE := Color("#dfe6ee")
const _SAND := Color("#d9c79a")
const _GRASS := Color("#6fae5c")
const _DEEP_GRASS := Color("#4f8f4a")
const _ROCK := Color("#8b8f96")
const _SEA := Color(0.2, 0.5, 0.75, 0.8)
const _LEAF := Color("#3f7f45")
const _TRUNK := Color("#6b4a34")
const _STONE := Color("#a3a7ae")
const _WOOD := Color("#9a7450")
const _ROOF := Color("#b0563c")
const _GOLD := Color("#f2c230")
const _SHOT := Color("#ff7a5c")
const _WARN := Color("#ff4b3a")
const _BEAM := Color(1.0, 0.92, 0.5, 0.35)
const _LIFE := Color("#e0503c")
const _SWEEP_SECONDS := 0.14
const _TREES_A_CHUNK := 5

## When true nothing spins or bursts, for reduced motion.
var still := false

var _content: RealmDefinitions
var _world: RealmWorld
var _ground: Node3D
var _fixed: Node3D
var _things: Node3D
var _effects: Node3D
var _sea: MeshInstance3D
var _hero: Node3D
var _sweep: MeshInstance3D
var _sweep_left := 0.0
var _beam: MeshInstance3D
## Chunk (Vector2i) to its node; person id to their mark; node number to
## its mesh; enemy id to {"node", "bar", "ring"}.
var _chunks := {}
var _marks := {}
var _nodes := {}
var _enemies := {}
var _shots: Array[MeshInstance3D] = []
var _drops: Array[MeshInstance3D] = []
var _shown_shots := 0
var _shown_drops := 0
var _time := 0.0


func _ready() -> void:
	_ground = Node3D.new()
	add_child(_ground)
	_fixed = Node3D.new()
	add_child(_fixed)
	_things = Node3D.new()
	add_child(_things)
	_effects = Node3D.new()
	add_child(_effects)
	_hero = figure(HERO, 0.45, true)
	add_child(_hero)
	_sweep = _disc(1.0, 0.03, Color(1.0, 1.0, 1.0, 0.35))
	_sweep.visible = false
	add_child(_sweep)
	_beam = _disc(0.7, 60.0, _BEAM)
	_beam.visible = false
	add_child(_beam)
	_sea = MeshInstance3D.new()
	var water := PlaneMesh.new()
	water.size = Vector2.ONE * CHUNK * (KEEP * 2 + 4)
	water.material = LookMaterials.translucent(_SEA)
	_sea.mesh = water
	_sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_sea)


## Where a place of the rules is in the world: on the ground there.
func spot(at: Vector2, above: float = 0.0) -> Vector3:
	var high := _world.height(at) if _world != null else 0.0
	return Vector3(at.x, maxf(high, _world.sea if _world != null else 0.0) + above, at.y)


## Puts up what never moves: the places, the people and what can be
## gathered. The ground itself is laid as it is come to.
func build(content: RealmDefinitions) -> void:
	_content = content
	_world = content.world
	for parent: Node3D in [_ground, _fixed, _things]:
		for child in parent.get_children():
			child.free()
	_chunks.clear()
	_marks.clear()
	_nodes.clear()
	_enemies.clear()
	_shots.clear()
	_drops.clear()
	for id in content.place_ids:
		_build_place(content.place(id))
	for id in content.npc_ids:
		var person := content.npc(id)
		var body := figure(person["color"], 0.45, false)
		body.position = spot(person["at"])
		_fixed.add_child(body)
		var mark := Label3D.new()
		mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		mark.font_size = 160
		mark.outline_size = 24
		mark.modulate = _GOLD
		mark.position.y = 2.6
		mark.no_depth_test = true
		body.add_child(mark)
		_marks[id] = mark
	for node in content.nodes:
		var shown := _build_node(content.materials[node["what"]]["color"], node["what"] == &"ore")
		shown.position = spot(node["at"])
		_fixed.add_child(shown)
		_nodes[node["id"]] = shown
	_sea.position.y = _world.sea


## Shows the island as it is now.
func refresh(run: RealmRun) -> void:
	_lay_ground(run.at)
	_hero.position = spot(run.at)
	_hero.rotation.y = atan2(run.facing.x, run.facing.y)
	_hero.visible = not run.is_dead
	_sea.position = Vector3(run.at.x, _world.sea, run.at.y)
	_show_enemies(run)
	_show_pool(_shots, run.shots.size(), RealmRun.SHOT_RADIUS * 2.0)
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
	for number: int in _nodes:
		(_nodes[number] as Node3D).visible = run.is_grown(number)
	var journal := run.hero.journal
	for id: StringName in _marks:
		var mark: Label3D = _marks[id]
		mark.text = (
			"?" if journal.ready_for(id) != &"" else ("!" if journal.offered_by(id) != &"" else "")
		)
	var goal := run.objective()
	_beam.visible = not goal.is_empty() and (goal["at"] as Vector2).distance_to(run.at) > 6.0
	if _beam.visible:
		_beam.position = spot(goal["at"], 30.0)


## The sweep of a blow in front of the hero, or all round them.
func sweep(run: RealmRun, reach: float, all_round: bool) -> void:
	if still:
		return
	_sweep.scale = Vector3(reach, 1.0, reach)
	var ahead := Vector2.ZERO if all_round else run.facing * reach * 0.45
	_sweep.position = spot(run.at + ahead, 0.25)
	_sweep.visible = true
	_sweep_left = _SWEEP_SECONDS


func burst(at: Vector2, color: Color, reach: float = 0.6) -> void:
	if still or not is_inside_tree():
		return
	var particles := LookEffects.burst(color, reach, 2.0)
	particles.position = spot(at, 0.9)
	_effects.add_child(particles)
	particles.emitting = true


func hero_position() -> Vector3:
	return _hero.position


func chunk_count() -> int:
	return _chunks.size()


## Whether the square of ground a place is in is laid.
func has_ground(at: Vector2) -> bool:
	return _chunks.has(_chunk_of(at))


func enemy_count() -> int:
	return _enemies.size()


func warning_count() -> int:
	var count := 0
	for id: int in _enemies:
		count += 1 if (_enemies[id]["ring"] as Node3D).visible else 0
	return count


func drop_count() -> int:
	return _shown_drops


## The mark over a person: "!" with something to give, "?" with something
## to take, or nothing.
func mark_of(npc: StringName) -> String:
	return (_marks[npc] as Label3D).text if _marks.has(npc) else ""


func node_shown(number: int) -> bool:
	return _nodes.has(number) and (_nodes[number] as Node3D).visible


func beam_shown() -> bool:
	return _beam.visible


func _process(delta: float) -> void:
	_time += delta
	if _sweep_left > 0.0:
		_sweep_left -= delta
		_sweep.visible = _sweep_left > 0.0
	if still:
		return
	for index in _shown_drops:
		_drops[index].rotation.y = _time * 2.4


static func _chunk_of(at: Vector2) -> Vector2i:
	return Vector2i(floori(at.x / CHUNK), floori(at.y / CHUNK))


## Lays the squares of ground round the hero that are not laid, and lets
## go of those left behind.
func _lay_ground(at: Vector2) -> void:
	var here := _chunk_of(at)
	var wanted := {}
	for x in range(here.x - KEEP, here.x + KEEP + 1):
		for y in range(here.y - KEEP, here.y + KEEP + 1):
			wanted[Vector2i(x, y)] = true
	for cell: Vector2i in wanted:
		if not _chunks.has(cell):
			_chunks[cell] = _build_chunk(cell)
	for cell: Vector2i in _chunks.keys():
		if not wanted.has(cell):
			(_chunks[cell] as Node3D).queue_free()
			_chunks.erase(cell)


func _build_chunk(cell: Vector2i) -> Node3D:
	var node := Node3D.new()
	_ground.add_child(node)
	var corner := Vector2(cell) * CHUNK
	var size := CHUNK / _CELLS
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for x in _CELLS:
		for y in _CELLS:
			var a := corner + Vector2(x, y) * size
			var b := a + Vector2(size, 0)
			var c := a + Vector2(size, size)
			var d := a + Vector2(0, size)
			for point: Vector2 in [a, b, c, a, c, d]:
				var high := _world.height(point)
				tool.set_color(_tint(point, high))
				tool.add_vertex(Vector3(point.x, high, point.y))
	tool.generate_normals()
	var ground := MeshInstance3D.new()
	ground.mesh = tool.commit()
	ground.material_override = LookMaterials.vertex_colored()
	node.add_child(ground)
	var rng := SeededRng.new(cell.x * 7919 + cell.y * 104729 + _world.world_seed)
	for count in _TREES_A_CHUNK:
		var at := corner + Vector2(rng.next_float(), rng.next_float()) * CHUNK
		var tall := 2.6 + rng.next_float() * 2.4
		if _world.height(at) > _world.sea + 1.6 and _is_clear_of_things(at):
			_add_tree(node, at, tall)
	return node


func _tint(point: Vector2, high: float) -> Color:
	var above := high - _world.sea
	if above < 1.3:
		return _SAND
	if above > 13.5:
		return _ROCK
	var patch := sin(point.x * 0.21) * cos(point.y * 0.17)
	return _GRASS.lerp(_DEEP_GRASS, clampf(patch * 0.5 + 0.5, 0.0, 1.0))


## Whether a tree here would stand in nobody's way: not in a place, a
## camp, or on something to gather.
func _is_clear_of_things(at: Vector2) -> bool:
	for id in _content.place_ids:
		var place := _content.place(id)
		if place["at"].distance_to(at) < float(place["radius"]) + 2.0:
			return false
	for camp in _content.camps:
		if camp["at"].distance_to(at) < float(camp["radius"]) + 3.0:
			return false
	for node in _content.nodes:
		if node["at"].distance_to(at) < 3.0:
			return false
	return true


func _add_tree(parent: Node3D, at: Vector2, tall: float) -> void:
	var foot := spot(at)
	_box(parent, Vector3(0.35, tall * 0.4, 0.35), _TRUNK, foot + Vector3(0, tall * 0.2, 0))
	var leaves := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = tall * 0.36
	cone.height = tall * 0.8
	cone.radial_segments = 7
	cone.rings = 1
	cone.material = LookMaterials.flat(_LEAF)
	leaves.mesh = cone
	leaves.position = foot + Vector3(0.0, tall * 0.7, 0.0)
	parent.add_child(leaves)


## A few plain shapes that say what kind of place this is.
func _build_place(place: Dictionary) -> void:
	var at: Vector2 = place["at"]
	var radius: float = place["radius"]
	var count := 5 if place["kind"] == &"village" else 4
	for index in count:
		var around := at + Vector2.from_angle(index * TAU / count + 0.4) * radius * 0.55
		var foot := spot(around)
		match place["kind"]:
			&"village":
				_box(_fixed, Vector3(4.0, 2.6, 3.4), _WOOD, foot + Vector3(0, 1.3, 0))
				_box(_fixed, Vector3(4.6, 0.7, 4.0), _ROOF, foot + Vector3(0, 2.95, 0))
			&"ruin":
				_box(
					_fixed,
					Vector3(1.1, 2.0 + index, 1.1),
					_STONE,
					foot + Vector3(0, 1.0 + index * 0.5, 0)
				)
			&"peak":
				_box(_fixed, Vector3(1.6, 4.5, 1.6), _ROCK, foot + Vector3(0, 2.25, 0))
			&"shore":
				_box(_fixed, Vector3(3.2, 0.5, 1.2), _WOOD, foot + Vector3(0, 0.4, 0))
			_:
				_add_tree(_fixed, around, 6.5)


func _build_node(color: Color, is_rock: bool) -> Node3D:
	var node := Node3D.new()
	if is_rock:
		_box(node, Vector3(1.2, 0.9, 1.0), _ROCK, Vector3(0, 0.45, 0))
		_box(node, Vector3(0.4, 0.4, 0.4), color, Vector3(0.3, 0.9, 0.1))
		_box(node, Vector3(0.3, 0.3, 0.3), color, Vector3(-0.3, 0.75, -0.2))
		return node
	for index in 4:
		var leaf := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = 0.22
		cone.height = 0.7
		cone.radial_segments = 5
		cone.rings = 1
		cone.material = LookMaterials.flat(color)
		leaf.mesh = cone
		leaf.position = Vector3(cos(index * 1.6) * 0.35, 0.35, sin(index * 1.6) * 0.35)
		node.add_child(leaf)
	return node


func _show_enemies(run: RealmRun) -> void:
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
			var shown := Color(_WARN, 0.25 + 0.5 * share)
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
	strip.size = Vector3(radius * 2.4, 0.14, 0.14)
	strip.material = LookMaterials.unshaded(_LIFE)
	bar.mesh = strip
	bar.position.y = radius * 4.2 + (0.5 if is_boss else 0.3)
	bar.visible = false
	node.add_child(bar)
	var ring := _disc(float(made["reach"]) + 0.5, 0.5, Color(_WARN, 0.3))
	ring.position.y = 0.2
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
	ball.material = LookMaterials.flat(_TRIM if armed else color.lightened(0.25))
	head.mesh = ball
	head.position.y = radius * 3.5
	node.add_child(head)
	if armed:
		_box(node, Vector3(0.12, 0.12, 1.3), _BLADE, Vector3(radius * 0.9, radius * 2.0, 0.75))
	return node


static func _box(parent: Node3D, size: Vector3, color: Color, at: Vector3) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = LookMaterials.flat(color)
	instance.mesh = mesh
	instance.position = at
	parent.add_child(instance)
	return instance


static func _disc(radius: float, tall: float, color: Color) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = tall
	mesh.radial_segments = 24
	mesh.rings = 1
	mesh.material = LookMaterials.translucent(color)
	instance.mesh = mesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return instance
