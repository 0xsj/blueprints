class_name CrisisMapView
extends Node3D
## Draws a CrisisGame as a board of hexagonal tiles: terrain, scenery, fires,
## crews, firebreaks and what has burned. It is told when to refresh, and
## what has just happened so it can be shown happening, and holds no rules.

const HEX_SIZE := 1.0
const MODEL_PATH := "res://art/models/%s.glb"
const _TILE_GAP := 0.04
const _CHARRED := Color("#3a3431")
const _BOARD := Color("#5a4636")
const _FIREBREAK := Color("#7a5a3a")
const _SELECTED := Color(1.0, 1.0, 1.0, 0.9)
const _MAX_CREW_MARKERS := 3
const _SPARKS := Color(1.0, 0.55, 0.15, 0.95)
const _STEAM := Color(0.95, 0.97, 1.0, 0.8)
const _ASH := Color(0.2, 0.18, 0.17, 0.85)
const _WATER := Color(0.35, 0.65, 0.95, 0.9)
const _DUST := Color(0.75, 0.62, 0.45, 0.9)
const _ALARM := Color(1.0, 0.25, 0.15, 0.85)
## How much a tile darkens for each step of heat while it burns.
const _SCORCH_PER_STEP := 0.07
const _ALARM_PULSES := 3
const _DROP_HEIGHT := 4.0
const _DROP_SECONDS := 0.28
const _STATION := Color("#f2c94c")
## A crew on the road glides for most of a tick, then waits for the next.
const _ROAD_SECONDS := 0.4

## Tile height for each terrain; anything else uses the default.
const _HEIGHTS := {&"lake": 0.14, &"ridge": 0.5, &"town": 0.32, &"forest": 0.32}
const _DEFAULT_HEIGHT := 0.26

var _map: HexMap
var _tiles: Array[MeshInstance3D] = []
var _scenery: Array[Node3D] = []
var _fires: Array[Node3D] = []
var _smokes: Array[CPUParticles3D] = []
var _breaks: Array[MeshInstance3D] = []
var _crews: Array[Node3D] = []
var _tops: PackedFloat32Array = PackedFloat32Array()
var _states: PackedStringArray = PackedStringArray()
var _selection: MeshInstance3D
var _still := false
## False while the board is first laid out, so that what was already there
## does not arrive with a flourish.
var _lively := false
## How many times each kind of moment has been shown since the board was
## built: sparks, steam, ash, alarm, splash, dust, crew, flare.
var _shown := Tally.new()
var _flares := {}
## Crews on the road in a dispatch season, one model for each, and the flag
## over their station.
var _travellers: Array[Node3D] = []
var _station_flag: MeshInstance3D


## Builds the board for a season. Call [method refresh] afterwards.
func show_game(game: CrisisGame) -> void:
	for child in get_children():
		child.queue_free()
	_map = game.map
	_tiles.clear()
	_scenery.clear()
	_fires.clear()
	_smokes.clear()
	_breaks.clear()
	_crews.clear()
	_tops.resize(_map.size())
	_states.resize(_map.size())
	_states.fill("")
	_lively = false
	_shown.clear()
	_flares.clear()
	_travellers.clear()
	_station_flag = null

	_add_board()
	for index in _map.size():
		var region := game.region(index)
		var top: float = _HEIGHTS.get(region["terrain"], _DEFAULT_HEIGHT)
		_tops[index] = top
		var centre := _centre(index)

		var tile := MeshInstance3D.new()
		tile.mesh = _hexagon(HEX_SIZE - _TILE_GAP, top)
		tile.position = Vector3(centre.x, top * 0.5, centre.y)
		add_child(tile)
		_tiles.append(tile)

		var holder := Node3D.new()
		holder.position = Vector3(centre.x, top, centre.y)
		holder.rotation.y = TAU * TerrainMesh.jitter(index * 3, index * 7 + 1)
		add_child(holder)
		_scenery.append(holder)

		var fire := LookEffects.flames()
		fire.position = Vector3(centre.x, top, centre.y)
		fire.visible = false
		add_child(fire)
		_fires.append(fire)

		var smoke := LookEffects.smoke(Color(0.25, 0.23, 0.22, 0.7))
		smoke.position = Vector3(centre.x, top + 0.5, centre.y)
		smoke.amount = 8
		smoke.emitting = false
		add_child(smoke)
		_smokes.append(smoke)

		var ring := MeshInstance3D.new()
		ring.mesh = _ring(HEX_SIZE * 0.8, HEX_SIZE * 0.68)
		ring.material_override = LookMaterials.flat(_FIREBREAK)
		ring.position = Vector3(centre.x, top + 0.02, centre.y)
		ring.visible = false
		add_child(ring)
		_breaks.append(ring)

		var crews := Node3D.new()
		crews.position = Vector3(centre.x, top, centre.y)
		add_child(crews)
		_crews.append(crews)

	_selection = MeshInstance3D.new()
	_selection.mesh = _ring(HEX_SIZE * 0.97, HEX_SIZE * 0.87)
	_selection.material_override = LookMaterials.translucent(_SELECTED)
	_selection.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_selection.visible = false
	add_child(_selection)
	refresh(game)
	_lively = true


