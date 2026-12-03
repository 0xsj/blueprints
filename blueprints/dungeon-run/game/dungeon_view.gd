class_name DungeonView
extends Node3D
## Draws the part of the dungeon a DungeonRun's party is in: a room seen
## from above its long side, the party on the left, the packs waiting along
## it, and the fight in between. It is told what to show and holds no rules;
## where things stand is for show only and is never saved.

## A figure's health changed by an amount worth showing: the target's as it
## is hit, a hero's when a blow or a heal is a large one. [param at] is the
## point above its head.
signal struck(at: Vector3, change: int, hero: bool)
## An enemy died at this place.
signal fell(at: Vector3, boss: bool)

const NONE := -1
const MODEL_PATH := "res://art/models/%s.glb"

## How each dungeon's rooms are coloured. A dungeon that is not listed is
## drawn as DEFAULT_LOOK.
const DEFAULT_LOOK := {
	"floor": Color("#7d8794"), "wall": Color("#525c6a"), "trim": Color("#616b78")
}
const LOOKS := {
	&"crypt": {"floor": Color("#7d8794"), "wall": Color("#525c6a"), "trim": Color("#616b78")},
	&"foundry": {"floor": Color("#96776a"), "wall": Color("#6a5046"), "trim": Color("#7a5f54")},
}

## Figures are drawn larger than life, so they read on a phone.
const _UNIT_SCALE := 2.4
const _CHAMPION_SIZE := 1.3
const _HALF_DEPTH := 4.0
const _BACK := -4.2
const _NEAR_LENGTH := 15.0
const _FIRST_PACK := 5.0
const _PACK_SPACING := 3.0
const _WALK_SPEED := 14.0
## How far from a figure, in viewport units, a tap still counts as on it.
const _TAP_REACH := 90.0
## How long a strike takes, and how far a figure leans into it.
const _STRIKE_SECONDS := 0.22
const _STRIKE_REACH := 0.4
const _FLASH_SECONDS := 0.09
## A hero's health must change by this share of the whole to be worth a
## number over its head.
const _WORTH_A_NUMBER := 0.06
const _FLASH := Color(1.0, 1.0, 1.0)
const _HEAL := Color(0.45, 0.95, 0.6)
const _FOCUS := Color("#ffe08a")
const _WARNING := Color(1.0, 0.35, 0.2, 0.55)
const _SHIELD := Color(0.55, 0.8, 1.0, 0.35)
const _BURST := Color(1.0, 0.6, 0.15, 0.7)
## Where the party stands: the hero in front first, then the rest behind.
const _FORMATION: Array[Vector2] = [
	Vector2(0.0, 0.0),
	Vector2(-1.5, -1.5),
	Vector2(-1.5, 1.5),
	Vector2(-2.9, 0.0),
	Vector2(-2.9, -2.6),
]


## One figure and where it is going.
class Unit:
	extends RefCounted
	var pivot: Node3D
	var model: Node3D
	var goal := Vector3.ZERO
	var home := Vector3.ZERO
	var facing := 0.0
	var height := 1.3
	var phase := 0.0
	var boss := false
	var champion := false
	var hero := false
	var shown := true
	var fighting := false
	var fallen := false
	var health := 1.0
	var cast := -1.0
	var cast_name := ""
	var stoppable := false
	var focus := false
	var ring: MeshInstance3D
	var aura: MeshInstance3D
	var dome: MeshInstance3D
	## Health in points when last looked at, or below zero before that.
	var points := -1
	var strike_at := -10.0
	var flash_until := -10.0
	var lit := false


var _dungeon := &""
var _section := NONE
var _heroes: Array[Unit] = []
var _enemies: Dictionary = {}
var _room: Node3D
var _focus_ring: MeshInstance3D
var _length := 12.0
var _time := 0.0
var _still := false
## The tick the run was at when last looked at, to know when one has passed.
var _seen_tick := -1


## How a dungeon's rooms are coloured.
static func look(dungeon: StringName) -> Dictionary:
	return LOOKS.get(dungeon, DEFAULT_LOOK)


## A hero's or an enemy's model in its colour: its own, or the plain figure
## of its kind when it has none.
static func figure(id: StringName, color: Color, hero: bool) -> Node3D:
	var plain := "hero" if hero else "enemy"
	var model := LookModels.instantiate_first([MODEL_PATH % id, MODEL_PATH % plain])
	if model == null:
		model = Node3D.new()
	LookModels.repaint(model, color)
	return model


