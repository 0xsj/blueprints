class_name AquariumView
extends Node3D
## Draws an AquariumGame as a wall of tanks on stepped plinths, with a model
## swimming about for every creature. It is told what to show, and what has
## just happened so it can be shown happening, and holds no rules; how the
## creatures move is for show only and is never saved.

const NONE := -1
const COLUMNS := 2
const MODEL_PATH := "res://art/models/%s.glb"

## How each kind of tank is drawn: the size of the water inside (width,
## height, depth) and the furniture on its sand, left to right. A kind that
## is not listed is drawn as DEFAULT_LOOK.
const DEFAULT_LOOK := {"size": Vector3(2.4, 1.4, 1.1), "decor": ["plant", "rock"]}
const LOOKS := {
	&"glass": {"size": Vector3(2.4, 1.4, 1.1), "decor": ["plant", "rock"]},
	&"reef": {"size": Vector3(2.7, 1.6, 1.2), "decor": ["coral", "plant", "rock", "coral"]},
	&"deep": {"size": Vector3(3.0, 1.8, 1.3), "decor": ["arch", "plant", "coral", "rock", "plant"]},
}

## How each species moves: speed in metres a second, the share of the water's
## height it keeps between (low to high), whether it stays upright instead of
## pointing where it goes, how far its tail swings, and reach, the room it
## needs from its middle to the glass. A species that is not listed swims as
## DEFAULT_STYLE.
const DEFAULT_STYLE := {
	"speed": 0.5, "low": 0.15, "high": 1.0, "upright": false, "wiggle": 0.3, "reach": 0.2
}
const STYLES := {
	&"guppy":
	{"speed": 0.65, "low": 0.25, "high": 1.0, "upright": false, "wiggle": 0.4, "reach": 0.17},
	&"clownfish":
	{"speed": 0.5, "low": 0.15, "high": 0.8, "upright": false, "wiggle": 0.32, "reach": 0.2},
	&"angelfish":
	{"speed": 0.35, "low": 0.3, "high": 0.9, "upright": false, "wiggle": 0.2, "reach": 0.3},
	&"seahorse":
	{"speed": 0.18, "low": 0.1, "high": 0.7, "upright": true, "wiggle": 0.08, "reach": 0.25},
	&"turtle":
	{"speed": 0.28, "low": 0.2, "high": 0.9, "upright": false, "wiggle": 0.08, "reach": 0.45},
	&"ray":
	{"speed": 0.4, "low": 0.0, "high": 0.4, "upright": false, "wiggle": 0.05, "reach": 0.48},
	&"octopus":
	{"speed": 0.22, "low": 0.05, "high": 0.5, "upright": true, "wiggle": 0.1, "reach": 0.36},
}

const _SLOT_SPACING := 3.5
const _ROW_DEPTH := 1.6
const _ROW_RISE := 2.15
const _FRONT_HEIGHT := 1.1
const _PLINTH_SIZE := Vector2(3.3, 1.5)
## The base a tank stands on, tall enough to carry its sign.
const _TRAY := 0.3
const _SAND := 0.1
const _POST := 0.05
const _YOUNG_SCALE := 0.55
const _PLINTH := Color("#44566a")
const _PLINTH_TOP := Color("#607890")
const _FRAME := Color("#26323d")
const _SAND_COLOR := Color("#ead9ab")
const _FLOOR := Color("#22303c")
const _WALL := Color("#1c4460")
const _MURK := Color("#6d7a34")
const _UNWELL := Color("#b9c2b0")
const _PELLET := Color("#8a5a2b")
const _FOAM := Color(1.0, 1.0, 1.0, 0.85)
const _SPARKLE := Color(1.0, 0.92, 0.5, 0.95)
const _HEALTHY := Color(0.55, 0.95, 0.6, 0.9)
const _SICKLY := Color(0.62, 0.68, 0.3, 0.9)
const _GOLD := Color("#f6c443")
const _DUST := Color(0.8, 0.84, 0.9, 0.9)
const _BADGES := {
	"sick": Color("#d9542b"),
	"hungry": Color("#f2a03d"),
	"dirty": Color("#8a9a3c"),
}


