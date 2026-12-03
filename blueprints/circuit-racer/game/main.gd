extends Node3D
## The circuit racer scene. It owns input, the camera and the HUD, steps
## the race in time with the clock, and asks RaceRun for every rule
## decision.

const DEFINITIONS_PATH := "res://data/race.json"
## Raise this and add a migration to _app.saves when the saved data changes
## shape. A race is short and is not saved; the stars won are.
const SAVE_VERSION := 1
const PROGRESS_SLOT := &"progress"
## The camera rides this far behind the player's car and this far above
## it, looks this far ahead of it, and comes round after it this quickly.
const _CAMERA_BACK := 10.5
const _CAMERA_UP := 5.6
const _CAMERA_AHEAD := 7.0
const _CAMERA_TURNING := 5.0
const _CAMERA_FOV := 62.0
## Seconds the track is looked at before a sheet says how the race went.
const _ENDING_SECONDS := 1.2
## A bump is not heard again for this long.
const _BUMP_GAP := 0.4
const _DEBUG_SECONDS := 22
const _TITLES: Array[String] = ["First place", "Second place", "Third place", "Fourth place"]
const _START_OVER := "Start again from the first track? The stars you have won will be lost."

var _definitions: RaceDefinitions
var _run: RaceRun
var _progress: LevelProgress
var _clock := SimClock.new(RaceRun.TICKS_PER_SECOND)
var _coach := UiCoach.new()
var _events_seen := 0
var _ending := -1.0
var _finished := false
var _since_bump := 1.0
var _camera_heading := 0.0
## Which touches are down, by their index, and the side each is on: -1
## for the left half of the screen and 1 for the right.
var _touches: Dictionary = {}
## What a test or a key has the player doing, when no touch does.
var _held_steer := 0.0
var _held_brake := false

@onready var _camera: Camera3D = $Camera
@onready var _view: RaceView = $Track
@onready var _hud: RaceHud = $Hud
@onready var _shell: AppShell = $Shell
@onready var _feel: Feel = $Feel
@onready var _lighting: LightingRig = $Lighting
@onready var _app: GameApp = $App


func _ready() -> void:
	_lighting.apply(LightingRig.DAY)
	_camera.fov = _CAMERA_FOV

	var loaded := RaceDefinitions.load_file(DEFINITIONS_PATH)
	if loaded.is_failure():
		var problems: Array = loaded.details().get("problems", [])
		_shell.visible = false
		_hud.show_error("%s\n%s" % [loaded.message(), "\n".join(problems)])
		return
	_definitions = loaded.value()
	_progress = LevelProgress.create(_definitions.track_ids())
	_hud.level_pressed.connect(start_level)
	_hud.next_pressed.connect(_on_next_pressed)
	_hud.again_pressed.connect(_on_again_pressed)
	_hud.levels_pressed.connect(_open_levels)
	_hud.pause_pressed.connect(func() -> void: _shell.pause())
	_hud.sheet_shown.connect(func(open: bool) -> void: _shell.pause_button_shown = not open)
	_define_tips()
	_app.setting_changed.connect(_on_setting_changed)
	_app.music = MusicKit.BRIGHT
	_app.start(_shell, _feel, _lighting, SAVE_VERSION)
	_shell.new_game_requested.connect(_on_new_game_requested)
	_shell.continue_requested.connect(_on_continue_requested)
	_shell.menu_entered.connect(_on_menu_entered)

	_load_progress()
	# A grid stands behind the menu, so there is always something to look at.
	_set_up(_progress.next_index())
	_on_menu_entered()


func _process(delta: float) -> void:
	# The shell pauses the tree outside play, so this only runs while playing.
	_since_bump += delta
	if _ending >= 0.0:
		_ending -= delta
		if _ending < 0.0:
			_finish()
	if not _can_race():
		_follow(delta)
		return
	_run.steer(_steering())
	_run.brake(_braking())
	if _steering() != 0.0 and _run.countdown_left() <= 0.0:
		_app.complete_tip(&"steer")
	if _braking() and _run.countdown_left() <= 0.0:
		_app.complete_tip(&"brake")
	var steps := _clock.advance(delta)
	for step in steps:
		_run.step()
	if steps > 0:
		_after_steps()
	_follow(delta)


func _unhandled_input(event: InputEvent) -> void:
	if not _can_race():
		_touches.clear()
		return
	var half := get_viewport().get_visible_rect().size.x / 2.0
	if event is InputEventScreenTouch:
		if event.pressed:
			_touches[event.index] = -1 if event.position.x < half else 1
		else:
			_touches.erase(event.index)
	elif event is InputEventScreenDrag and _touches.has(event.index):
		_touches[event.index] = -1 if event.position.x < half else 1
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_touches[&"mouse"] = -1 if event.position.x < half else 1
		else:
			_touches.erase(&"mouse")


