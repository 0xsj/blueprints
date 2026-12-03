extends Node3D
## The block topple scene. It owns input, the camera and the HUD, hands
## throws to the physics in ToppleWorld, and asks ToppleRound for every
## rule decision.

const DEFINITIONS_PATH := "res://data/topple.json"
## Raise this and add a migration to _app.saves when the saved data changes
## shape. A level is short and is not saved; the stars won are.
const SAVE_VERSION := 1
const PROGRESS_SLOT := &"progress"
## The camera is aimed for a screen this wide for its height, and shows as
## much to either side on a wider one, by seeing less above and below, down
## to the least here.
const _DESIGN_ASPECT := 16.0 / 9.0
const _DESIGN_FOV := 42.0
const _LEAST_FOV := 32.0
const _CAMERA_AT := Vector3(0.0, 3.9, 9.6)
const _CAMERA_LOOKS_AT := Vector3(0.0, 0.9, 0.0)
## A full pull of the thumb, as a share of the screen's height.
const _PULL := 0.36
## Seconds the table is looked at before a sheet says how the level went.
const _ENDING_SECONDS := 0.8
## The ball has to be moving this fast for a hit to be heard, and a hit is
## not heard again for this long.
const _HIT_SPEED := 2.0
const _HIT_GAP := 0.12
const _START_OVER := "Start again from the first level? The stars you have won will be lost."

var _definitions: ToppleDefinitions
var _round: ToppleRound
var _progress: LevelProgress
var _coach := UiCoach.new()
var _events_seen := 0
var _ending := -1.0
var _finished := false
var _dragging := false
var _drag_from := Vector2.ZERO
var _since_hit := 1.0

@onready var _camera: Camera3D = $Camera
@onready var _world: ToppleWorld = $World
@onready var _hud: ToppleHud = $Hud
@onready var _shell: AppShell = $Shell
@onready var _feel: Feel = $Feel
@onready var _lighting: LightingRig = $Lighting
@onready var _app: GameApp = $App


func _ready() -> void:
	_lighting.apply(LightingRig.DAY)
	_camera.position = _CAMERA_AT
	_camera.look_at(_CAMERA_LOOKS_AT)

	var loaded := ToppleDefinitions.load_file(DEFINITIONS_PATH)
	if loaded.is_failure():
		var problems: Array = loaded.details().get("problems", [])
		_shell.visible = false
		_hud.show_error("%s\n%s" % [loaded.message(), "\n".join(problems)])
		return
	_definitions = loaded.value()
	_progress = LevelProgress.create(_definitions.level_ids())
	_world.show_table(_definitions)
	_world.piece_fell.connect(_on_piece_fell)
	_world.came_to_rest.connect(_on_came_to_rest)
	_world.struck.connect(_on_struck)
	_hud.level_pressed.connect(start_level)
	_hud.next_pressed.connect(_on_next_pressed)
	_hud.again_pressed.connect(_on_again_pressed)
	_hud.levels_pressed.connect(_open_levels)
	_hud.pause_pressed.connect(func() -> void: _shell.pause())
	_hud.sheet_shown.connect(func(open: bool) -> void: _shell.pause_button_shown = not open)
	get_viewport().size_changed.connect(_fit_camera)
	_fit_camera()
	_define_tips()
	_app.setting_changed.connect(_on_setting_changed)
	_app.music = MusicKit.PLAYFUL
	_app.start(_shell, _feel, _lighting, SAVE_VERSION)
	_shell.new_game_requested.connect(_on_new_game_requested)
	_shell.continue_requested.connect(_on_continue_requested)
	_shell.menu_entered.connect(_on_menu_entered)

	_load_progress()
	# A level stands behind the menu, so there is always one to look at.
	_set_up(_progress.next_index())
	_on_menu_entered()


func _process(delta: float) -> void:
	# The shell pauses the tree outside play, so this only runs while playing.
	_since_hit += delta
	if _ending >= 0.0:
		_ending -= delta
		if _ending < 0.0:
			_finish()


func _unhandled_input(event: InputEvent) -> void:
	if not _can_aim():
		_dragging = false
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
		_dragging = true
		_drag_from = at
	elif _dragging and moved:
		var aimed := _aim_of(at)
		aim(aimed["turn"], aimed["power"] if aimed["thrown"] else -1.0)
	elif _dragging and released:
		_dragging = false
		var aimed := _aim_of(at)
		if aimed["thrown"]:
			throw_ball(aimed["turn"], aimed["power"])
		else:
			_world.hide_aim()