## One creature's model and where it is going.
class Swimmer:
	extends RefCounted
	var pivot: Node3D
	var model: Node3D
	var species := &""
	var tank := 0
	var color := Color.WHITE
	var style: Dictionary = {}
	var spot := Vector3.ZERO
	var target := Vector3.ZERO
	var velocity := Vector3.ZERO
	var until := 0.0
	var phase := 0.0
	var size := 1.0
	var hungry := false
	var sick := false
	var grown := false


var _slots: Array[Node3D] = []
var _shells: Array[Node3D] = []
var _schools: Array[Node3D] = []
var _waters: Array[StandardMaterial3D] = []
var _badges: Array[Label3D] = []
var _signs: Array[Label3D] = []
var _kinds: Array[StringName] = []
var _colors: Array[Color] = []
var _swimmers: Dictionary = {}
var _selection: MeshInstance3D
var _selected := NONE
var _rng := RandomNumberGenerator.new()
var _time := 0.0
var _still := false
## How many times each kind of moment has been shown since the room was
## built: splash, gone, grown, badge, tank, rebuilt, well, sick, cheer,
## upgrade, coin.
var _shown := Tally.new()
var _needs: Array[String] = []
var _next_coin := 0


## Where a slot's plinth stands on the floor. Slots fill left to right, and
## each row behind stands higher so it shows above the one in front.
static func slot_position(index: int) -> Vector3:
	var column := index % COLUMNS
	var row := index / COLUMNS
	return Vector3(
		(column - (COLUMNS - 1) * 0.5) * _SLOT_SPACING, 0.0, _ROW_DEPTH * 0.5 - row * _ROW_DEPTH
	)


## How high a slot's plinth is.
static func plinth_height(index: int) -> float:
	return _FRONT_HEIGHT + (index / COLUMNS) * _ROW_RISE


## How tall a kind of tank stands on its plinth, base included.
static func tank_height(kind: StringName) -> float:
	var water: Vector3 = look(kind)["size"]
	return _TRAY + water.y


static func look(kind: StringName) -> Dictionary:
	return LOOKS.get(kind, DEFAULT_LOOK)


static func style(species: StringName) -> Dictionary:
	return STYLES.get(species, DEFAULT_STYLE)


## Half the size of the box a creature's middle may move in, for a kind of
## tank, a species and how grown it is drawn (1 is full size).
static func swim_room(kind: StringName, species: StringName, size: float) -> Vector3:
	var water: Vector3 = look(kind)["size"]
	var reach: float = style(species)["reach"] * size
	var half := Vector3(water.x * 0.5, (water.y - _SAND) * 0.5, water.z * 0.5)
	return (half - Vector3(reach, reach * 0.6, reach)).max(Vector3.ONE * 0.02)


## How large a creature is drawn, from young to full size.
static func drawn_size(age: int, grow_ticks: int) -> float:
	if grow_ticks <= 0:
		return 1.0
	return lerpf(_YOUNG_SCALE, 1.0, clampf(float(age) / grow_ticks, 0.0, 1.0))


## A species' model in its colour: its own, or the plain fish when it has
## none.
static func creature_model(species: StringName, color: Color) -> Node3D:
	var model := LookModels.instantiate_first([MODEL_PATH % species, MODEL_PATH % "fish"])
	if model == null:
		model = Node3D.new()
	LookModels.repaint(model, color)
	return model


## Builds the room, a plinth for every tank there could be, and the
## aquarium as it stands.
func show_game(game: AquariumGame) -> void:
	for child in get_children():
		child.queue_free()
	_slots.clear()
	_shells.clear()
	_schools.clear()
	_waters.clear()
	_badges.clear()
	_signs.clear()
	_kinds.clear()
	_colors.clear()
	_swimmers.clear()
	_selected = NONE
	_shown.clear()
	_needs.clear()
	_next_coin = 0
	_rng.seed = game.run_seed

	var count := game.definitions.max_tanks
	_add_room(count)
	for index in count:
		_add_slot(index)

	_selection = MeshInstance3D.new()
	_selection.mesh = BoxMesh.new()
	_selection.material_override = LookMaterials.unshaded(Color.WHITE)
	_selection.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_selection.visible = false
	add_child(_selection)
	refresh(game, false)


