extends Node3D
## The tower defence scene. It owns input, the camera and the HUD, steps
## the game in time with the clock, and asks DefenceGame for every rule
## decision.

const DEFINITIONS_PATH := "res://data/defence.json"
## Raise this and add a migration to _app.saves when the saved data changes
## shape. A level in progress is not saved; the stars won are.
const SAVE_VERSION := 1
const PROGRESS_SLOT := &"progress"
## The camera looks down on the map from this far above level, and stands
## back far enough to see all of it with room for the panels.
const _CAMERA_PITCH := 60.0
const _CAMERA_FOV := 38.0
const _ROOM_ACROSS := 0.9
const _ROOM_DOWN := 0.66
const _FAST := 2.0
## A touch that moves further than this is a drag, not a tap.
const _TAP_SLACK := 18.0
## Seconds the map is looked at before a sheet says how the level went.
const _ENDING_SECONDS := 0.9
## A stopped enemy is not heard again for this long.
const _KILL_GAP := 0.12
const _NOWHERE := Vector2i(-1, -1)
const _DEBUG_SECONDS := 45
const _START_OVER := "Start again from the first level? The stars you have won will be lost."

var _definitions: DefenceDefinitions
var _game: DefenceGame
var _progress: LevelProgress
var _clock := SimClock.new(DefenceGame.TICKS_PER_SECOND)
var _coach := UiCoach.new()
var _events_seen := 0
var _ending := -1.0
var _finished := false
var _selected := _NOWHERE
var _pressed_at := Vector2.ZERO
var _pressing := false
var _since_kill := 1.0
## While set, this plays the level in place of the player, for captures.
var _pilot: DefencePilot

@onready var _camera: Camera3D = $Camera
@onready var _view: DefenceView = $Map
@onready var _hud: DefenceHud = $Hud
@onready var _shell: AppShell = $Shell
@onready var _feel: Feel = $Feel
@onready var _lighting: LightingRig = $Lighting
@onready var _app: GameApp = $App


func _ready() -> void:
	_lighting.apply(LightingRig.DAY)
	_camera.fov = _CAMERA_FOV

	var loaded := DefenceDefinitions.load_file(DEFINITIONS_PATH)
	if loaded.is_failure():
		var problems: Array = loaded.details().get("problems", [])
		_shell.visible = false
		_hud.show_error("%s\n%s" % [loaded.message(), "\n".join(problems)])
		return
	_definitions = loaded.value()
	_progress = LevelProgress.create(_definitions.level_ids())
	_hud.show_towers(_definitions)
	_hud.start_pressed.connect(start_wave)
	_hud.fast_pressed.connect(_on_fast_pressed)
	_hud.build_pressed.connect(build)
	_hud.upgrade_pressed.connect(upgrade)
	_hud.sell_pressed.connect(sell)
	_hud.level_pressed.connect(start_level)
	_hud.next_pressed.connect(_on_next_pressed)
	_hud.again_pressed.connect(_on_again_pressed)
	_hud.levels_pressed.connect(_open_levels)
	_hud.pause_pressed.connect(func() -> void: _shell.pause())
	_hud.sheet_shown.connect(func(open: bool) -> void: _shell.pause_button_shown = not open)
	get_viewport().size_changed.connect(_fit_camera)
	_define_tips()
	_app.setting_changed.connect(_on_setting_changed)
	_app.music = MusicKit.TENSE
	_app.start(_shell, _feel, _lighting, SAVE_VERSION)
	_shell.new_game_requested.connect(_on_new_game_requested)
	_shell.continue_requested.connect(_on_continue_requested)
	_shell.menu_entered.connect(_on_menu_entered)

	_load_progress()
	# A map lies behind the menu, so there is always one to look at.
	_set_up(_progress.next_index())
	_on_menu_entered()


func _process(delta: float) -> void:
	# The shell pauses the tree outside play, so this only runs while playing.
	_since_kill += delta
	if _ending >= 0.0:
		_ending -= delta
		if _ending < 0.0:
			_finish()
		return
	if not _can_play():
		return
	var steps := _clock.advance(delta)
	for step in steps:
		if _pilot != null:
			_pilot.play_tick(_game)
		else:
			_game.step()
	if steps > 0:
		_after_steps()


func _unhandled_input(event: InputEvent) -> void:
	if not _can_play() or _pilot != null:
		_pressing = false
		return
	var at := Vector2.ZERO
	var pressed := false
	var released := false
	if event is InputEventScreenTouch and event.index == 0:
		at = event.position
		pressed = event.pressed
		released = not event.pressed
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		at = event.position
		pressed = event.pressed
		released = not event.pressed
	if pressed:
		_pressing = true
		_pressed_at = at
	elif released and _pressing:
		_pressing = false
		if at.distance_to(_pressed_at) <= _TAP_SLACK:
			choose(_view.square_at(_camera, at))


