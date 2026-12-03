extends Node3D
## The placement builder scene. It owns input, drawing and the HUD, and asks
## PlacementGame for every rule decision.

const DEFINITIONS_PATH := "res://data/placement.json"
## Raise this and add a migration to _app.saves when the saved data changes
## shape.
const SAVE_VERSION := 1
const SAVE_SLOT := &"run"
## What the best of is kept between games.
const BEST_SCORE := &"score"
const _CAMERA_SMOOTHING := 14.0
const _VALID_TINT := Color("#4fd08a")
const _BLOCKED_TINT := Color("#e2574c")
const _PLUS_MARK := Color(0.2, 0.75, 0.4, 0.7)
const _MINUS_MARK := Color(0.85, 0.25, 0.2, 0.7)

var _definitions: PlacementDefinitions
var _game: PlacementGame
var _selected: StringName = &""
var _preview_cell := Vector2i(-1, -1)
var _has_preview := false
var _coach := UiCoach.new()

@onready var _rig: OrbitCameraRig = $CameraRig
@onready var _island: IslandView = $Island
@onready var _buildings: Node3D = $Buildings
@onready var _preview: Node3D = $Preview
@onready var _hud: PlacementHud = $Hud
@onready var _shell: AppShell = $Shell
@onready var _feel: Feel = $Feel
@onready var _lighting: LightingRig = $Lighting
@onready var _app: GameApp = $App


func _ready() -> void:
	_rig.tapped.connect(_on_tapped)
	_hud.building_selected.connect(_on_building_selected)
	_hud.place_pressed.connect(_on_place_pressed)
	_hud.cancel_pressed.connect(_clear_preview)
	_hud.pack_chosen.connect(_on_pack_chosen)

	var loaded := PlacementDefinitions.load_file(DEFINITIONS_PATH)
	if loaded.is_failure():
		var problems: Array = loaded.details().get("problems", [])
		_shell.visible = false
		_hud.show_error("%s\n%s" % [loaded.message(), "\n".join(problems)])
		return
	_definitions = loaded.value()
	_define_tips()
	_app.bests.define(BEST_SCORE, "Highest score")
	_app.setting_changed.connect(_on_setting_changed)
	_app.music = MusicKit.BRIGHT
	_app.start(_shell, _feel, _lighting, SAVE_VERSION)
	_shell.new_game_requested.connect(_on_new_game_requested)
	_shell.continue_requested.connect(_show_hud.bind(true))
	_shell.play_again_requested.connect(_on_new_game_requested)
	_shell.menu_entered.connect(_on_menu_entered)

	# The island is drawn behind the menu, so there is always one to look at.
	if not _resume():
		start_run(-1)
	_on_menu_entered()


## Sound, vibration and graphics are handled by the app; this is what only
## this game knows how to do.
func _on_setting_changed(key: StringName, value: Variant) -> void:
	if key == Feel.REDUCED_MOTION:
		_island.set_still(value)
		_rig.smoothing = 0.0 if value else _CAMERA_SMOOTHING


## The menu offers Continue only for a run with something built on it.
func _on_menu_entered() -> void:
	_show_hud(false)
	_shell.set_continue_available(
		_has_progress(), "Start a new island? Your current island will be lost."
	)


## An untouched island is played as it is; anything else is replaced.
func _on_new_game_requested() -> void:
	if _has_progress() or _game.phase == PlacementGame.Phase.OVER:
		start_run(-1)
	_show_hud(true)
	# Reported when a player begins, not for the island behind the menu.
	_app.track(GameApp.GAME_STARTED)


func _has_progress() -> bool:
	return _game.phase != PlacementGame.Phase.OVER and not _game.placed().is_empty()


func _show_hud(shown: bool) -> void:
	_hud.visible = shown


## Starts a new island. A negative seed picks one from the clock.
func start_run(seed_value: int) -> void:
	if _definitions == null:
		return
	_game = PlacementGame.create(_definitions, _app.new_seed(seed_value))
	_show_run()
	_save()