## Brings tanks, water, signs and creatures up to date. With
## [param animate], what has changed is shown changing: a new tank drops
## onto its plinth and a rebuilt one swells, an arrival splashes in at the
## surface, a creature that has gone leaves bubbles, one that has grown up
## sparkles, and a tank's badge swells when what it asks for changes.
## Reduced motion shows the change without any of that.
func refresh(game: AquariumGame, animate: bool = true) -> void:
	if _slots.is_empty():
		return
	var lively := animate and not _still and is_inside_tree()
	for index in _slots.size():
		var tank := game.tank(index)
		var kind: StringName = tank.get("kind", &"")
		if _kinds[index] != kind:
			var was := _kinds[index]
			_build_shell(index, kind, tank.get("color", Color.WHITE))
			if lively and kind != &"":
				_show_installed(index, was == &"")
		if tank.is_empty():
			continue
		_show_water(index, tank["dirt"])
		_signs[index].text = "%s  %d/%d" % [tr(tank["name"]), tank["used"], tank["capacity"]]

	var needs: Array[String] = []
	needs.resize(_slots.size())
	needs.fill("")
	var seen := {}
	for id in game.creature_ids():
		var creature := game.creature(id)
		seen[id] = true
		var swimmer: Swimmer = _swimmers.get(id)
		if swimmer == null:
			swimmer = _add_swimmer(game, creature, animate)
			_swimmers[id] = swimmer
			if lively:
				_fizz(&"splash", swimmer.tank, swimmer.spot, _FOAM, 14)
		var was_grown := swimmer.grown
		_update_swimmer(game, swimmer, creature)
		if lively and swimmer.grown and not was_grown:
			_fizz(&"grown", swimmer.tank, swimmer.spot, _SPARKLE, 12)
		var tank_index: int = creature["tank"]
		if tank_index < 0 or tank_index >= needs.size():
			continue
		if creature["sick"]:
			needs[tank_index] = "sick"
		elif creature["hunger"] >= AquariumGame.HUNGRY_FROM and needs[tank_index] != "sick":
			needs[tank_index] = "hungry"
	for id: int in _swimmers.keys():
		if not seen.has(id):
			if lively:
				_fizz(&"gone", _swimmers[id].tank, _swimmers[id].spot, _FOAM, 10)
			_swimmers[id].pivot.queue_free()
			_swimmers.erase(id)

	for index in _slots.size():
		var tank := game.tank(index)
		var need := needs[index]
		if need == "" and not tank.is_empty() and tank["dirt"] >= AquariumGame.DIRTY_FROM:
			need = "dirty"
		_badges[index].visible = need != ""
		if need != "":
			_badges[index].text = tr(need.capitalize())
			_badges[index].modulate = _BADGES[need]
		if index < _needs.size() and _needs[index] != need and need != "" and lively:
			_note(&"badge")
			Motion.pop(_badges[index], false, 0.35)
		needs[index] = need
	_needs = needs
	select(_selected)


## Shows one thing the rules have reported, where it happened: [param entry]
## is an entry of the game's feed. Call it after [method refresh]. A creature
## taken ill clouds the water round it and one that is better brightens it;
## a goal met sends bubbles through every tank, and an upgrade makes every
## tank swell. Reduced motion shows nothing.
func show_event(entry: Dictionary) -> void:
	if _slots.is_empty() or _still or not is_inside_tree():
		return
	var kind: StringName = entry.get("kind", &"")
	match kind:
		&"sick", &"well":
			var swimmer: Swimmer = _swimmers.get(entry.get("creature", NONE))
			if swimmer != null:
				var color := _SICKLY if kind == &"sick" else _HEALTHY
				_fizz(kind, swimmer.tank, swimmer.spot, color, 12)
		&"goal":
			_note(&"cheer")
			for index in _slots.size():
				if _kinds[index] != &"":
					show_cleaning(index)
		&"upgrade":
			_note(&"upgrade")
			for index in _slots.size():
				if _kinds[index] != &"":
					Motion.pop(_shells[index], false, 0.06)