## Chooses a square of the map, as a tap on it does: a tower there is
## shown with what can be done to it, free ground offers the towers, and
## anything else chooses nothing.
func choose(at: Vector2i) -> void:
	if not _can_play():
		return
	if not _game.tower_at(at).is_empty():
		_selected = at
		_app.complete_tip(&"tower")
	elif _game.can_build(at):
		_selected = at
		_app.complete_tip(&"place")
	else:
		_selected = _NOWHERE
	_show_choice()


## Builds a tower of this kind on the square chosen. Returns whether the
## game took it.
func build(kind: StringName) -> bool:
	if not _can_play() or _selected == _NOWHERE:
		return false
	var built := _game.build(_selected, kind)
	if built.is_failure():
		_feel.cue(SoundKit.ERROR, Haptics.Kind.ERROR)
		return false
	_feel.cue(SoundKit.PLACE, Haptics.Kind.MEDIUM)
	_app.complete_tip(&"build")
	_after_steps()
	return true


## Raises the tower on the square chosen a level.
func upgrade() -> bool:
	if not _can_play() or _selected == _NOWHERE or _game.upgrade(_selected).is_failure():
		_feel.cue(SoundKit.ERROR, Haptics.Kind.ERROR)
		return false
	_feel.cue(SoundKit.LEVEL_UP, Haptics.Kind.MEDIUM)
	_after_steps()
	return true


## Sells the tower on the square chosen.
func sell() -> bool:
	if not _can_play() or _selected == _NOWHERE or _game.sell(_selected).is_failure():
		return false
	_feel.cue(SoundKit.TAP, Haptics.Kind.LIGHT)
	_after_steps()
	return true


## Sends the next wave. Returns whether there was one to send.
func start_wave() -> bool:
	if not _can_play() or _game.start_wave().is_failure():
		return false
	_feel.cue(SoundKit.SELECT, Haptics.Kind.LIGHT)
	_app.complete_tip(&"wave")
	_after_steps()
	return true


## Starts the level at this place in the list, if it is open.
func start_level(index: int) -> void:
	if _definitions == null or not _progress.is_open(index):
		return
	_set_up(index)
	_hud.close_sheets()
	_show_hud(true)
	_app.track(GameApp.GAME_STARTED, {"level": String(_game.level["id"])})


## The first level as a new player sees it, tips and all, for captures.
func debug_fresh() -> void:
	_debug_start(0)
	_app.settings.set_value(GameApp.TIPS, true)


## The level at [param index] with a square chosen and the towers on
## offer, for captures.
func debug_build(index: int) -> void:
	_debug_start(index)
	var pilot := DefencePilot.new()
	pilot.spend(_game)
	_after_steps()
	choose(_free_square())


## The level at [param index] three quarters of a minute into the pilot
## playing it, which goes on playing, for captures.
func debug_level(index: int) -> void:
	_debug_start(index)
	_pilot = DefencePilot.new()
	_pilot.play(_game, DefenceGame.TICKS_PER_SECOND * _DEBUG_SECONDS)
	_after_steps()
	if not _game.tower_squares().is_empty():
		_selected = _game.tower_squares()[0]
		_show_choice()


## The list of levels with some of them cleared, for captures.
func debug_levels() -> void:
	_debug_start(0)
	_progress = LevelProgress.create(_definitions.level_ids())
	for index in mini(3, _definitions.levels.size()):
		_progress.record(_definitions.levels[index]["id"], 3 - index % 3)
	_open_levels()


## The level at [param index] held by the pilot, for captures of the sheet.
func debug_won(index: int) -> void:
	_debug_start(index)
	DefencePilot.new().play(_game, DefenceGame.TICKS_PER_SECOND * 900)
	_after_steps()
	_finish()


## The first level lost by building nothing, for captures of the sheet.
func debug_lost() -> void:
	_debug_start(0)
	var idle := DefencePilot.new()
	idle.builds = false
	idle.play(_game, DefenceGame.TICKS_PER_SECOND * 900)
	_after_steps()
	_finish()


func _debug_start(index: int) -> void:
	_app.stop_saving()
	_app.settings.set_value(GameApp.TIPS, false)
	_feel.enabled = false
	_progress = LevelProgress.create(_definitions.level_ids())
	for level: Dictionary in _definitions.levels:
		_progress.record(level["id"], 1)
	_shell.start_playing()
	start_level(clampi(index, 0, _definitions.levels.size() - 1))