## Where the packs of a section wait, in order: along the room, alternately
## near and far, with a boss in the middle of the far end.
static func pack_spots(bosses: Array[bool]) -> Array[Vector3]:
	var spots: Array[Vector3] = []
	var along := _FIRST_PACK
	for index in bosses.size():
		if bosses[index]:
			spots.append(Vector3(along + 0.8, 0.0, 0.0))
			along += _PACK_SPACING + 0.8
		else:
			spots.append(Vector3(along, 0.0, -1.8 if index % 2 == 0 else 1.8))
			along += _PACK_SPACING
	return spots


## Where the k-th of n enemies in the fight stands: fanned out in front of
## the party, in rows of five.
static func fight_spot(order: int, total: int) -> Vector3:
	var row := order / 5
	var in_row := mini(total - row * 5, 5)
	var across := (order % 5) - (in_row - 1) * 0.5
	return Vector3(2.2 + row * 1.8 + absf(across) * 0.25, 0.0, across * 1.5)


## Builds the party and the room it is in, as the run stands.
func show_run(run: DungeonRun) -> void:
	for child in get_children():
		child.queue_free()
	_heroes.clear()
	_enemies.clear()
	_room = null
	_section = NONE
	_dungeon = run.dungeon_id

	for index in run.hero_count():
		var hero := run.hero(index)
		var unit := _add_unit(figure(hero["id"], hero["color"], true), false)
		unit.hero = true
		unit.facing = -PI * 0.5
		unit.aura = _disc(0.42, _SHIELD)
		unit.aura.visible = false
		unit.pivot.add_child(unit.aura)
		unit.dome = _dome()
		unit.pivot.add_child(unit.dome)
		_heroes.append(unit)

	_focus_ring = _disc(0.5, _FOCUS)
	_focus_ring.visible = false
	add_child(_focus_ring)
	_seen_tick = run.tick
	refresh(run)
	settle()


## Brings everything up to date with the run. A new section is built when
## the party has walked on.
func refresh(run: DungeonRun) -> void:
	if _heroes.is_empty():
		return
	if run.section != _section:
		_build_room(run)

	# A tick of fighting is a blow from everyone in the fight.
	var ticked := run.tick != _seen_tick and run.in_combat()
	_seen_tick = run.tick
	var front := _front(run)
	var behind := 1
	for index in _heroes.size():
		var hero := run.hero(index)
		var unit := _heroes[index]
		var slot := 0 if index == front else behind
		if index != front:
			behind += 1
		var place := _FORMATION[mini(slot, _FORMATION.size() - 1)]
		unit.goal = Vector3(place.x, 0.0, place.y)
		unit.fallen = hero["dead"]
		unit.health = float(hero["health"]) / hero["max_health"]
		unit.fighting = run.in_combat() and not unit.fallen
		_note_health(unit, hero["health"], hero["max_health"], run.in_combat())
		if ticked and unit.fighting and hero["ability"]["kind"] != "heal":
			_strike(unit)
		unit.dome.visible = hero["shield"] > 0
		# The dome says shield; the glow on the ground is left for a burst.
		unit.aura.visible = hero["burst"] > 0
		if unit.aura.visible:
			var glow := _BURST if hero["burst"] > 0 else _SHIELD
			unit.aura.material_override = LookMaterials.translucent(glow)

	var fighting := run.engaged()
	var focus := run.focus()
	_focus_ring.visible = false
	for id: int in _enemies:
		var enemy := run.enemy(id)
		var unit: Unit = _enemies[id]
		if unit.shown and not enemy["alive"]:
			_fall(unit)
		unit.shown = enemy["alive"]
		unit.fighting = enemy["engaged"]
		unit.health = float(enemy["health"]) / enemy["max_health"]
		unit.focus = id == focus
		_note_health(unit, enemy["health"], enemy["max_health"], true)
		if ticked and unit.fighting and unit.shown:
			_strike(unit)
		unit.goal = unit.home
		var order := fighting.find(id)
		if order != NONE:
			unit.goal = fight_spot(order, fighting.size())
		unit.cast = -1.0
		unit.cast_name = enemy["cast_name"]
		unit.stoppable = enemy["interruptible"]
		if enemy["casting"] > 0 and enemy["cast_ticks"] > 0:
			unit.cast = 1.0 - float(enemy["casting"]) / (enemy["cast_ticks"] + 1)
		unit.ring.visible = unit.cast >= 0.0
		if unit.focus and unit.shown:
			_focus_ring.visible = true
			_focus_ring.scale = Vector3.ONE * (2.2 if unit.boss else 1.3)