## Lifts a coin out of the top of a tank that has creatures in it, a
## different one each time, for takings that have come in.
func show_takings() -> void:
	if _slots.is_empty() or _still or not is_inside_tree():
		return
	for attempt in _slots.size():
		var index := (_next_coin + attempt) % _slots.size()
		if _kinds[index] == &"" or shown_in(index) == 0:
			continue
		_next_coin = index + 1
		_note(&"coin")
		var disc := CylinderMesh.new()
		disc.top_radius = 0.16
		disc.bottom_radius = 0.16
		disc.height = 0.05
		disc.radial_segments = 12
		disc.rings = 1
		var coin := MeshInstance3D.new()
		coin.mesh = disc
		coin.material_override = LookMaterials.unshaded(_GOLD)
		coin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		coin.rotation.x = PI * 0.5
		coin.position = slot_top(index) - slot_position(index) - Vector3(0.0, 0.25, 0.0)
		_slots[index].add_child(coin)
		var rise := coin.create_tween()
		rise.tween_property(coin, "position:y", coin.position.y + 0.7, 0.7).set_ease(Tween.EASE_OUT)
		rise.parallel().tween_property(coin, "rotation:y", TAU, 0.7)
		rise.tween_property(coin, "scale", Vector3.ONE * 0.05, 0.15)
		rise.tween_callback(coin.queue_free)
		return


## How many times a kind of moment has been shown since the room was built.
func shown(kind: StringName) -> int:
	return _shown.count(kind)


## How many slots there are, with or without a tank.
func slot_count() -> int:
	return _slots.size()


## How many creatures are shown in a tank.
func shown_in(tank_index: int) -> int:
	var count := 0
	for swimmer: Swimmer in _swimmers.values():
		if swimmer.tank == tank_index:
			count += 1
	return count


## The slot under a point on the screen, or NONE.
func slot_at(camera: Camera3D, screen_position: Vector2) -> int:
	if camera == null:
		return NONE
	var inverse := global_transform.affine_inverse()
	var from := inverse * camera.project_ray_origin(screen_position)
	var direction := inverse.basis * camera.project_ray_normal(screen_position)
	var best := NONE
	var nearest := INF
	for index in _slots.size():
		var hit: Variant = _box(index).intersects_ray(from, direction)
		if hit is Vector3 and from.distance_to(hit) < nearest:
			nearest = from.distance_to(hit)
			best = index
	return best


## Marks one slot as selected, or none with NONE.
func select(index: int) -> void:
	_selected = index if index >= 0 and index < _slots.size() else NONE
	if _selection == null:
		return
	_selection.visible = _selected != NONE
	if _selected == NONE:
		return
	var water: Vector3 = look(_kinds[_selected])["size"]
	var plate: BoxMesh = _selection.mesh
	plate.size = Vector3(water.x + 0.36, 0.05, water.z + 0.36)
	_selection.position = (
		slot_position(_selected) + Vector3(0.0, plinth_height(_selected) + 0.025, 0.0)
	)


## The point just above a slot, for floating text.
func slot_top(index: int) -> Vector3:
	if index < 0 or index >= _slots.size():
		return Vector3.ZERO
	return _box(index).get_center() + Vector3(0.0, _box(index).size.y * 0.5 + 0.1, 0.0)


## The rectangle on the floor that the tanks stand on.
func bounds() -> Rect2:
	var rows := ceili(float(maxi(_slots.size(), 1)) / COLUMNS)
	var width := (COLUMNS - 1) * _SLOT_SPACING + _PLINTH_SIZE.x
	var depth := (rows - 1) * _ROW_DEPTH + _PLINTH_SIZE.y
	return Rect2(-width * 0.5, _ROW_DEPTH * 0.5 + _PLINTH_SIZE.y * 0.5 - depth, width, depth)


## The height for the camera to look at: below the middle of the wall of
## tanks, which leaves the bottom of the screen for the tank bar.
func middle_height() -> float:
	var rows := ceili(float(maxi(_slots.size(), 1)) / COLUMNS)
	var top := plinth_height((rows - 1) * COLUMNS) + 2.4
	return (_FRONT_HEIGHT - 2.2 + top) * 0.5


