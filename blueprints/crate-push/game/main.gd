extends Node3D
## The crate push scene. It owns input, the camera and the HUD, and asks
## PushBoard for every rule decision.

const DEFINITIONS_PATH := "res://data/push.json"
## Raise this and add a migration to _app.saves when the saved data changes
## shape. A level is short and is not saved; the stars won are.
const SAVE_VERSION := 1
const PROGRESS_SLOT := &"progress"
## The camera looks down on the board from this far above level, and
## stands back far enough to see all of it with room to spare for the
## panels at the corners.
const _CAMERA_PITCH := 58.0
const _CAMERA_FOV := 38.0
const _ROOM_ACROSS := 0.74
const _ROOM_DOWN := 0.74
const _LEAST_DISTANCE := 7.0
## Seconds the board is looked at before a sheet says how the level went.
const _ENDING_SECONDS := 0.7
const _DEBUG_SHARE := 0.6
const _START_OVER := "Start again from the first level? The stars you have won will be lost."

var _definitions: PushDefinitions
var _board: PushBoard
var _progress: LevelProgress
var _swipes := SwipeReader.new()
var _coach := UiCoach.new()
var _events_seen := 0
var _ending := -1.0
var _finished := false

@onready var _camera: Camera3D = $Camera
@onready var _view: PushView = $Board
@onready var _hud: PushHud = $Hud
@onready var _shell: AppShell = $Shell
@onready var _feel: Feel = $Feel
@onready var _lighting: LightingRig = $Lighting
@onready var _app: GameApp = $App


func _ready() -> void:
	_lighting.apply(LightingRig.DAY)
	_camera.fov = _CAMERA_FOV

	var loaded := PushDefinitions.load_file(DEFINITIONS_PATH)
	if loaded.is_failure():
		var problems: Array = loaded.details().get("problems", [])
		_shell.visible = false
		_hud.show_error("%s\n%s" % [loaded.message(), "\n".join(problems)])
		return
	_definitions = loaded.value()
	_progress = LevelProgress.create(_definitions.level_ids())
	_hud.step_pressed.connect(step)
	_hud.undo_pressed.connect(undo)
	_hud.level_pressed.connect(start_level)
	_hud.next_pressed.connect(_on_next_pressed)
	_hud.again_pressed.connect(_on_again_pressed)
	_hud.levels_pressed.connect(_open_levels)
	_hud.pause_pressed.connect(func() -> void: _shell.pause())
	_hud.sheet_shown.connect(func(open: bool) -> void: _shell.pause_button_shown = not open)
	get_viewport().size_changed.connect(_fit_camera)
	_define_tips()
	_app.setting_changed.connect(_on_setting_changed)
	_app.music = MusicKit.CALM
	_app.start(_shell, _feel, _lighting, SAVE_VERSION)
	_shell.new_game_requested.connect(_on_new_game_requested)
	_shell.continue_requested.connect(_on_continue_requested)
	_shell.menu_entered.connect(_on_menu_entered)

	_load_progress()
	# A level lies behind the menu, so there is always one to look at.
	_set_up(_progress.next_index())
	_on_menu_entered()


func _process(delta: float) -> void:
	# The shell pauses the tree outside play, so this only runs while playing.
	if _ending >= 0.0:
		_ending -= delta
		if _ending < 0.0:
			_finish()


