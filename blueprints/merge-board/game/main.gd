extends Node3D
## The merge board scene. It owns input, the camera, the clock and the
## HUD, and asks MergeGame for every rule decision.

const DEFINITIONS_PATH := "res://data/merge.json"
## Raise this and add a migration to _app.saves when the saved data changes
## shape.
const SAVE_VERSION := 1
const GAME_SLOT := &"game"
## What the best of is kept between games.
const BEST_LEVEL := &"level"
## The camera looks down on the board from this far above level, stands
## back far enough to see all of it, and looks a little to its right, so
## that the board sits left of the orders.
const _CAMERA_PITCH := 62.0
const _CAMERA_FOV := 38.0
const _ROOM_ACROSS := 0.56
const _ROOM_DOWN := 0.56
const _LOOK_RIGHT := 1.7
## A touch that moves further than this is a drag, not a tap.
const _TAP_SLACK := 14.0
const _NOWHERE := Vector2i(-1, -1)
const _DEBUG_SEED := 2026
const _START_OVER := "Start a new board? The one you have will be lost."

var _definitions: MergeDefinitions
var _game: MergeGame
var _coach := UiCoach.new()
var _events_seen := 0
var _selected := _NOWHERE
var _pressing := false
var _pressed_at := Vector2.ZERO
var _from := _NOWHERE
var _has_save := false
var _shown_wait := -1

@onready var _camera: Camera3D = $Camera
@onready var _view: MergeView = $Board
@onready var _hud: MergeHud = $Hud
@onready var _shell: AppShell = $Shell
@onready var _feel: Feel = $Feel
@onready var _lighting: LightingRig = $Lighting
@onready var _app: GameApp = $App


func _ready() -> void:
	_lighting.apply(LightingRig.DAY)
	_camera.fov = _CAMERA_FOV

	var loaded := MergeDefinitions.load_file(DEFINITIONS_PATH)
	if loaded.is_failure():
		var problems: Array = loaded.details().get("problems", [])
		_shell.visible = false
		_hud.show_error("%s\n%s" % [loaded.message(), "\n".join(problems)])
		return
	_definitions = loaded.value()
	_view.build(_definitions)
	_hud.spawn_pressed.connect(spawn)
	_hud.deliver_pressed.connect(deliver)
	_hud.sell_pressed.connect(sell)
	_hud.buy_energy_pressed.connect(buy_energy)
	get_viewport().size_changed.connect(_fit_camera)
	_fit_camera()
	_define_tips()
	_app.bests.define(BEST_LEVEL, "Highest level")
	_app.setting_changed.connect(_on_setting_changed)
	_app.music = MusicKit.CALM
	_app.start(_shell, _feel, _lighting, SAVE_VERSION)
	_shell.new_game_requested.connect(_on_new_game_requested)
	_shell.continue_requested.connect(_on_continue_requested)
	_shell.menu_entered.connect(_on_menu_entered)
	_shell.paused.connect(_save)

	# The saved board, or a new one, lies behind the menu.
	if not _load():
		_use(MergeGame.create(_definitions, _app.new_seed(-1)))
	_on_menu_entered()


func _process(delta: float) -> void:
	# The shell pauses the tree outside play, so this only runs while playing.
	if not _playing():
		return
	_game.pass_time(delta)
	# The words change once a second, or when a point of energy arrives.
	var wait := ceili(_game.energy_wait()) + _game.energy * 1000
	if wait != _shown_wait:
		var arrived := _shown_wait >= 0 and wait / 1000 != _shown_wait / 1000
		_shown_wait = wait
		if arrived:
			_hud.show_state(_game)
		else:
			_hud.show_energy(_game)


func _unhandled_input(event: InputEvent) -> void:
	if not _playing():
		_pressing = false
		return
	var at := Vector2.ZERO
	var pressed := false
	var released := false
	var moved := false
	if event is InputEventScreenTouch and event.index == 0:
		at = event.position
		pressed = event.pressed
		released = not event.pressed
	elif event is InputEventScreenDrag and event.index == 0:
		at = event.position
		moved = true
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		at = event.position
		pressed = event.pressed
		released = not event.pressed
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		at = event.position
		moved = true
	if pressed:
		_pressing = true
		_pressed_at = at
		_from = _view.square_at(_camera, at)
	elif moved and _pressing:
		if not _view.is_lifting() and at.distance_to(_pressed_at) > _TAP_SLACK:
			_view.lift(_from)
		_view.carry(MergeView.point_at(_camera, at))
	elif released and _pressing:
		_pressing = false
		if _view.is_lifting():
			move(_from, _view.square_at(_camera, at))
		else:
			choose(_from)