## Drops food into a tank and sends its creatures up after it.
func show_feeding(tank_index: int) -> void:
	if tank_index < 0 or tank_index >= _slots.size() or _kinds[tank_index] == &"":
		return
	var water: Vector3 = look(_kinds[tank_index])["size"]
	for swimmer: Swimmer in _swimmers.values():
		if swimmer.tank != tank_index:
			continue
		var room := swim_room(_kinds[tank_index], swimmer.species, swimmer.size)
		swimmer.target = Vector3(_rng.randf_range(-room.x, room.x) * 0.6, room.y, 0.0)
		swimmer.until = _time + 2.5
	if _still or not is_inside_tree():
		return
	var ball := SphereMesh.new()
	ball.radius = 0.03
	ball.height = 0.06
	ball.radial_segments = 6
	ball.rings = 3
	for pellet in 10:
		var crumb := MeshInstance3D.new()
		crumb.mesh = ball
		crumb.material_override = LookMaterials.flat(_PELLET)
		crumb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var top := Vector3(
			_rng.randf_range(-0.4, 0.4) * water.x,
			(water.y - _SAND) * 0.5,
			_rng.randf_range(-0.3, 0.3) * water.z
		)
		crumb.position = top
		_schools[tank_index].add_child(crumb)
		var tween := crumb.create_tween()
		var fall := _rng.randf_range(1.2, 2.2)
		tween.tween_property(crumb, "position:y", top.y - water.y * 0.55, fall)
		tween.parallel().tween_property(crumb, "scale", Vector3.ONE * 0.2, fall)
		tween.tween_callback(crumb.queue_free)


## A rush of bubbles through a tank that has just been cleaned.
func show_cleaning(tank_index: int) -> void:
	if tank_index < 0 or tank_index >= _slots.size() or _kinds[tank_index] == &"":
		return
	if _still or not is_inside_tree():
		return
	var water: Vector3 = look(_kinds[tank_index])["size"]
	var burst := _bubbles(water, 28)
	burst.one_shot = true
	burst.explosiveness = 0.7
	burst.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	burst.emission_box_extents = Vector3(water.x * 0.45, 0.05, water.z * 0.4)
	burst.position = Vector3(0.0, -(water.y - _SAND) * 0.5, 0.0)
	burst.finished.connect(burst.queue_free)
	_schools[tank_index].add_child(burst)
	burst.emitting = true


## Holds every creature and bubble still, for reduced motion.
func set_still(still: bool) -> void:
	_still = still
	LookMaterials.set_still(still)
	for shell in _shells:
		for child in shell.get_children():
			if child is CPUParticles3D:
				child.emitting = not still


func _note(kind: StringName) -> void:
	_shown.note(kind)


## A new tank drops onto its plinth in a puff of dust; a rebuilt one swells.
func _show_installed(index: int, new: bool) -> void:
	if not new:
		_note(&"rebuilt")
		Motion.pop(_shells[index], false, 0.08)
		return
	_note(&"tank")
	Motion.drop_in(_shells[index], false, 1.6)
	var puff := LookEffects.puff(_DUST)
	puff.position = Vector3(0.0, plinth_height(index) + 0.1, _PLINTH_SIZE.y * 0.5)
	puff.amount = 18
	puff.lifetime = 0.8
	puff.scale_amount_min = 2.2
	puff.scale_amount_max = 3.4
	puff.scale = Vector3.ONE * 3.6
	_slots[index].add_child(puff)
	puff.emitting = true


## A burst of bubbles in a tank, round a point in its water, which removes
## itself.
func _fizz(kind: StringName, tank_index: int, at: Vector3, color: Color, amount: int) -> void:
	if tank_index < 0 or tank_index >= _schools.size() or _kinds[tank_index] == &"":
		return
	_note(kind)
	var burst := _bubbles(look(_kinds[tank_index])["size"], amount)
	var ball: SphereMesh = burst.mesh
	var material: StandardMaterial3D = ball.material
	material.albedo_color = color
	burst.one_shot = true
	burst.explosiveness = 0.9
	burst.spread = 180.0
	burst.initial_velocity_min = 0.4
	burst.initial_velocity_max = 0.9
	burst.damping_min = 0.6
	burst.damping_max = 1.0
	burst.lifetime = 0.8
	burst.scale_amount_min = 1.6
	burst.scale_amount_max = 3.0
	burst.position = at
	burst.finished.connect(burst.queue_free)
	_schools[tank_index].add_child(burst)
	burst.emitting = true


func _process(delta: float) -> void:
	if _still:
		return
	_time += delta
	for swimmer: Swimmer in _swimmers.values():
		_swim(swimmer, delta)