## Shows something the season reported happening in a region: a fire
## starting or spreading, going out, burning out, or a town being lost. Other
## kinds, and regions that are not on the map, are ignored. With reduced
## motion nothing is shown.
func show_event(kind: StringName, index: int) -> void:
	if _map == null or not _map.has(index) or _still:
		return
	match kind:
		&"ignition", &"spread":
			_burst(&"sparks", index, _SPARKS, 3.6)
			_alarm(index)
		&"out":
			_burst(&"steam", index, _STEAM, 4.2)
		&"burned":
			_burst(&"ash", index, _ASH, 4.2)
		&"town_lost":
			_burst(&"ash", index, _ASH, 6.5)


## Shows water falling on a region and bursting where it lands.
func show_water_drop(index: int) -> void:
	if _map == null or not _map.has(index) or _still:
		return
	_note(&"splash")
	var top := _top_of(index)
	var blob := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = 0.32
	ball.height = 0.8
	ball.radial_segments = 8
	ball.rings = 4
	blob.mesh = ball
	blob.material_override = LookMaterials.translucent(_WATER)
	blob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	blob.position = top + Vector3(0.0, _DROP_HEIGHT, 0.0)
	add_child(blob)
	var fall := blob.create_tween()
	fall.tween_property(blob, "position", top, _DROP_SECONDS).set_ease(Tween.EASE_IN)
	fall.tween_callback(_land_water.bind(blob, index))


## Shows a firebreak being dug: its ring swells into place in a cloud of dust.
func show_firebreak(index: int) -> void:
	if _map == null or not _map.has(index) or _still:
		return
	_burst(&"dust", index, _DUST, 4.2)
	Motion.pop(_breaks[index], false, 0.35)


## How many times a kind of moment has been shown since the board was built.
func shown(kind: StringName) -> int:
	return _shown.count(kind)


## Brings the board up to date. Only regions whose look has changed are
## touched.
func refresh(game: CrisisGame) -> void:
	if _map == null:
		return
	for index in _map.size():
		var region := game.region(index)
		# Heat is shown in steps, so a slowly changing fire is not redrawn
		# every tick.
		var heat_step := ceili(region["heat"] * 8.0)
		var state := (
			"%s|%d|%s|%d|%s"
			% [region["burned"], heat_step, region["firebreak"], region["crews"], region["terrain"]]
		)
		if _states[index] == state:
			continue
		_states[index] = state
		_show_region(game, region, heat_step)
	_show_roads(game)


## How many crews are drawn on the road.
func travellers() -> int:
	return _travellers.size()


## The region under a point on the ground, or HexMap.NONE.
func region_at(ground: Vector3) -> int:
	if _map == null:
		return HexMap.NONE
	var best := HexMap.NONE
	var nearest := HEX_SIZE * 0.95
	for index in _map.size():
		var distance := _centre(index).distance_to(Vector2(ground.x, ground.z))
		if distance < nearest:
			nearest = distance
			best = index
	return best


## Marks one region as selected, or none with HexMap.NONE.
func select(index: int) -> void:
	if _selection == null:
		return
	_selection.visible = _map != null and _map.has(index)
	if _selection.visible:
		var centre := _centre(index)
		_selection.position = Vector3(centre.x, _tops[index] + 0.05, centre.y)


## The point just above a region, for placing floating text.
func region_top(index: int) -> Vector3:
	if _map == null or not _map.has(index):
		return Vector3.ZERO
	var centre := _centre(index)
	return Vector3(centre.x, _tops[index] + 0.6, centre.y)