## Takes a new thing from a chain's crate. Returns whether the game gave
## one.
func spawn(chain_id: StringName) -> bool:
	if not _playing():
		return false
	var spawned := _game.spawn(chain_id)
	if spawned.is_failure():
		_feel.cue(SoundKit.ERROR, Haptics.Kind.LIGHT)
		return false
	_feel.cue(SoundKit.TAP, Haptics.Kind.LIGHT)
	_app.complete_tip(&"crate")
	_after()
	return true


## Moves the thing on one square to another, as dragging it does. A move
## the game refuses puts it back.
func move(from: Vector2i, to: Vector2i) -> bool:
	if not _playing():
		return false
	var done := _game.move(from, to)
	if done.is_ok():
		_selected = to
		if done.value() == &"merged":
			_app.complete_tip(&"merge")
	_after()
	return done.is_ok()


## Chooses a square, as a tap on it does: a thing there is named with
## what it sells for.
func choose(at: Vector2i) -> void:
	if not _playing():
		return
	_selected = at if not _game.item_at(at).is_empty() else _NOWHERE
	_show_chosen()


## Sells the thing on the square chosen.
func sell() -> bool:
	if not _playing() or _game.sell(_selected).is_failure():
		return false
	_feel.cue(SoundKit.TAP, Haptics.Kind.LIGHT)
	_selected = _NOWHERE
	_after()
	return true


## Hands over what the order at this place wants.
func deliver(order_index: int) -> bool:
	if not _playing() or _game.deliver(order_index).is_failure():
		_feel.cue(SoundKit.ERROR, Haptics.Kind.LIGHT)
		return false
	_app.complete_tip(&"order")
	if _game.item_at(_selected).is_empty():
		_selected = _NOWHERE
	_after()
	return true


## Buys energy with coins.
func buy_energy() -> bool:
	if not _playing() or _game.buy_energy().is_failure():
		return false
	_feel.cue(SoundKit.SELECT, Haptics.Kind.LIGHT)
	_after()
	return true


## A new board as a new player first sees it, tips and all, for captures.
func debug_fresh() -> void:
	_debug_start()
	_app.settings.set_value(GameApp.TIPS, true)


## A board the pilot has played for [param minutes] of the game's time,
## with a thing chosen, for captures.
func debug_played(minutes: int) -> void:
	_debug_start()
	MergePilot.new().play(_game, minutes * 60.0)
	# Something left on the board to look at.
	for more in 12:
		_game.energy = maxi(_game.energy, 1)
		_game.spawn(_definitions.chain_ids[more % _definitions.chain_ids.size()])
	_events_seen = _game.events.total
	_after()
	for index in _game.cells.size():
		if not _game.cells[index].is_empty():
			choose(Vector2i(index % _definitions.columns, index / _definitions.columns))
			break


func _debug_start() -> void:
	_app.stop_saving()
	_app.settings.set_value(GameApp.TIPS, false)
	_feel.enabled = false
	_use(MergeGame.create(_definitions, _DEBUG_SEED))
	_shell.start_playing()
	_show_hud(true)


## Takes a game as the one being played, and shows it.
func _use(game: MergeGame) -> void:
	_game = game
	_events_seen = _game.events.total
	_selected = _NOWHERE
	_pressing = false
	_shown_wait = -1
	_view.refresh(_game)
	_view.mark(_NOWHERE)
	_hud.hide_chosen()
	_hud.show_state(_game)


func _playing() -> bool:
	return _game != null and _hud.visible


func _show_chosen() -> void:
	if _selected == _NOWHERE or _game.item_at(_selected).is_empty():
		_selected = _NOWHERE
		_view.mark(_NOWHERE)
		_hud.hide_chosen()
		return
	_view.mark(_selected)
	_hud.show_chosen(_game, _selected)


## Stands the camera back far enough to see the whole board, left of the
## orders, whatever the shape of the screen.
func _fit_camera() -> void:
	var size := get_viewport().get_visible_rect().size
	if size.y <= 0.0 or _definitions == null:
		return
	var aspect := maxf(size.x / size.y, 0.1)
	var half_down := tan(deg_to_rad(_CAMERA_FOV) / 2.0)
	var pitch := deg_to_rad(_CAMERA_PITCH)
	var across := (_definitions.columns + 1.0) / (2.0 * half_down * aspect * _ROOM_ACROSS)
	var down := (_definitions.rows + 1.5) * sin(pitch) / (2.0 * half_down * _ROOM_DOWN)
	var distance := maxf(across, down)
	var looks_at := Vector3(_LOOK_RIGHT * distance / 12.0, 0.0, 0.1)
	_camera.position = looks_at + Vector3(0.0, sin(pitch), cos(pitch)) * distance
	_camera.look_at(looks_at)