func _swim(swimmer: Swimmer, delta: float) -> void:
	var kind := _kinds[swimmer.tank] if swimmer.tank < _kinds.size() else &""
	var room := swim_room(kind, swimmer.species, swimmer.size)
	if _time >= swimmer.until or swimmer.spot.distance_to(swimmer.target) < 0.12:
		swimmer.target = _somewhere(swimmer, room)
		swimmer.until = _time + _rng.randf_range(2.5, 6.0)
	var speed: float = swimmer.style["speed"] * (0.35 if swimmer.sick else 1.0)
	var wanted := (swimmer.target - swimmer.spot).limit_length(1.0) * speed
	swimmer.velocity = swimmer.velocity.lerp(wanted, 1.0 - exp(-2.0 * delta))
	swimmer.spot = (swimmer.spot + swimmer.velocity * delta).clamp(-room, room)
	swimmer.pivot.position = swimmer.spot

	var upright: bool = swimmer.style["upright"]
	var heading := swimmer.velocity
	heading.y = 0.0 if upright else clampf(heading.y, -0.3, 0.3) * 0.6
	if heading.length() > 0.02:
		var facing := Basis.looking_at(heading.normalized(), Vector3.UP)
		swimmer.pivot.basis = (
			swimmer.pivot.basis.slerp(facing, 1.0 - exp(-4.0 * delta)).orthonormalized()
		)
	var beat := sin(_time * (5.0 + speed * 6.0) + swimmer.phase)
	if upright:
		swimmer.model.position.y = beat * 0.03
		swimmer.model.rotation.z = beat * swimmer.style["wiggle"]
	else:
		swimmer.model.rotation.y = beat * swimmer.style["wiggle"]


## A hungry creature waits near the surface, a sick one sinks to the sand,
## and the rest keep to their own part of the water.
func _somewhere(swimmer: Swimmer, room: Vector3) -> Vector3:
	var low: float = swimmer.style["low"]
	var high: float = swimmer.style["high"]
	if swimmer.sick:
		low = 0.0
		high = 0.15
	elif swimmer.hungry:
		low = 0.8
		high = 1.0
	return Vector3(
		_rng.randf_range(-room.x, room.x),
		lerpf(-room.y, room.y, _rng.randf_range(low, high)),
		_rng.randf_range(-room.z, room.z)
	)


func _add_swimmer(game: AquariumGame, creature: Dictionary, animate: bool) -> Swimmer:
	var swimmer := Swimmer.new()
	swimmer.species = creature["species"]
	swimmer.style = style(swimmer.species)
	swimmer.color = game.definitions.kind(swimmer.species).get("color", Color.WHITE)
	swimmer.tank = clampi(creature["tank"], 0, _slots.size() - 1)
	swimmer.phase = _rng.randf_range(0.0, TAU)
	swimmer.pivot = Node3D.new()
	swimmer.model = creature_model(swimmer.species, swimmer.color)
	var grow_ticks: int = game.definitions.kind(swimmer.species).get("grow_ticks", 0)
	swimmer.size = drawn_size(creature["age"], grow_ticks)
	swimmer.grown = swimmer.size >= 1.0
	swimmer.model.scale = Vector3.ONE * swimmer.size
	swimmer.pivot.add_child(swimmer.model)
	swimmer.pivot.rotation.y = _rng.randf_range(0.0, TAU)
	_schools[swimmer.tank].add_child(swimmer.pivot)

	var room := swim_room(_kinds[swimmer.tank], swimmer.species, swimmer.size)
	swimmer.spot = _somewhere(swimmer, room)
	if animate:
		# A newcomer is let in at the surface.
		swimmer.spot.y = room.y
	swimmer.target = _somewhere(swimmer, room)
	swimmer.until = _time + _rng.randf_range(1.0, 4.0)
	swimmer.pivot.position = swimmer.spot
	return swimmer


func _update_swimmer(game: AquariumGame, swimmer: Swimmer, creature: Dictionary) -> void:
	var tank_index := clampi(creature["tank"], 0, _slots.size() - 1)
	if tank_index != swimmer.tank:
		swimmer.tank = tank_index
		swimmer.pivot.reparent(_schools[tank_index], false)
	var grow_ticks: int = game.definitions.kind(swimmer.species).get("grow_ticks", 0)
	swimmer.size = drawn_size(creature["age"], grow_ticks)
	swimmer.grown = swimmer.size >= 1.0
	# The pivot turns to face where it is going, so the model carries the size.
	if not is_equal_approx(swimmer.model.scale.x, swimmer.size):
		swimmer.model.scale = Vector3.ONE * swimmer.size
	swimmer.hungry = creature["hunger"] >= AquariumGame.HUNGRY_FROM
	if swimmer.sick != creature["sick"]:
		swimmer.sick = creature["sick"]
		LookModels.repaint(
			swimmer.model, swimmer.color.lerp(_UNWELL, 0.65) if swimmer.sick else swimmer.color
		)
		swimmer.until = 0.0