## Shows where a ball thrown with this aim would go. A power below 0 takes
## the dots away.
func aim(turn: float, power: float) -> void:
	if power < 0.0 or not _can_aim():
		_world.hide_aim()
		return
	_world.show_aim(ToppleAim.velocity(_definitions, turn, power))


## Throws a ball with this aim. Returns whether the round took it.
func throw_ball(turn: float, power: float) -> bool:
	if not _can_aim():
		return false
	var thrown := _round.throw(turn, power)
	if thrown.is_failure():
		_feel.cue(SoundKit.ERROR, Haptics.Kind.ERROR)
		return false
	_world.throw(thrown.value())
	_feel.cue(SoundKit.TAP, Haptics.Kind.LIGHT)
	_app.complete_tip(&"throw")
	_after_events()
	return true


## Starts the level at this place in the list, if it is open.
func start_level(index: int) -> void:
	if _definitions == null or not _progress.is_open(index):
		return
	_set_up(index)
	_hud.close_sheets()
	_show_hud(true)
	_app.track(GameApp.GAME_STARTED, {"level": String(_round.level["id"])})


## The first level as a new player sees it, tips and all, for captures.
func debug_fresh() -> void:
	_debug_start(0)
	_app.settings.set_value(GameApp.TIPS, true)


## The level at [param index], every level open, with a throw being
## aimed, for captures.
func debug_level(index: int) -> void:
	_debug_start(index)
	aim(0.1, 0.7)


## The level at [param index] a moment after the first throw that clears
## it, for captures of blocks in the air.
func debug_throw(index: int) -> void:
	_debug_start(index)
	var solution: Array = _round.level["solution"]
	var first: Vector2 = solution[0] if not solution.is_empty() else Vector2(0.0, 0.7)
	throw_ball(first.x, first.y)


## The list of levels with some of them cleared, for captures.
func debug_levels() -> void:
	_debug_start(0)
	_progress = LevelProgress.create(_definitions.level_ids())
	for index in mini(5, _definitions.levels.size()):
		_progress.record(_definitions.levels[index]["id"], 3 - index % 3)
	_open_levels()


## The first level won with one ball, for captures of the sheet.
func debug_won() -> void:
	_debug_start(0)
	_round.throw(0.0, 0.5)
	for index in _round.level["pieces"].size():
		_round.piece_fell(index)
	_round.came_to_rest()
	_after_events()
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


## Stands a level on the table and begins a round of it.
func _set_up(index: int) -> void:
	_round = ToppleRound.create(_definitions, index)
	_events_seen = 0
	_ending = -1.0
	_finished = false
	_dragging = false
	_world.build(_round.level)
	_hud.show_state(_round)


func _can_aim() -> bool:
	return (
		_round != null
		and _hud.visible
		and not _hud.sheet_open()
		and not _finished
		and _round.state == ToppleRound.State.AIMING
	)


func _aim_of(at: Vector2) -> Dictionary:
	var reach := get_viewport().get_visible_rect().size.y * _PULL
	return ToppleAim.from_drag(at - _drag_from, reach)


## Keeps as much of the table in the picture on a wide phone as on the
## screen the camera was aimed for.
func _fit_camera() -> void:
	var size := get_viewport().get_visible_rect().size
	if size.y <= 0.0:
		return
	var aspect := maxf(size.x / size.y, 0.1)
	var half_width := tan(deg_to_rad(_DESIGN_FOV) / 2.0) * _DESIGN_ASPECT
	var fitted := rad_to_deg(2.0 * atan(half_width / aspect))
	_camera.fov = clampf(fitted, _LEAST_FOV, _DESIGN_FOV)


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
		_world.still = value


func _on_menu_entered() -> void:
	_show_hud(false)
	_hud.close_sheets()
	_shell.set_continue_available(_progress.cleared() > 0, _START_OVER)
	if _round != null and (_round.balls_thrown() > 0 or _round.is_over()):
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
	_world.hide_aim()
	_hud.open_levels(_definitions.levels, _progress)