## Lays a level's map and begins a game of it.
func _set_up(index: int) -> void:
	_game = DefenceGame.create(_definitions, index)
	_events_seen = 0
	_ending = -1.0
	_finished = false
	_selected = _NOWHERE
	_pilot = null
	_pressing = false
	_clock = SimClock.new(DefenceGame.TICKS_PER_SECOND)
	_view.build(_game)
	_fit_camera()
	_hud.hide_choice()
	_hud.show_state(_game, false)


func _can_play() -> bool:
	return (
		_game != null
		and _hud.visible
		and not _hud.sheet_open()
		and not _finished
		and not _game.is_over()
	)


## Shows what goes with the square chosen: nothing, the towers on offer
## with the reach of the cheapest, or the tower there with its own.
func _show_choice() -> void:
	if _selected == _NOWHERE or _game == null:
		_view.clear_selection()
		_hud.hide_choice()
		return
	if _game.tower_at(_selected).is_empty():
		var first: Dictionary = _definitions.tower(_definitions.tower_ids[0])["levels"][0]
		_view.select(_selected, first["range"])
		_hud.show_build()
	else:
		_view.select(_selected, _game.tower_stats(_selected)["range"])
		_hud.show_tower(_game, _selected)


## A square a tower could go on, beside the path near where it begins.
func _free_square() -> Vector2i:
	var path: Array[Vector2i] = _game.level["path"]
	for index in range(mini(3, path.size() - 1), path.size()):
		for step: Vector2i in [Vector2i.DOWN, Vector2i.UP, Vector2i.RIGHT, Vector2i.LEFT]:
			if _game.can_build(path[index] + step):
				return path[index] + step
	return _NOWHERE


## Stands the camera back far enough to see the whole map, whatever its
## size and whatever the shape of the screen.
func _fit_camera() -> void:
	var size := get_viewport().get_visible_rect().size
	if size.y <= 0.0 or _game == null:
		return
	var aspect := maxf(size.x / size.y, 0.1)
	var map := Vector2(_view.map_size())
	var half_down := tan(deg_to_rad(_CAMERA_FOV) / 2.0)
	var pitch := deg_to_rad(_CAMERA_PITCH)
	var across := (map.x + 0.5) / (2.0 * half_down * aspect * _ROOM_ACROSS)
	var down := (map.y + 1.5) * sin(pitch) / (2.0 * half_down * _ROOM_DOWN)
	var distance := maxf(across, down)
	var looks_at := Vector3(0.0, 0.0, 0.7)
	_camera.position = looks_at + Vector3(0.0, sin(pitch), cos(pitch)) * distance
	_camera.look_at(looks_at)


## Reads the stars the player has won. A save that cannot be read or no
## longer fits the game is left on disk and reported.
func _load_progress() -> void:
	var loaded := _app.read_game(PROGRESS_SLOT)
	if loaded.code() == &"save_missing":
		return
	var restored := loaded
	if loaded.is_ok():
		restored = LevelProgress.restore(_definitions.level_ids(), loaded.value())
	if restored.is_failure():
		push_warning("Progress not loaded (%s): %s" % [restored.code(), restored.message()])
		return
	_progress = restored.value()


func _save_progress() -> void:
	var outcome := _app.write_game(PROGRESS_SLOT, _progress.to_dictionary())
	if outcome.is_failure():
		push_warning("Progress not saved (%s): %s" % [outcome.code(), outcome.message()])


## Sound, vibration and graphics are handled by the app; this is what only
## this game knows how to do.
func _on_setting_changed(key: StringName, value: Variant) -> void:
	if key == Feel.REDUCED_MOTION:
		_view.still = value


func _on_menu_entered() -> void:
	_show_hud(false)
	_hud.close_sheets()
	_shell.set_continue_available(_progress.cleared() > 0, _START_OVER)
	if _game != null and (_game.tick > 0 or not _game.tower_squares().is_empty()):
		_set_up(_progress.next_index())


## A new game forgets the stars won and begins at the list of levels.
func _on_new_game_requested() -> void:
	_progress = LevelProgress.create(_definitions.level_ids())
	_save_progress()
	_show_hud(true)
	_open_levels()


func _on_continue_requested() -> void:
	_show_hud(true)
	_open_levels()


func _open_levels() -> void:
	_hud.open_levels(_definitions.levels, _progress)


func _on_next_pressed() -> void:
	start_level(mini(_game.level_index + 1, _definitions.levels.size() - 1))


func _on_again_pressed() -> void:
	start_level(_game.level_index)