## Continues the saved run, if there is one that can be continued. A save that
## cannot be read or no longer fits the game is left on disk and reported.
func _resume() -> bool:
	var loaded := _app.read_game(SAVE_SLOT)
	if loaded.code() == &"save_missing":
		return false
	var restored := loaded
	if loaded.is_ok():
		restored = PlacementGame.restore(_definitions, loaded.value())
	if restored.is_failure():
		push_warning("Saved run not loaded (%s): %s" % [restored.code(), restored.message()])
		_hud.notice = "Your saved island could not be loaded."
		return false
	var game: PlacementGame = restored.value()
	if game.phase == PlacementGame.Phase.OVER:
		return false
	_game = game
	_show_run()
	_after_change()
	return true


## Writes the run to disk, or removes the save once the run is over.
func _save() -> void:
	if _game == null:
		return
	var outcome: Outcome
	if _game.phase == PlacementGame.Phase.OVER:
		outcome = _app.erase_game(SAVE_SLOT)
	else:
		outcome = _app.write_game(SAVE_SLOT, _game.to_dictionary())
	if outcome.is_failure():
		push_warning("Run not saved (%s): %s" % [outcome.code(), outcome.message()])
		_hud.notice = "Progress could not be saved."


## Draws the current run from scratch and frames it.
func _show_run() -> void:
	_selected = &""
	for child in _buildings.get_children():
		child.queue_free()
	_island.show_map(_game.map)
	for entry in _game.placed():
		_add_building(entry["id"], entry["cell"])
	_clear_preview()
	_hud.hide_overlay()

	# Frame the land, not the whole map: the sea around it is empty.
	var map := _game.map
	_rig.frame(Rect2(0.0, 0.0, map.width, map.height), _land_bounds(map), 0.34, 35.0, 46.0)
	_refresh_hud()


## Plays up to [param moves] placements with the best available score, taking
## the first pack whenever one is offered. Used for captures and smoke runs.
func debug_autoplay(moves: int) -> void:
	_app.stop_saving()
	_app.settings.set_value(GameApp.TIPS, false)
	_feel.enabled = false
	start_run(2026)
	_shell.start_playing()
	_show_hud(true)
	var made := 0
	while made < moves and _game.phase != PlacementGame.Phase.OVER:
		if _game.phase == PlacementGame.Phase.CHOOSING:
			_game.choose_pack(0)
			continue
		var best := _game.best_placement()
		if best.is_empty():
			break
		_selected = best["id"]
		_place(best["cell"])
		made += 1
	# Leave a preview on screen so a capture shows the placement feedback.
	if _game.phase == PlacementGame.Phase.CHOOSING:
		_game.choose_pack(0)
	_hud.hide_overlay()
	if _game.phase == PlacementGame.Phase.OVER:
		return
	var next := _game.best_placement()
	if not next.is_empty():
		_selected = next["id"]
		_preview_cell = next["cell"]
		_has_preview = true
		_refresh_hud()
		_refresh_preview()


## What a new player is told, in the order it is told.
func _define_tips() -> void:
	var tips := _app.tips
	tips.define(&"pick", "Choose a building from your hand.")
	tips.define(&"spot", "Tap the island to try a spot. A building scores by what stands near it.")
	tips.define(&"build", "Happy with the score? Press Build.")
	_hud.add_child(_coach)
	_app.attach_coach(_coach, _tip_target)


## Where on the screen a tip points, or null while it does not apply.
func _tip_target(id: StringName) -> Variant:
	if _game == null or not _hud.visible or _hud.overlay_open():
		return null
	if _game.phase != PlacementGame.Phase.PLACING:
		return null
	match id:
		&"pick":
			if _selected == &"":
				return _hud.spot(&"hand")
		&"spot":
			if _selected != &"" and not _has_preview:
				var land := _land_bounds(_game.map).get_center()
				return _rig.camera.unproject_position(Vector3(land.x, 0.4, land.y))
		&"build":
			if _has_preview:
				return _hud.spot(&"build")
	return null


func _on_building_selected(building_id: StringName) -> void:
	_selected = building_id if building_id != _selected else &""
	if _selected != &"":
		_app.complete_tip(&"pick")
	_feel.cue(SoundKit.SELECT, Haptics.Kind.LIGHT)
	_refresh_hud()
	if _selected == &"":
		_clear_preview()
	elif _has_preview:
		_refresh_preview()