## A ring of light spreading from under every hero still standing, for a
## heal.
func show_heal() -> void:
	if _still or not is_inside_tree():
		return
	for unit in _heroes:
		if unit.fallen:
			continue
		var glow := StandardMaterial3D.new()
		glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		glow.albedo_color = Color(_HEAL, 0.75)
		var ring := _disc(0.5, _HEAL)
		ring.material_override = glow
		ring.position = unit.pivot.position + Vector3(0.0, 0.05, 0.0)
		add_child(ring)
		var tween := ring.create_tween()
		tween.set_parallel(true)
		tween.tween_property(ring, "scale", Vector3(3.2, 1.0, 3.2), 0.5)
		tween.tween_property(glow, "albedo_color:a", 0.0, 0.5)
		tween.chain().tween_callback(ring.queue_free)


## How many figures are leaning into a blow at this moment.
func striking() -> int:
	var count := 0
	var units: Array = _heroes.duplicate()
	units.append_array(_enemies.values())
	for unit: Unit in units:
		if _lean(unit) > 0.0:
			count += 1
	return count


## The enemy drawn nearest a point on the screen, or NONE when none is
## within a finger's width.
func enemy_at(camera: Camera3D, screen_position: Vector2) -> int:
	if camera == null:
		return NONE
	var best := NONE
	var closest := 1.0
	for id: int in _enemies:
		var unit: Unit = _enemies[id]
		if not unit.shown:
			continue
		var middle := unit.pivot.global_position + Vector3(0.0, unit.height * 0.5, 0.0)
		if camera.is_position_behind(middle):
			continue
		# A boss is a bigger thing to hit.
		var reach := _TAP_REACH * (1.6 if unit.boss else 1.0)
		var share := camera.unproject_position(middle).distance_to(screen_position) / reach
		if share < closest:
			closest = share
			best = id
	return best


## What to draw over each figure: where its head is on the screen, how much
## health it has, and its cast. Each has screen, hero, boss, champion, focus,
## health (0 to 1), cast (0 to 1, or below 0 for none), cast_name and stoppable.
func marks(camera: Camera3D) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	if camera == null:
		return found
	var units: Array = _heroes.duplicate()
	units.append_array(_enemies.values())
	for unit: Unit in units:
		# A pack that is only waiting, unhurt, is left unmarked, but for its
		# champion: the player should see one before choosing what to pull.
		if not unit.shown or (unit.hero and unit.fallen):
			continue
		if not unit.hero and not unit.fighting and unit.health >= 1.0 and not unit.champion:
			continue
		var head := unit.pivot.global_position + Vector3(0.0, unit.height + 0.25, 0.0)
		if camera.is_position_behind(head):
			continue
		(
			found
			. append(
				{
					"screen": camera.unproject_position(head),
					"hero": unit.hero,
					"boss": unit.boss,
					"champion": unit.champion,
					"focus": unit.focus,
					"health": unit.health,
					"cast": unit.cast,
					"cast_name": unit.cast_name,
					"stoppable": unit.stoppable,
				}
			)
		)
	return found


## The point above a hero or an enemy, for floating text.
func hero_top(index: int) -> Vector3:
	if index < 0 or index >= _heroes.size():
		return Vector3.ZERO
	return _heroes[index].pivot.global_position + Vector3(0.0, _heroes[index].height + 0.6, 0.0)


func enemy_top(id: int) -> Vector3:
	var unit: Unit = _enemies.get(id)
	if unit == null:
		return Vector3.ZERO
	return unit.pivot.global_position + Vector3(0.0, unit.height + 0.6, 0.0)


## How many enemies of the party's section are drawn.
func enemies_shown() -> int:
	var count := 0
	for unit: Unit in _enemies.values():
		if unit.shown:
			count += 1
	return count


## The part of the room nearest the party, where fights happen: what the
## camera shows to begin with. The rest is reached by dragging.
func near_end() -> Rect2:
	var room := bounds()
	return Rect2(room.position, Vector2(minf(room.size.x, _NEAR_LENGTH), room.size.y))


## The rectangle on the ground that the room covers.
func bounds() -> Rect2:
	return Rect2(_BACK, -_HALF_DEPTH, _length - _BACK, _HALF_DEPTH * 2.0)


## Holds every figure still, for reduced motion: they are put where they
## belong at once and do not sway.
func set_still(still: bool) -> void:
	_still = still


func _process(delta: float) -> void:
	_time += delta
	var units: Array = _heroes.duplicate()
	units.append_array(_enemies.values())
	for unit: Unit in units:
		_move(unit, delta)
	for unit: Unit in _enemies.values():
		if unit.focus and unit.shown:
			_focus_ring.position = unit.pivot.position + Vector3(0.0, 0.03, 0.0)