func _on_fast_pressed() -> void:
	_clock.speed = 1.0 if _clock.speed > 1.0 else _FAST
	_feel.cue(SoundKit.TAP, Haptics.Kind.LIGHT)
	_hud.show_state(_game, _clock.speed > 1.0)


func _show_hud(shown: bool) -> void:
	_hud.visible = shown


## What a new player is told, in the order it is told.
func _define_tips() -> void:
	var tips := _app.tips
	tips.define(&"place", "Tap the grass beside the path to choose where a tower goes.")
	tips.define(&"build", "Pick a tower to build there.")
	tips.define(&"wave", "Press Start wave when you are ready.")
	tips.define(&"tower", "Tap a tower to upgrade it or sell it.")
	_hud.add_child(_coach)
	_app.attach_coach(_coach, _tip_target)


## Where on the screen a tip points, or null while it does not apply.
func _tip_target(id: StringName) -> Variant:
	if not _can_play() or _pilot != null:
		return null
	match id:
		&"place":
			var free := _free_square()
			if free == _NOWHERE or not _is_seen():
				return null
			return _camera.unproject_position(_view.spot(Vector2(free)))
		&"build":
			return _hud.build_spot()
		&"wave":
			var ready := not _game.tower_squares().is_empty() and not _game.wave_running()
			return _hud.start_spot() if ready else null
		&"tower":
			if _game.tower_squares().is_empty() or _game.waves_sent < 1 or not _is_seen():
				return null
			if _game.wave_running():
				return null
			return _camera.unproject_position(_view.spot(Vector2(_game.tower_squares()[0])))
	return null


## Whether the camera can say where things are on the screen, which it
## cannot outside the tree.
func _is_seen() -> bool:
	return _camera.is_inside_tree()


## Shows what the game has just noted, and ends the level when it is over.
func _after_steps() -> void:
	var towers_changed := false
	for entry in _game.events.since(_events_seen):
		towers_changed = _react(entry) or towers_changed
	_events_seen = _game.events.total
	if towers_changed:
		_view.show_towers(_game)
	_view.refresh(_game)
	_hud.show_state(_game, _clock.speed > 1.0)
	_show_choice()
	if _game.is_over() and _ending < 0.0 and not _finished:
		_ending = 0.0 if _app.reduced_motion() else _ENDING_SECONDS


## Reacts to one thing the game noted. Returns true when the towers drawn
## have to be drawn again.
func _react(entry: Dictionary) -> bool:
	match entry["kind"]:
		&"built", &"upgraded":
			return true
		&"sold":
			if entry["at"] == _selected:
				_selected = _NOWHERE
			return true
		&"shot":
			_view.show_shot(entry, _definitions.tower(entry["tower"])["color"])
		&"killed":
			_view.burst(entry["at"], DefenceFigures.GOLD, 0.25)
			if _since_kill >= _KILL_GAP:
				_since_kill = 0.0
				_feel.cue(SoundKit.TAP)
		&"leaked":
			_feel.cue(SoundKit.ERROR, Haptics.Kind.ERROR)
			_feel.jolt(_camera, 0.15)
		&"wave_cleared":
			_feel.cue(SoundKit.SUCCESS, Haptics.Kind.SUCCESS)
	return false


## Says how the level went, once, and keeps the stars.
func _finish() -> void:
	if _finished or _game == null:
		return
	_finished = true
	_ending = -1.0
	_selected = _NOWHERE
	_show_choice()
	var id: StringName = _game.level["id"]
	(
		_app
		. track(
			GameApp.GAME_FINISHED,
			{
				"level": String(id),
				"won": _game.is_won,
				"stars": _game.stars(),
				"lives": _game.lives,
				"wave": _game.waves_sent,
			}
		)
	)
	if not _game.is_won:
		_feel.cue(SoundKit.ERROR, Haptics.Kind.ERROR)
		var fell := tr("It fell to wave %d of %d.") % [_game.waves_sent, _game.wave_count()]
		_hud.open_end("The keep fell", fell, 0, false)
		return
	_feel.cue(SoundKit.FINISH, Haptics.Kind.SUCCESS)
	var lines := PackedStringArray(
		[tr("%d of %d lives left.") % [_game.lives, int(_game.level["lives"])]]
	)
	if _progress.record(id, _game.stars()):
		_save_progress()
	var last := _game.level_index >= _definitions.levels.size() - 1
	if last:
		lines.append(tr("That was the last level."))
	_hud.open_end("Level held", "\n".join(lines), _game.stars(), not last)


## Text that is put together in code is put together again in a new language.
func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready() and _game != null:
		_hud.show_state(_game, _clock.speed > 1.0)
		_show_choice()