## The rectangle on the ground that the board covers.
func bounds() -> Rect2:
	var area := Rect2()
	if _map == null:
		return area
	for index in _map.size():
		var centre := _centre(index)
		area = Rect2(centre, Vector2.ZERO) if index == 0 else area.expand(centre)
	return area.grow(HEX_SIZE)


## Stops flames flickering and smoke rising, for reduced motion.
func set_still(still: bool) -> void:
	_still = still
	LookEffects.set_flames_still(still)
	_states.fill("")


func _show_region(game: CrisisGame, region: Dictionary, heat_step: int) -> void:
	var index: int = region["index"]
	var terrain := game.definitions.terrain(region["terrain"])
	var burned: bool = region["burned"]
	var color: Color = _CHARRED if burned else terrain["color"]
	if region["burning"] and not burned:
		color = color.lerp(_CHARRED, clampf(heat_step * _SCORCH_PER_STEP, 0.0, 0.6))
	_tiles[index].material_override = LookMaterials.flat(color)

	var holder := _scenery[index]
	var wanted: StringName = &"burned" if burned else region["terrain"]
	if holder.get_meta(&"kind", &"") != wanted:
		for child in holder.get_children():
			child.queue_free()
		var model := LookModels.instantiate(MODEL_PATH % wanted)
		if model != null:
			holder.add_child(model)
		holder.set_meta(&"kind", wanted)

	var burning: bool = region["burning"]
	var fire := _fires[index]
	var flaring := burning and not fire.visible and _lively and not _still
	fire.visible = burning
	if _flares.has(index):
		(_flares[index] as Tween).kill()
		_flares.erase(index)
	if burning:
		var full := Vector3.ONE * (0.6 + heat_step * 0.16)
		fire.scale = full
		if flaring and fire.is_inside_tree():
			# A new fire leaps up from nothing.
			_note(&"flare")
			fire.scale = full * 0.15
			var flare := fire.create_tween()
			flare.tween_property(fire, "scale", full, 0.4).set_trans(Tween.TRANS_BACK).set_ease(
				Tween.EASE_OUT
			)
			_flares[index] = flare
	_smokes[index].emitting = burning and not _still
	_breaks[index].visible = region["firebreak"] and not burned

	var crews := _crews[index]
	var shown := mini(region["crews"], _MAX_CREW_MARKERS)
	while crews.get_child_count() > shown:
		var extra := crews.get_child(crews.get_child_count() - 1)
		crews.remove_child(extra)
		extra.queue_free()
	while crews.get_child_count() < shown:
		var marker := LookModels.instantiate(MODEL_PATH % "crew")
		if marker == null:
			break
		# Crews park around the edge of the tile, facing the fire.
		var angle := TAU * (0.08 + 0.33 * crews.get_child_count())
		marker.position = Vector3(cos(angle), 0.0, sin(angle)) * HEX_SIZE * 0.6
		marker.rotation.y = -angle + PI
		crews.add_child(marker)
		if _lively and not _still:
			_note(&"crew")
			Motion.drop_in(marker, false, 1.2)


## Draws each crew on the road where it has got to, between the station
## and the region it is bound for or has left, and marks the station.
func _show_roads(game: CrisisGame) -> void:
	if not game.dispatch:
		return
	if _station_flag == null:
		_station_flag = MeshInstance3D.new()
		_station_flag.mesh = _ring(HEX_SIZE * 0.92, HEX_SIZE * 0.78)
		_station_flag.material_override = LookMaterials.flat(_STATION)
		_station_flag.position = _top_of(game.station) + Vector3(0.0, 0.03, 0.0)
		add_child(_station_flag)
	var trips := game.crew_trips()
	while _travellers.size() > trips.size():
		(_travellers.pop_back() as Node3D).queue_free()
	while _travellers.size() < trips.size():
		var marker := LookModels.instantiate(MODEL_PATH % "crew")
		if marker == null:
			return
		add_child(marker)
		_travellers.append(marker)
		marker.set_meta(&"placed", false)
		_note(&"road")
	var home := _top_of(game.station)
	for index in trips.size():
		var trip := trips[index]
		var outward: bool = trip["to"] != HexMap.NONE
		var far := _top_of(trip["to"] if outward else trip["from"])
		var done := 1.0 - float(trip["left"]) / float(maxi(trip["total"], 1))
		var from := home if outward else far
		var to := far if outward else home
		var marker := _travellers[index]
		var spot := from.lerp(to, done)
		var heading := to - from
		if heading.length_squared() > 0.0001:
			marker.rotation.y = atan2(heading.x, heading.z) - PI / 2.0
		# A crew glides from where it was a tick ago; one just made, or
		# drawn in a still picture, is simply put where it is.
		if _lively and not _still and marker.get_meta(&"placed"):
			marker.create_tween().tween_property(marker, "position", spot, _ROAD_SECONDS)
		else:
			marker.position = spot
		marker.set_meta(&"placed", true)