func _unhandled_input(event: InputEvent) -> void:
	if not _can_move():
		return
	var swipe := SwipeReader.NONE
	if event is InputEventScreenTouch:
		if event.pressed:
			_swipes.pressed(event.position)
		else:
			swipe = _swipes.released(event.position)
	elif event is InputEventScreenDrag:
		swipe = _swipes.moved(event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_swipes.pressed(event.position)
		else:
			swipe = _swipes.released(event.position)
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		swipe = _swipes.moved(event.position)
	elif event.is_action_pressed(&"ui_left", true):
		swipe = SwipeReader.LEFT
	elif event.is_action_pressed(&"ui_right", true):
		swipe = SwipeReader.RIGHT
	elif event.is_action_pressed(&"ui_up", true):
		swipe = SwipeReader.UP
	elif event.is_action_pressed(&"ui_down", true):
		swipe = SwipeReader.DOWN
	if swipe != SwipeReader.NONE:
		step(swipe)


## Steps the player one square: a swipe, an arrow button or an arrow key.
## Returns whether the board took it.
func step(direction: Vector2i) -> bool:
	if not _can_move():
		return false
	var moved := _board.move(direction)
	if moved.is_failure():
		_feel.cue(SoundKit.ERROR, Haptics.Kind.LIGHT)
		return false
	_app.complete_tip(&"move")
	_after_events()
	return true


## Takes back the last move. Returns whether there was one.
func undo() -> bool:
	if not _can_move() or _board.undo().is_failure():
		return false
	_feel.cue(SoundKit.TAP, Haptics.Kind.LIGHT)
	_app.complete_tip(&"undo")
	_events_seen = _board.events.total
	_view.refresh(_board)
	_hud.show_state(_board)
	return true


## Starts the level at this place in the list, if it is open.
func start_level(index: int) -> void:
	if _definitions == null or not _progress.is_open(index):
		return
	_set_up(index)
	_hud.close_sheets()
	_show_hud(true)
	_app.track(GameApp.GAME_STARTED, {"level": String(_board.level["id"])})


## The first level as a new player sees it, tips and all, for captures.
func debug_fresh() -> void:
	_debug_start(0)
	_app.settings.set_value(GameApp.TIPS, true)


## The level at [param index], every level open, part of the way through
## its solution, for captures.
func debug_level(index: int) -> void:
	_debug_start(index)
	var solution: String = _board.level["solution"]
	PushSolver.play(_board, solution.left(int(solution.length() * _DEBUG_SHARE)))
	_events_seen = _board.events.total
	_view.refresh(_board)
	_hud.show_state(_board)


## The list of levels with some of them cleared, for captures.
func debug_levels() -> void:
	_debug_start(0)
	_progress = LevelProgress.create(_definitions.level_ids())
	for index in mini(5, _definitions.levels.size()):
		_progress.record(_definitions.levels[index]["id"], 3 - index % 3)
	_open_levels()


## The level at [param index] solved by its solution, for captures of the
## sheet.
func debug_won(index: int) -> void:
	_debug_start(index)
	PushSolver.play(_board, _board.level["solution"])
	_after_events()
	_finish()


func _debug_start(index: int) -> void:
	_app.stop_saving()
	_app.settings.set_value(GameApp.TIPS, false)
	_feel.enabled = false
	_view.still = true
	_progress = LevelProgress.create(_definitions.level_ids())
	for level: Dictionary in _definitions.levels:
		_progress.record(level["id"], 1)
	_shell.start_playing()
	start_level(clampi(index, 0, _definitions.levels.size() - 1))


## Lays a level out and begins a board of it.
func _set_up(index: int) -> void:
	_board = PushBoard.create(_definitions, index)
	_events_seen = 0
	_ending = -1.0
	_finished = false
	_view.build(_board)
	_fit_camera()
	_hud.show_state(_board)


func _can_move() -> bool:
	return (
		_board != null
		and _hud.visible
		and not _hud.sheet_open()
		and not _finished
		and not _board.is_solved()
	)


## Stands the camera back far enough to see the whole board, whatever its
## size and whatever the shape of the screen.
func _fit_camera() -> void:
	var size := get_viewport().get_visible_rect().size
	if size.y <= 0.0 or _board == null:
		return
	var aspect := maxf(size.x / size.y, 0.1)
	var board := Vector2(_view.board_size())
	var half_down := tan(deg_to_rad(_CAMERA_FOV) / 2.0)
	var pitch := deg_to_rad(_CAMERA_PITCH)
	var across := (board.x + 1.0) / (2.0 * half_down * aspect * _ROOM_ACROSS)
	var down := (board.y + 1.6) * sin(pitch) / (2.0 * half_down * _ROOM_DOWN)
	var distance := maxf(maxf(across, down), _LEAST_DISTANCE)
	var looks_at := Vector3(0.0, 0.0, 0.2)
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
	if _board != null and (_board.moves > 0 or _board.is_solved()):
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
	start_level(mini(_board.level_index + 1, _definitions.levels.size() - 1))


func _on_again_pressed() -> void:
	start_level(_board.level_index)


func _show_hud(shown: bool) -> void:
	_hud.visible = shown


## What a new player is told, in the order it is told.
func _define_tips() -> void:
	var tips := _app.tips
	tips.define(&"move", "Swipe anywhere, or press an arrow, to move.")
	tips.define(&"push", "Push every crate onto a red mark.")
	tips.define(&"undo", "Undo takes back a move.")
	tips.define(&"ice", "Ice is slippery: whatever goes onto it keeps going.")
	tips.define(&"hole", "A crate pushed into a hole fills it.")
	_hud.add_child(_coach)
	_app.attach_coach(_coach, _tip_target)


## Where on the screen a tip points, or null while it does not apply.
func _tip_target(id: StringName) -> Variant:
	if not _can_move():
		return null
	var tiles: PackedInt32Array = _board.level["tiles"]
	match id:
		&"move":
			return _hud.arrows_spot()
		&"push":
			return _hud.moves_spot()
		&"undo":
			return _hud.undo_spot() if _board.can_undo() else null
		&"ice":
			return _hud.moves_spot() if tiles.has(PushDefinitions.Tile.ICE) else null
		&"hole":
			return _hud.moves_spot() if tiles.has(PushDefinitions.Tile.HOLE) else null
	return null


## Shows what the board has just noted, and ends the level when it is
## solved.
func _after_events() -> void:
	for entry in _board.events.since(_events_seen):
		_react(entry)
	_events_seen = _board.events.total
	_hud.show_state(_board)
	if _board.is_solved() and _ending < 0.0 and not _finished:
		_ending = 0.0 if _app.reduced_motion() else _ENDING_SECONDS


func _react(entry: Dictionary) -> void:
	match entry["kind"]:
		&"moved":
			_view.show_moved(entry)
			if entry["slid"]:
				_app.complete_tip(&"ice")
		&"pushed":
			_view.show_pushed(entry, _board)
			_app.complete_tip(&"push")
			var far: bool = (entry["from"] as Vector2i).distance_to(entry["to"]) > 1.0
			if far:
				_app.complete_tip(&"ice")
			if entry["fell"]:
				_app.complete_tip(&"hole")
				_feel.cue(SoundKit.PLACE, Haptics.Kind.HEAVY)
			elif _board.tile(entry["to"]) == PushDefinitions.Tile.TARGET:
				_feel.cue(SoundKit.SELECT, Haptics.Kind.MEDIUM)
			else:
				_feel.cue(SoundKit.TAP, Haptics.Kind.LIGHT)


## Says how the level went, once, and keeps the stars.
func _finish() -> void:
	if _finished or _board == null:
		return
	_finished = true
	_ending = -1.0
	var id: StringName = _board.level["id"]
	_app.track(
		GameApp.GAME_FINISHED, {"level": String(id), "stars": _board.stars(), "moves": _board.moves}
	)
	# A level solved has no move left to take back.
	_app.complete_tip(&"undo")
	_feel.cue(SoundKit.FINISH, Haptics.Kind.SUCCESS)
	var lines := PackedStringArray([tr("Solved in %s.") % _moves_text(_board.moves)])
	if _progress.record(id, _board.stars()):
		_save_progress()
	if _board.stars() < LevelProgress.MOST_STARS:
		lines.append(tr("Three stars takes %s or fewer.") % _moves_text(_board.level["par"]))
	var last := _board.level_index >= _definitions.levels.size() - 1
	if last:
		lines.append(tr("That was the last level."))
	_hud.open_end("Level solved", "\n".join(lines), _board.stars(), not last)


func _moves_text(count: int) -> String:
	return tr("1 move") if count == 1 else tr("%d moves") % count


## Text that is put together in code is put together again in a new language.
func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready() and _board != null:
		_hud.show_state(_board)