func _move(unit: Unit, delta: float) -> void:
	var pivot := unit.pivot
	var shrink := 1.0 if unit.shown else 0.0
	var size := pivot.scale.x / _UNIT_SCALE
	size = shrink if _still else move_toward(size, shrink, delta * 4.0)
	pivot.visible = size > 0.02
	pivot.scale = Vector3.ONE * maxf(size, 0.02) * _UNIT_SCALE

	var away := unit.goal - pivot.position
	if _still or away.length() < 0.02:
		pivot.position = unit.goal
	else:
		pivot.position += away.limit_length(_WALK_SPEED * delta)
	pivot.rotation.y = lerp_angle(pivot.rotation.y, unit.facing, 1.0 - exp(-10.0 * delta))

	var lying := -PI * 0.5 if unit.fallen else 0.0
	unit.model.rotation.x = lying if _still else lerp_angle(unit.model.rotation.x, lying, 0.2)
	unit.model.position = Vector3(0.0, 0.0, -_lean(unit))
	var lit := _time < unit.flash_until and not _still
	if lit != unit.lit:
		unit.lit = lit
		LookModels.override_materials(unit.model, LookMaterials.unshaded(_FLASH) if lit else null)
	if unit.ring != null and unit.ring.visible:
		unit.ring.scale = Vector3.ONE * lerpf(0.4, 1.6, clampf(unit.cast, 0.0, 1.0))


## How far a figure is leaning forward into its blow.
func _lean(unit: Unit) -> float:
	var through := (_time - unit.strike_at) / _STRIKE_SECONDS
	if _still or unit.fallen or through <= 0.0 or through >= 1.0:
		return 0.0
	return sin(through * PI) * _STRIKE_REACH


## Starts a figure's blow a moment from now. The moment differs from figure
## to figure, so a party does not strike as one.
func _strike(unit: Unit) -> void:
	unit.strike_at = _time + fposmod(unit.phase, 1.0) * 0.2


## Flashes a figure that has just lost health and says so when the change
## is worth a number.
func _note_health(unit: Unit, points: int, full: int, in_fight: bool) -> void:
	var before := unit.points
	unit.points = points
	if before < 0 or points == before:
		return
	var change := points - before
	if change < 0:
		unit.flash_until = _time + _FLASH_SECONDS
	var telling := unit.focus or unit.boss
	if unit.hero:
		telling = in_fight and absi(change) >= full * _WORTH_A_NUMBER
	if telling:
		struck.emit(unit.pivot.position + Vector3(0.0, unit.height + 0.5, 0.0), change, unit.hero)


## An enemy has died: dust where it stood.
func _fall(unit: Unit) -> void:
	fell.emit(unit.pivot.position, unit.boss)
	if _still or not is_inside_tree():
		return
	var dust := LookEffects.puff()
	dust.position = unit.pivot.position + Vector3(0.0, 0.2, 0.0)
	dust.scale = Vector3.ONE * (3.0 if unit.boss else 1.6)
	add_child(dust)
	dust.emitting = true


## Puts every figure where it is going at once.
func settle() -> void:
	for unit: Unit in _heroes:
		unit.pivot.position = unit.goal
		unit.pivot.rotation.y = unit.facing
	for unit: Unit in _enemies.values():
		unit.pivot.position = unit.goal
		unit.pivot.rotation.y = unit.facing


## The hero the enemies attack, as the rules choose: the first tank
## standing, or failing that the first hero standing.
func _front(run: DungeonRun) -> int:
	var fallback := NONE
	for index in run.hero_count():
		var hero := run.hero(index)
		if hero["dead"]:
			continue
		if hero["role"] == "tank":
			return index
		if fallback == NONE:
			fallback = index
	return maxi(fallback, 0)