func _add_room(count: int) -> void:
	var rows := ceili(float(maxi(count, 1)) / COLUMNS)
	var top := plinth_height((rows - 1) * COLUMNS) + 3.0
	_add_box(self, Vector3(40.0, 0.2, 24.0), Vector3(0.0, -0.1, 0.0), LookMaterials.flat(_FLOOR))
	var behind := slot_position((rows - 1) * COLUMNS).z - _PLINTH_SIZE.y * 0.5 - 0.3
	_add_box(
		self,
		Vector3(40.0, top + 8.0, 0.3),
		Vector3(0.0, (top + 8.0) * 0.5, behind),
		LookMaterials.flat(_WALL)
	)


func _add_slot(index: int) -> void:
	var slot := Node3D.new()
	slot.position = slot_position(index)
	add_child(slot)
	_slots.append(slot)
	var height := plinth_height(index)
	_add_box(
		slot,
		Vector3(_PLINTH_SIZE.x, height, _PLINTH_SIZE.y),
		Vector3(0.0, height * 0.5, 0.0),
		LookMaterials.flat(_PLINTH)
	)
	_add_box(
		slot,
		Vector3(_PLINTH_SIZE.x + 0.1, 0.08, _PLINTH_SIZE.y + 0.1),
		Vector3(0.0, height - 0.04, 0.0),
		LookMaterials.flat(_PLINTH_TOP)
	)

	var badge := _label(72, Color.WHITE)
	badge.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	badge.no_depth_test = true
	badge.outline_size = 20
	badge.outline_modulate = Color(0.08, 0.1, 0.12)
	badge.visible = false
	slot.add_child(badge)
	_badges.append(badge)

	var school := Node3D.new()
	slot.add_child(school)
	_schools.append(school)
	_shells.append(null)
	_signs.append(null)
	_waters.append(null)
	_kinds.append(&"?")
	_colors.append(Color.WHITE)
	_build_shell(index, &"", Color.WHITE)