func _on_tapped(screen_position: Vector2) -> void:
	if _game == null or _game.phase != PlacementGame.Phase.PLACING or _selected == &"":
		return
	var ground: Variant = _rig.screen_to_ground(screen_position)
	if not (ground is Vector3):
		return
	var cell := Vector2i(floori(ground.x), floori(ground.z))
	if not _game.map.contains(cell):
		_clear_preview()
		return
	_preview_cell = cell
	_has_preview = true
	_app.complete_tip(&"spot")
	_refresh_preview()


func _on_place_pressed() -> void:
	if _has_preview and _selected != &"":
		_place(_preview_cell)


func _on_pack_chosen(index: int) -> void:
	if _game.choose_pack(index).is_ok():
		_feel.cue(SoundKit.SUCCESS, Haptics.Kind.LIGHT)
		_hud.hide_overlay()
		_save()
		_after_change()


func _place(cell: Vector2i) -> void:
	var building_id := _selected
	var outcome := _game.place(building_id, cell)
	if outcome.is_failure():
		_feel.cue(SoundKit.ERROR, Haptics.Kind.ERROR)
		_hud.show_blocked(_explain(outcome, building_id))
		return
	var result: Dictionary = outcome.value()
	_app.complete_tip(&"build")
	_feel.drop_in(_add_building(building_id, cell))
	if _feel.enabled and not _feel.reduced_motion:
		var dust := LookEffects.puff()
		dust.position = IslandView.cell_position(_game.map, cell) + Vector3(0.0, 0.05, 0.0)
		_buildings.add_child(dust)
		dust.emitting = true
	_celebrate(result, cell)
	if _game.hand_count(building_id) == 0:
		_selected = &""
	_clear_preview()
	_save()
	_after_change()


func _add_building(building_id: StringName, cell: Vector2i) -> Node3D:
	var model := BuildingVisuals.build(_definitions.building(building_id))
	model.position = IslandView.cell_position(_game.map, cell)
	_buildings.add_child(model)
	return model


## Sound, vibration and a floating score for a placement that just happened.
func _celebrate(result: Dictionary, cell: Vector2i) -> void:
	var total: int = result["total"]
	# Better placements ring a little higher.
	var pitch := clampf(1.0 + total * 0.03, 0.8, 1.6)
	if result["levels_gained"] > 0:
		_feel.cue(SoundKit.LEVEL_UP, Haptics.Kind.SUCCESS)
	else:
		_feel.cue(SoundKit.PLACE, Haptics.Kind.MEDIUM, pitch)
	if not _feel.enabled:
		return
	var label := UiParts.floating_label("%+d" % total, total >= 0, UiTheme.TITLE_FONT_SIZE)
	var above := IslandView.cell_position(_game.map, cell) + Vector3(0.0, 1.0, 0.0)
	_hud.add_child(label)
	UiParts.centre_on(label, _rig.camera.unproject_position(above))
	_feel.rise_and_fade(label)


func _after_change() -> void:
	_refresh_hud()
	match _game.phase:
		PlacementGame.Phase.CHOOSING:
			_hud.show_offers(_game)
		PlacementGame.Phase.OVER:
			_app.track(
				GameApp.GAME_FINISHED, {"score": _game.score, "buildings": _game.placed().size()}
			)
			_feel.cue(SoundKit.FINISH, Haptics.Kind.SUCCESS)
			var lines := PackedStringArray([tr("Final score %d") % _game.score])
			var best := Bests.line(_app.record(BEST_SCORE, _game.score))
			if not best.is_empty():
				lines.append(best)
			lines.append(tr("%d buildings placed") % _game.placed().size())
			lines.append(tr("Island %d") % _game.run_seed)
			_shell.show_results("Island complete", "\n".join(lines))


## Why a placement was refused, in the player's language. The rules word a
## refusal in English; the one that names a building and a terrain is put
## together again here so that each part can be translated.
func _explain(outcome: Outcome, building_id: StringName) -> String:
	if outcome.code() == &"wrong_terrain" and _definitions.has_building(building_id):
		var building := tr(_definitions.building(building_id).display_name)
		var terrain := tr(String(outcome.details().get("terrain", "")))
		return tr("%s cannot stand on %s.") % [building, terrain]
	return tr(outcome.message())


## Text that is put together in code is put together again in a new language.
func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready() and _game != null:
		_refresh_hud()