## Draws the section the party is in: its floor and walls, its packs where
## they wait, and the way on.
func _build_room(run: DungeonRun) -> void:
	if _room != null:
		_room.queue_free()
	for unit: Unit in _enemies.values():
		unit.pivot.queue_free()
	_enemies.clear()
	_section = run.section
	_room = Node3D.new()
	add_child(_room)

	var packs: Array[Dictionary] = []
	var bosses: Array[bool] = []
	for index in run.pack_count():
		var pack := run.pack(index)
		if pack["section"] == _section:
			packs.append(pack)
			bosses.append(pack["boss"])
	var spots := pack_spots(bosses)
	_length = (spots[-1].x if not spots.is_empty() else _FIRST_PACK) + 2.6

	var colors := look(_dungeon)
	var middle := (_length + _BACK) * 0.5
	var width := _length - _BACK
	_add_box(Vector3(width, 0.4, _HALF_DEPTH * 2.0), Vector3(middle, -0.2, 0.0), colors["floor"])
	_add_box(Vector3(width, 3.2, 0.5), Vector3(middle, 1.6, -_HALF_DEPTH - 0.25), colors["wall"])
	_add_box(Vector3(0.5, 3.2, _HALF_DEPTH * 2.0), Vector3(_BACK - 0.25, 1.6, 0.0), colors["wall"])
	_add_box(
		Vector3(0.5, 3.2, _HALF_DEPTH * 2.0), Vector3(_length + 0.25, 1.6, 0.0), colors["wall"]
	)
	_add_box(Vector3(width, 0.06, 1.2), Vector3(middle, 0.03, 0.0), colors["trim"])
	var posts := maxi(roundi(width / 4.5), 2)
	for index in posts:
		var along := lerpf(_BACK + 1.0, _length - 1.2, float(index) / (posts - 1))
		_add_scenery("pillar", Vector3(along, 0.0, -_HALF_DEPTH + 0.5), 0.0, 1.5)
		if index % 2 == 0:
			_add_scenery("torch", Vector3(along + 1.6, 0.0, -_HALF_DEPTH + 0.6), 0.0, 1.5)
	_add_scenery("rubble", Vector3(_BACK + 1.0, 0.0, 3.0), 0.7, 1.6)
	_add_scenery("rubble", Vector3(_length - 1.8, 0.0, -2.9), 2.1, 1.4)
	if _section < run.section_count() - 1:
		_add_scenery("gate", Vector3(_length - 0.1, 0.0, 0.0), -PI * 0.5, 1.5)

	for index in packs.size():
		var members: Array = packs[index]["enemies"]
		for place in members.size():
			var enemy := run.enemy(members[place])
			var unit := _add_unit(figure(enemy["kind"], enemy["color"], false), enemy["boss"])
			if enemy["champion"]:
				# A champion stands taller than the rest of its pack.
				unit.champion = true
				unit.model.scale *= _CHAMPION_SIZE
				unit.height *= _CHAMPION_SIZE
			var turn := TAU * place / maxi(members.size(), 1) + index
			var spread := 0.0 if members.size() == 1 else 0.95
			unit.home = spots[index] + Vector3(cos(turn), 0.0, sin(turn)) * spread
			unit.goal = unit.home
			unit.facing = PI * 0.5
			unit.pivot.position = unit.home
			unit.pivot.rotation.y = unit.facing
			unit.ring = _disc(0.6, _WARNING)
			unit.ring.visible = false
			unit.pivot.add_child(unit.ring)
			_enemies[enemy["id"]] = unit

	# The party walks in from the door behind it.
	for unit in _heroes:
		unit.pivot.position = Vector3(_BACK + 0.6, 0.0, 0.0)


func _add_unit(model: Node3D, boss: bool) -> Unit:
	var unit := Unit.new()
	unit.model = model
	unit.boss = boss
	unit.pivot = Node3D.new()
	unit.pivot.scale = Vector3.ONE * _UNIT_SCALE
	unit.pivot.add_child(model)
	unit.height = ThumbnailStudio.bounds_of(model).end.y * _UNIT_SCALE
	unit.phase = TerrainMesh.jitter(get_child_count(), 3) * TAU
	add_child(unit.pivot)
	return unit


func _add_scenery(model_name: String, at: Vector3, turn: float, size: float) -> void:
	var model := LookModels.instantiate(MODEL_PATH % model_name)
	if model == null:
		return
	model.position = at
	model.rotation.y = turn
	model.scale = Vector3.ONE * size
	_room.add_child(model)


func _add_box(size: Vector3, at: Vector3, color: Color) -> void:
	var box := BoxMesh.new()
	box.size = size
	var instance := MeshInstance3D.new()
	instance.mesh = box
	instance.material_override = LookMaterials.flat(color)
	instance.position = at
	_room.add_child(instance)


## A see-through shell round a hero whose shield is up.
func _dome() -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = 0.4
	mesh.height = 0.8
	mesh.radial_segments = 12
	mesh.rings = 6
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = LookMaterials.translucent(Color(_SHIELD, 0.22))
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.position.y = 0.32
	instance.visible = false
	return instance


## A flat disc lying just above the ground, for rings and glows.
func _disc(radius: float, color: Color) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = 0.02
	mesh.radial_segments = 24
	mesh.rings = 1
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = LookMaterials.translucent(color)
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.position.y = 0.02
	return instance