## Steers and brakes as the arrow keys do, until told otherwise; a touch
## on the screen takes over while it is there.
func drive(steer: float, brake: bool) -> void:
	_held_steer = steer
	_held_brake = brake


## Starts the race on the track at this place in the list, if it is open.
func start_level(index: int) -> void:
	if _definitions == null or not _progress.is_open(index):
		return
	_set_up(index)
	_hud.close_sheets()
	_show_hud(true)
	_app.track(GameApp.GAME_STARTED, {"track": String(_run.track["id"])})


## The first track as a new player sees it, on the grid, tips and all,
## for captures.
func debug_fresh() -> void:
	_debug_start(0)
	_app.settings.set_value(GameApp.TIPS, true)


## The track at [param index] some way into a race that the player's car
## drives itself in, and goes on driving, for captures.
func debug_race(index: int) -> void:
	_debug_start(index)
	_run.drive_itself(true)
	for tick in RaceRun.TICKS_PER_SECOND * _DEBUG_SECONDS:
		_run.step()
	_after_steps()
	_follow(1000.0)


## The list of tracks with some of them raced, for captures.
func debug_levels() -> void:
	_debug_start(0)
	_progress = LevelProgress.create(_definitions.track_ids())
	for index in mini(2, _definitions.tracks.size()):
		_progress.record(_definitions.tracks[index]["id"], 3 - index)
	_open_levels()


## The track at [param index] raced to its end by a car that drives
## itself, for captures of the sheet.
func debug_finish(index: int) -> void:
	_debug_start(index)
	_run.drive_itself(true)
	for tick in RaceRun.TICKS_PER_SECOND * 600:
		if _run.is_over:
			break
		_run.step()
	_after_steps()
	_follow(1000.0)
	_finish()


func _debug_start(index: int) -> void:
	_app.stop_saving()
	_app.settings.set_value(GameApp.TIPS, false)
	_feel.enabled = false
	_progress = LevelProgress.create(_definitions.track_ids())
	for track: Dictionary in _definitions.tracks:
		_progress.record(track["id"], 1)
	_shell.start_playing()
	start_level(clampi(index, 0, _definitions.tracks.size() - 1))


## Lays a track and puts a race's cars on its grid.
func _set_up(index: int) -> void:
	_run = RaceRun.create(_definitions, index)
	_events_seen = 0
	_ending = -1.0
	_finished = false
	_touches.clear()
	_held_steer = 0.0
	_held_brake = false
	_clock = SimClock.new(RaceRun.TICKS_PER_SECOND)
	_view.build(_run)
	_camera_heading = _run.player()["heading"]
	_follow(1000.0)
	_hud.show_state(_run)


func _can_race() -> bool:
	return (
		_run != null
		and _hud.visible
		and not _hud.sheet_open()
		and not _finished
		and not _run.is_over
	)


## Which way the player is steering: a thumb held on one side of the
## screen, else the keys, else what was last asked for.
func _steering() -> float:
	if not _touches.is_empty():
		var sides := 0
		for key: Variant in _touches:
			sides += _touches[key]
		return float(clampi(sides, -1, 1)) if not _both_sides() else 0.0
	var keys := Input.get_axis(&"ui_left", &"ui_right")
	return keys if keys != 0.0 else _held_steer


## Whether the player is braking: a thumb on each side, or the down key.
func _braking() -> bool:
	return _both_sides() or Input.is_action_pressed(&"ui_down") or _held_brake


func _both_sides() -> bool:
	return _touches.values().has(-1) and _touches.values().has(1)


## Keeps the camera behind the player's car, coming round after it.
func _follow(delta: float) -> void:
	if _run == null:
		return
	var car := _run.player()
	var weight := clampf(delta * _CAMERA_TURNING, 0.0, 1.0)
	if _app.reduced_motion():
		weight = 1.0
	_camera_heading = lerp_angle(_camera_heading, car["heading"], weight)
	var forward := RaceView.spot(Vector2.from_angle(_camera_heading))
	var at := RaceView.spot(car["at"])
	_camera.position = at - forward * _CAMERA_BACK + Vector3(0.0, _CAMERA_UP, 0.0)
	_camera.look_at(at + forward * _CAMERA_AHEAD + Vector3(0.0, 1.0, 0.0))


## Reads the stars the player has won. A save that cannot be read or no
## longer fits the game is left on disk and reported.
func _load_progress() -> void:
	var loaded := _app.read_game(PROGRESS_SLOT)
	if loaded.code() == &"save_missing":
		return
	var restored := loaded
	if loaded.is_ok():
		restored = LevelProgress.restore(_definitions.track_ids(), loaded.value())
	if restored.is_failure():
		push_warning("Progress not loaded (%s): %s" % [restored.code(), restored.message()])
		return
	_progress = restored.value()