func _refresh_hud() -> void:
	_hud.show_state(_game, _selected)
	_island.show_grid(_selected != &"")


func _clear_preview() -> void:
	_has_preview = false
	for child in _preview.get_children():
		child.queue_free()
	_hud.hide_preview()
	if _game != null:
		_refresh_hud()


func _refresh_preview() -> void:
	for child in _preview.get_children():
		child.queue_free()
	var definition := _definitions.building(_selected)
	var outcome := _game.preview(_selected, _preview_cell)
	var tint := _VALID_TINT if outcome.is_ok() else _BLOCKED_TINT
	var ghost := BuildingVisuals.build(definition, tint)
	var origin := IslandView.cell_position(_game.map, _preview_cell)
	ghost.position = origin
	_preview.add_child(ghost)
	_add_reach_ring(origin, definition.radius, tint)
	if outcome.is_failure():
		_feel.cue(SoundKit.ERROR, Haptics.Kind.LIGHT)
		_hud.show_blocked(_explain(outcome, _selected))
		return
	_feel.cue(SoundKit.TAP, Haptics.Kind.LIGHT)
	var result: Dictionary = outcome.value()
	for part: Dictionary in result["parts"]:
		var mark := _PLUS_MARK if part["points"] >= 0 else _MINUS_MARK
		var counted: int = part.get("count", 0)
		var cells: Array = part["cells"]
		for index in mini(counted, cells.size()):
			_add_cell_mark(cells[index], mark)
	_hud.show_preview(result)


## A flat ring showing how far the building looks for neighbours.
func _add_reach_ring(origin: Vector3, radius: int, color: Color) -> void:
	var mesh := TorusMesh.new()
	mesh.outer_radius = radius + 0.5
	mesh.inner_radius = radius + 0.38
	mesh.rings = 48
	mesh.ring_segments = 4
	var ring := MeshInstance3D.new()
	ring.mesh = mesh
	ring.material_override = LookMaterials.translucent(Color(color.r, color.g, color.b, 0.85))
	ring.position = Vector3(origin.x, 0.72, origin.z)
	ring.scale = Vector3(1.0, 0.15, 1.0)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_preview.add_child(ring)


## A coloured tile over a cell that adds to or takes from the score.
func _add_cell_mark(cell: Vector2i, color: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.7, 0.03, 0.7)
	var mark := MeshInstance3D.new()
	mark.mesh = mesh
	mark.material_override = LookMaterials.translucent(color)
	var top := IslandView.cell_height(_game.map, cell)
	mark.position = Vector3(cell.x + 0.5, maxf(top, 0.0) + 0.06, cell.y + 0.5)
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_preview.add_child(mark)


## The rectangle of cells that are not water.
func _land_bounds(map: IslandMap) -> Rect2:
	var low := Vector2(map.width, map.height)
	var high := Vector2.ZERO
	for y in map.height:
		for x in map.width:
			if map.terrain_at(Vector2i(x, y)) != IslandMap.Terrain.WATER:
				low = low.min(Vector2(x, y))
				high = high.max(Vector2(x + 1, y + 1))
	if high.x <= low.x or high.y <= low.y:
		return Rect2(0.0, 0.0, map.width, map.height)
	return Rect2(low, high - low)


## Autoplays until a pack is offered and leaves the choice on screen, for
## captures.
func debug_offer() -> void:
	_app.stop_saving()
	_app.settings.set_value(GameApp.TIPS, false)
	_feel.enabled = false
	start_run(2026)
	_shell.start_playing()
	_show_hud(true)
	while _game.phase == PlacementGame.Phase.PLACING:
		var best := _game.best_placement()
		if best.is_empty():
			break
		_selected = best["id"]
		_place(best["cell"])
	_clear_preview()
	_after_change()


## Autoplays, then moves the camera in close to the first buildings. Used for
## captures that show the models.
func debug_closeup(moves: int) -> void:
	debug_autoplay(moves)
	_clear_preview()
	var placed := _game.placed()
	if placed.is_empty():
		return
	var cell: Vector2i = placed[0]["cell"]
	_rig.state.look_at_ground(Vector2(cell.x + 0.5, cell.y + 0.5))
	_rig.state.set_angles(deg_to_rad(30.0), deg_to_rad(34.0))
	_rig.state.set_distance(7.5)
	_rig.snap()