## Shows what the game has just noted, and saves it.
func _after() -> void:
	for entry in _game.events.since(_events_seen):
		_react(entry)
	_events_seen = _game.events.total
	_view.refresh(_game)
	_hud.show_state(_game)
	_show_chosen()
	_save()


func _react(entry: Dictionary) -> void:
	match entry["kind"]:
		&"merged":
			var colour: Color = _definitions.chain(entry["chain"])["color"]
			_view.burst(entry["at"], colour)
			_feel.cue(SoundKit.PLACE, Haptics.Kind.MEDIUM, 1.0 + int(entry["tier"]) * 0.05)
		&"delivered":
			_feel.cue(SoundKit.SUCCESS, Haptics.Kind.SUCCESS)
			_app.track(&"order_delivered", {"coins": entry["coins"]})
		&"level_up":
			_feel.cue(SoundKit.LEVEL_UP, Haptics.Kind.SUCCESS)
			_app.record(BEST_LEVEL, entry["level"])
			_app.track(&"level_up", {"level": entry["level"]})


## Saves the game with the time it was saved at, so that the time away
## can be made up when it is read back.
func _save() -> void:
	if _game == null:
		return
	var saved := _game.to_dictionary()
	saved["saved_at"] = Time.get_unix_time_from_system()
	var outcome := _app.write_game(GAME_SLOT, saved)
	_has_save = _has_save or outcome.is_ok()
	if outcome.is_failure() and outcome.code() != &"saving_off":
		push_warning("Game not saved (%s): %s" % [outcome.code(), outcome.message()])


## Reads the saved game and lets the time since it was saved go by.
## Returns false when there is none. A save that cannot be read or no
## longer fits the game is left on disk and reported.
func _load() -> bool:
	var loaded := _app.read_game(GAME_SLOT)
	if loaded.code() == &"save_missing":
		return false
	var restored := loaded
	if loaded.is_ok():
		restored = MergeGame.restore(_definitions, loaded.value())
	if restored.is_failure():
		push_warning("Game not loaded (%s): %s" % [restored.code(), restored.message()])
		return false
	_has_save = true
	_use(restored.value())
	_game.pass_time(away_seconds(loaded.value().get("saved_at"), Time.get_unix_time_from_system()))
	_hud.show_state(_game)
	return true


## How long the player was away, from the time a game was saved at and
## the time now: nothing for a time that is not one, or one in the
## future, as a clock set back would give.
static func away_seconds(saved_at: Variant, now: float) -> float:
	if not (saved_at is float or saved_at is int) or not is_finite(saved_at):
		return 0.0
	return clampf(now - float(saved_at), 0.0, MergeGame.MOST_AWAY)


## Sound, vibration and graphics are handled by the app; this is what only
## this game knows how to do.
func _on_setting_changed(key: StringName, value: Variant) -> void:
	if key == Feel.REDUCED_MOTION:
		_view.still = value


func _on_menu_entered() -> void:
	_show_hud(false)
	_save()
	_shell.set_continue_available(_has_save, _START_OVER)


func _on_new_game_requested() -> void:
	_use(MergeGame.create(_definitions, _app.new_seed(-1)))
	_show_hud(true)
	_save()
	_app.track(GameApp.GAME_STARTED)


func _on_continue_requested() -> void:
	_show_hud(true)
	_hud.show_state(_game)


func _show_hud(shown: bool) -> void:
	_hud.visible = shown


## What a new player is told, in the order it is told.
func _define_tips() -> void:
	var tips := _app.tips
	tips.define(&"crate", "Tap a crate to take something from it. Each one costs energy.")
	tips.define(&"merge", "Drag a thing onto another just like it to make the next one up.")
	tips.define(&"order", "Make what an order asks for, then hand it over for coins.")
	_hud.add_child(_coach)
	_app.attach_coach(_coach, _tip_target)


## Where on the screen a tip points, or null while it does not apply.
func _tip_target(id: StringName) -> Variant:
	if not _playing():
		return null
	match id:
		&"crate":
			return _hud.crate_spot()
		&"merge":
			var pair := MergePilot.new().find_merge(_game)
			if pair.is_empty() or not _camera.is_inside_tree():
				return null
			return _camera.unproject_position(_view.spot(pair[0]))
		&"order":
			return _hud.order_spot()
	return null


## Text that is put together in code is put together again in a new language.
func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready() and _game != null:
		_hud.show_state(_game)
		_show_chosen()