func _save_progress() -> void:
	var outcome := _app.write_game(PROGRESS_SLOT, _progress.to_dictionary())
	if outcome.is_failure():
		push_warning("Progress not saved (%s): %s" % [outcome.code(), outcome.message()])


## Sound, vibration and graphics are handled by the app; nothing here is
## this game's own to still.
func _on_setting_changed(_key: StringName, _value: Variant) -> void:
	pass


func _on_menu_entered() -> void:
	_show_hud(false)
	_hud.close_sheets()
	_shell.set_continue_available(_progress.cleared() > 0, _START_OVER)
	if _run != null and (_run.tick > 0 or _run.is_over):
		_set_up(_progress.next_index())


## A new game forgets the stars won and begins at the list of tracks.
func _on_new_game_requested() -> void:
	_progress = LevelProgress.create(_definitions.track_ids())
	_save_progress()
	_show_hud(true)
	_open_levels()


func _on_continue_requested() -> void:
	_show_hud(true)
	_open_levels()


func _open_levels() -> void:
	_hud.open_levels(_definitions.tracks, _progress)


func _on_next_pressed() -> void:
	start_level(mini(_run.track_index + 1, _definitions.tracks.size() - 1))


func _on_again_pressed() -> void:
	start_level(_run.track_index)


func _show_hud(shown: bool) -> void:
	_hud.visible = shown


## What a new player is told, in the order it is told.
func _define_tips() -> void:
	var tips := _app.tips
	tips.define(&"steer", "Hold the left or right side of the screen to steer.")
	tips.define(&"brake", "Hold both sides at once to brake for a sharp bend.")
	_hud.add_child(_coach)
	_app.attach_coach(_coach, _tip_target)


## Where on the screen a tip points, or null while it does not apply.
func _tip_target(id: StringName) -> Variant:
	if not _can_race():
		return null
	match id:
		&"steer":
			return _hud.hint_spot(-1)
		&"brake":
			return _hud.hint_spot(1) if _run.countdown_left() <= 0.0 else null
	return null


## Shows what the steps just taken did, and ends the race when it is over.
func _after_steps() -> void:
	for entry in _run.events.since(_events_seen):
		_react(entry)
	_events_seen = _run.events.total
	_view.refresh(_run)
	_hud.show_state(_run, int(signf(_steering())))
	if _run.is_over and _ending < 0.0 and not _finished:
		_ending = 0.0 if _app.reduced_motion() else _ENDING_SECONDS


func _react(entry: Dictionary) -> void:
	match entry["kind"]:
		&"go":
			_feel.cue(SoundKit.SUCCESS, Haptics.Kind.MEDIUM)
		&"lap":
			if entry["car"] == &"player":
				_feel.cue(SoundKit.SELECT, Haptics.Kind.LIGHT)
		&"bumped":
			if _since_bump >= _BUMP_GAP:
				_since_bump = 0.0
				_feel.cue(SoundKit.PLACE, Haptics.Kind.HEAVY)
				_feel.jolt(_camera, 0.12)


## Says how the race went, once, and keeps the stars.
func _finish() -> void:
	if _finished or _run == null:
		return
	_finished = true
	_ending = -1.0
	var car := _run.player()
	var id: StringName = _run.track["id"]
	var placed: bool = car["finished"] >= 0
	var place := _run.place_of(car)
	(
		_app
		. track(
			GameApp.GAME_FINISHED,
			{
				"track": String(id),
				"finished": placed,
				"place": place,
				"stars": _run.stars(),
				"seconds": int(_run.seconds()),
			}
		)
	)
	if not placed:
		_feel.cue(SoundKit.ERROR, Haptics.Kind.ERROR)
		_hud.open_end("Not finished", tr("The others were home before you."), 0, false)
		return
	_feel.cue(SoundKit.FINISH, Haptics.Kind.SUCCESS)
	var lines := PackedStringArray([tr("Time %s") % RaceHud.clock_text(_run.seconds())])
	if car["best_lap"] > 0.0:
		lines.append(tr("Best lap %s") % RaceHud.clock_text(car["best_lap"]))
	if _run.stars() == 0:
		lines.append(tr("The first three win stars."))
	elif _progress.record(id, _run.stars()):
		_save_progress()
	var last := _run.track_index >= _definitions.tracks.size() - 1
	if last and _run.stars() > 0:
		lines.append(tr("That was the last track."))
	var title := _TITLES[clampi(place - 1, 0, _TITLES.size() - 1)]
	_hud.open_end(title, "\n".join(lines), _run.stars(), _run.stars() > 0 and not last)


## Text that is put together in code is put together again in a new language.
func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready() and _run != null:
		_hud.show_state(_run)