func _on_next_pressed() -> void:
	start_level(mini(_round.level_index + 1, _definitions.levels.size() - 1))


func _on_again_pressed() -> void:
	start_level(_round.level_index)


func _on_piece_fell(piece: int) -> void:
	if _round == null:
		return
	_round.piece_fell(piece)
	_after_events()


func _on_came_to_rest() -> void:
	if _round == null:
		return
	_round.came_to_rest()
	_after_events()


func _on_struck(speed: float) -> void:
	if speed < _HIT_SPEED or _since_hit < _HIT_GAP:
		return
	_since_hit = 0.0
	var hard := speed > 8.0
	_feel.cue(SoundKit.PLACE, Haptics.Kind.HEAVY if hard else Haptics.Kind.LIGHT)
	if hard:
		_feel.jolt(_camera, 0.12)


func _show_hud(shown: bool) -> void:
	_hud.visible = shown


## What a new player is told, in the order it is told.
func _define_tips() -> void:
	var tips := _app.tips
	tips.define(&"throw", "Drag down to pull back, aim to either side, and let go to throw.")
	tips.define(&"gold", "Knock every gold block off the table.")
	tips.define(&"keep", "Blue blocks have to stay on the table.")
	_hud.add_child(_coach)
	_app.attach_coach(_coach, _tip_target)


## Where on the screen a tip points, or null while it does not apply.
func _tip_target(id: StringName) -> Variant:
	if not _can_aim():
		return null
	match id:
		&"throw":
			return _hud.drag_spot()
		&"gold":
			return _hud.gold_spot()
		&"keep":
			if _definitions.count(_round.level, ToppleDefinitions.Role.KEEP) > 0:
				return _hud.drag_spot()
	return null


## Shows what the round has just noted, and ends the level when it is over.
func _after_events() -> void:
	for entry in _round.events.since(_events_seen):
		_react(entry)
	_events_seen = _round.events.total
	_hud.show_state(_round)
	if _round.is_over() and _ending < 0.0 and not _finished:
		_ending = 0.0 if _app.reduced_motion() else _ENDING_SECONDS


func _react(entry: Dictionary) -> void:
	match entry["kind"]:
		&"fell":
			if entry["role"] == ToppleDefinitions.Role.GOLD:
				_feel.cue(SoundKit.SELECT, Haptics.Kind.MEDIUM)
				_app.complete_tip(&"gold")
			elif entry["role"] == ToppleDefinitions.Role.KEEP:
				_feel.cue(SoundKit.ERROR, Haptics.Kind.ERROR)
				_app.complete_tip(&"keep")


## Says how the level went, once, and keeps the stars.
func _finish() -> void:
	if _finished or _round == null:
		return
	_finished = true
	_ending = -1.0
	var id: StringName = _round.level["id"]
	var won := _round.state == ToppleRound.State.WON
	_app.track(
		GameApp.GAME_FINISHED,
		{"level": String(id), "won": won, "stars": _round.stars(), "balls": _round.balls_thrown()}
	)
	if not won:
		_feel.cue(SoundKit.ERROR, Haptics.Kind.ERROR)
		var blue := _round.keeps_lost > 0
		_hud.open_end(
			"A blue block fell" if blue else "Out of balls",
			(
				tr("Blue blocks have to stay on the table.")
				if blue
				else tr("%d gold left on the table.") % _round.gold_left
			),
			0,
			false
		)
		return
	_feel.cue(SoundKit.FINISH, Haptics.Kind.SUCCESS)
	var lines := PackedStringArray([_balls_line(_round.balls_thrown())])
	if _progress.record(id, _round.stars()):
		_save_progress()
		if _round.stars() < LevelProgress.MOST_STARS:
			lines.append(tr("Three stars takes %s.") % _balls_text(_round.level["par"]))
	var last := _round.level_index >= _definitions.levels.size() - 1
	if last:
		lines.append(tr("That was the last level."))
	_hud.open_end("Level cleared", "\n".join(lines), _round.stars(), not last)


func _balls_line(thrown: int) -> String:
	return tr("Cleared with %s.") % _balls_text(thrown)


func _balls_text(count: int) -> String:
	return tr("1 ball") if count == 1 else tr("%d balls") % count


## Text that is put together in code is put together again in a new language.
func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready() and _round != null:
		_hud.show_state(_round)