func _top_of(index: int) -> Vector3:
	var centre := _centre(index)
	return Vector3(centre.x, _tops[index], centre.y)


func _note(kind: StringName) -> void:
	_shown.note(kind)


## One burst of particles on a region, which removes itself.
func _burst(kind: StringName, index: int, color: Color, size: float) -> void:
	_note(kind)
	var puff := LookEffects.burst(color, size / LookEffects.BURST_SPREAD, 3.0)
	puff.position = _top_of(index) + Vector3(0.0, 0.25, 0.0)
	add_child(puff)
	puff.emitting = true


## A red ring that beats a few times round a region where fire has just
## arrived, then removes itself.
func _alarm(index: int) -> void:
	_note(&"alarm")
	var ring := MeshInstance3D.new()
	ring.mesh = _ring(HEX_SIZE * 0.97, HEX_SIZE * 0.8)
	ring.material_override = LookMaterials.translucent(_ALARM)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.position = _top_of(index) + Vector3(0.0, 0.07, 0.0)
	add_child(ring)
	var beat := ring.create_tween()
	for pulse in _ALARM_PULSES:
		beat.tween_property(ring, "scale", Vector3(1.3, 1.0, 1.3), 0.22).set_ease(Tween.EASE_OUT)
		beat.tween_property(ring, "scale", Vector3.ONE, 0.22).set_ease(Tween.EASE_IN)
	beat.tween_callback(ring.queue_free)


func _land_water(blob: Node3D, index: int) -> void:
	blob.queue_free()
	_burst(&"spray", index, _WATER, 5.0)
	_burst(&"steam", index, _STEAM, 3.6)


func _centre(index: int) -> Vector2:
	return _map.position(index, HEX_SIZE)


## A dark slab under the tiles, so the board reads as one object.
func _add_board() -> void:
	var area := bounds()
	var slab := CylinderMesh.new()
	slab.top_radius = maxf(area.size.x, area.size.y) * 0.5 + 0.2
	slab.bottom_radius = slab.top_radius + 0.25
	slab.height = 0.3
	slab.radial_segments = 6
	slab.rings = 1
	var board := MeshInstance3D.new()
	board.mesh = slab
	board.material_override = LookMaterials.flat(_BOARD)
	var centre := area.get_center()
	board.position = Vector3(centre.x, -0.16, centre.y)
	# The slab's corners point the same way as the tiles' do.
	board.rotation.y = PI / 6.0
	add_child(board)


## A six-sided prism with corners pointing along z, to match the map's layout.
func _hexagon(radius: float, height: float) -> ArrayMesh:
	var prism := CylinderMesh.new()
	prism.top_radius = radius
	prism.bottom_radius = radius
	prism.height = height
	prism.radial_segments = 6
	prism.rings = 1
	# Turn the shape itself, not the node, so nodes stay unrotated.
	var turned := ArrayMesh.new()
	var arrays := prism.surface_get_arrays(0)
	var turn := Basis(Vector3.UP, PI / 6.0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	for index in vertices.size():
		vertices[index] = turn * vertices[index]
		normals[index] = turn * normals[index]
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	turned.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return turned


## A flat six-sided ring lying on the ground.
func _ring(outer: float, inner: float) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	for side in 6:
		var from := PI / 6.0 + side * PI / 3.0
		var to := from + PI / 3.0
		var a := Vector3(cos(from), 0.0, sin(from))
		var b := Vector3(cos(to), 0.0, sin(to))
		# Wound so that the ring faces up.
		for corner: Vector3 in [a * outer, b * outer, a * inner, b * outer, b * inner, a * inner]:
			vertices.append(corner)
			normals.append(Vector3.UP)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