## Draws a slot's tank, or the empty plinth waiting for one. The creatures
## are kept apart, so rebuilding a tank does not disturb them.
func _build_shell(index: int, kind: StringName, color: Color) -> void:
	if _shells[index] != null:
		_shells[index].queue_free()
	var shell := Node3D.new()
	var base := plinth_height(index)
	shell.position.y = base
	_slots[index].add_child(shell)
	_shells[index] = shell
	_kinds[index] = kind
	_colors[index] = color
	_waters[index] = null

	var water: Vector3 = look(kind)["size"]
	_schools[index].position.y = base + _TRAY + _SAND + (water.y - _SAND) * 0.5
	# Inside the top of the tank, where it covers no other tank's sign.
	_badges[index].position = Vector3(0.0, base + _TRAY + water.y - 0.26, water.z * 0.5)
	var plate := _label(52, Color.WHITE)
	shell.add_child(plate)
	_signs[index] = plate
	if kind == &"":
		plate.text = "Room for a tank"
		plate.position = Vector3(0.0, 0.2, _PLINTH_SIZE.y * 0.5 - 0.1)
		var plus := _label(220, Color(1.0, 1.0, 1.0, 0.85))
		plus.text = "+"
		plus.position = Vector3(0.0, 0.85, 0.0)
		shell.add_child(plus)
		return

	plate.position = Vector3(0.0, _TRAY * 0.5, water.z * 0.5 + 0.08)
	var frame := LookMaterials.flat(_FRAME)
	_add_box(
		shell, Vector3(water.x + 0.14, _TRAY, water.z + 0.14), Vector3(0.0, _TRAY * 0.5, 0.0), frame
	)
	_add_box(
		shell,
		Vector3(water.x, _SAND, water.z),
		Vector3(0.0, _TRAY + _SAND * 0.5, 0.0),
		LookMaterials.flat(_SAND_COLOR)
	)
	_add_box(
		shell,
		Vector3(water.x, water.y, 0.04),
		Vector3(0.0, _TRAY + water.y * 0.5, -water.z * 0.5 - 0.02),
		LookMaterials.flat(color.darkened(0.45))
	)
	for side: float in [-1.0, 1.0]:
		for depth: float in [-1.0, 1.0]:
			_add_box(
				shell,
				Vector3(_POST, water.y, _POST),
				Vector3(side * water.x * 0.5, _TRAY + water.y * 0.5, depth * water.z * 0.5),
				frame
			)
		_add_box(
			shell,
			Vector3(_POST, _POST, water.z),
			Vector3(side * water.x * 0.5, _TRAY + water.y, 0.0),
			frame
		)
		_add_box(
			shell,
			Vector3(water.x, _POST, _POST),
			Vector3(0.0, _TRAY + water.y, side * water.z * 0.5),
			frame
		)

	var decor: Array = look(kind)["decor"]
	for place in decor.size():
		var model := LookModels.instantiate(MODEL_PATH % decor[place])
		if model == null:
			continue
		var across := lerpf(-0.38, 0.38, (place + 0.5) / decor.size()) * water.x
		model.position = Vector3(across, _TRAY + _SAND, -water.z * (0.12 + 0.2 * (place % 2)))
		model.rotation.y = TAU * TerrainMesh.jitter(index + 3, place + 7)
		model.scale = Vector3.ONE * 1.3
		shell.add_child(model)

	var filling := StandardMaterial3D.new()
	filling.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	filling.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_waters[index] = filling
	var body := _add_box(
		shell,
		Vector3(water.x, water.y - _SAND - 0.06, water.z),
		Vector3(0.0, _TRAY + _SAND + (water.y - _SAND - 0.06) * 0.5, 0.0),
		filling
	)
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var stream := _bubbles(water, 5)
	stream.position = Vector3(water.x * 0.36, _TRAY + _SAND, water.z * 0.2)
	stream.emitting = not _still
	shell.add_child(stream)


## Clean water is a light wash of the tank's colour; dirty water turns
## green and hard to see through.
func _show_water(index: int, dirt: float) -> void:
	var filling := _waters[index]
	if filling == null:
		return
	var clean := Color(_colors[index], 0.22)
	var filthy := Color(_MURK, 0.72)
	filling.albedo_color = clean.lerp(filthy, clampf(dirt, 0.0, 1.0))


## Bubbles rising to the surface of a tank from the node's position.
func _bubbles(water: Vector3, amount: int) -> CPUParticles3D:
	var ball := SphereMesh.new()
	ball.radius = 0.035
	ball.height = 0.07
	ball.radial_segments = 6
	ball.rings = 3
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(1.0, 1.0, 1.0, 0.7)
	ball.material = material
	var particles := CPUParticles3D.new()
	particles.mesh = ball
	particles.amount = amount
	particles.direction = Vector3.UP
	particles.spread = 6.0
	particles.gravity = Vector3.ZERO
	particles.initial_velocity_min = 0.45
	particles.initial_velocity_max = 0.6
	particles.lifetime = (water.y - _SAND - 0.1) / 0.6
	particles.scale_amount_min = 0.5
	particles.scale_amount_max = 1.2
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return particles


## The box a tap must land in to pick a slot: its tank, or the space one
## would take.
func _box(index: int) -> AABB:
	var water: Vector3 = look(_kinds[index])["size"]
	var corner := slot_position(index) + Vector3(-water.x * 0.5, plinth_height(index) - 0.5, 0.0)
	corner.z -= water.z * 0.5
	return AABB(corner, Vector3(water.x, water.y + _TRAY + 0.5, water.z))


func _label(font_size: int, color: Color) -> Label3D:
	var label := Label3D.new()
	label.font = UiTheme.font(UiTheme.TITLE_WEIGHT)
	label.font_size = font_size
	label.pixel_size = 0.004
	label.modulate = color
	label.outline_size = 0
	label.shaded = false
	return label


func _add_box(parent: Node3D, size: Vector3, at: Vector3, material: Material) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = size
	var instance := MeshInstance3D.new()
	instance.mesh = box
	instance.material_override = material
	instance.position = at
	parent.add_child(instance)
	return instance
