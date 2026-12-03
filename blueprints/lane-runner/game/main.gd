extends Node3D
## The lane runner scene. It owns input, drawing and the HUD, steps the run
## in time with the clock, and asks RunnerRun for every rule decision.

const DEFINITIONS_PATH := "res://data/runner.json"
## Raise this and add a migration to _app.saves when the saved data changes
## shape. A run is short and is not saved; the bests are.
const SAVE_VERSION := 1
## What the best of is kept between runs.
const BEST_SCORE := &"score"
const BEST_DISTANCE := &"distance"
const PROGRESS_SLOT := &"progress"
## The camera is aimed for a screen this wide for its height, and shows as
## much to either side on a wider one, by seeing less above and below, down
## to the least here.
const _DESIGN_ASPECT := 16.0 / 9.0
const _DESIGN_FOV := 62.0
const _LEAST_FOV := 46.0
const _CAMERA_AT := Vector3(0.0, 3.7, 6.2)
const _CAMERA_LOOKS_AT := Vector3(0.0, 1.2, -9.0)
## How much of the runner's way across the track the camera follows.
const _CAMERA_FOLLOW := 0.55
const _CAMERA_SMOOTHING := 9.0
## Seconds the wreck is looked at before the results cover it.
const _ENDING_SECONDS := 0.7
const _DEBUG_SEED := 2026

var _definitions: RunnerDefinitions
var _run: RunnerRun
var _progress: RunnerProgress
var _clock := SimClock.new(RunnerRun.TICKS_PER_SECOND)
var _swipes := SwipeReader.new()
var _coach := UiCoach.new()
var _events_seen := 0
var _coin_streak := 0
var _ending := -1.0
var _finished := false
## While set, this plays the run in place of the player, for captures.
var _pilot: RunnerPilot

@onready var _camera: Camera3D = $Camera
@onready var _view: RunnerView = $Track
@onready var _hud: RunnerHud = $Hud
@onready var _shell: AppShell = $Shell
@onready var _feel: Feel = $Feel
@onready var _lighting: LightingRig = $Lighting
@onready var _app: GameApp = $App


func _ready() -> void:
	_lighting.apply(LightingRig.DAY)
	_camera.position = _CAMERA_AT
	_camera.look_at(_CAMERA_LOOKS_AT)

	var loaded := RunnerDefinitions.load_file(DEFINITIONS_PATH)
	if loaded.is_failure():
		var problems: Array = loaded.details().get("problems", [])
		_shell.visible = false
		_hud.show_error("%s\n%s" % [loaded.message(), "\n".join(problems)])
		return
	_definitions = loaded.value()
	_progress = RunnerProgress.create(_definitions)
	_hud.run_pressed.connect(_on_run_pressed)
	_hud.upgrade_pressed.connect(_on_upgrade_pressed)
	_hud.ready_shown.connect(func(open: bool) -> void: _shell.pause_button_shown = not open)
	_hud.pause_pressed.connect(func() -> void: _shell.pause())
	get_viewport().size_changed.connect(_fit_camera)
	_fit_camera()
	_define_tips()
	_app.bests.define(BEST_SCORE, "Highest score")
	_app.bests.define(BEST_DISTANCE, "Longest run")
	_app.setting_changed.connect(_on_setting_changed)
	_app.music = MusicKit.BRIGHT
	_app.start(_shell, _feel, _lighting, SAVE_VERSION)
	_shell.new_game_requested.connect(_on_new_game_requested)
	_shell.play_again_requested.connect(_on_new_game_requested)
	_shell.menu_entered.connect(_on_menu_entered)

	_load_progress()
	# A track is drawn behind the menu, so there is always one to look at.
	start_run(-1)
	_on_menu_entered()


func _process(delta: float) -> void:
	# The shell pauses the tree outside play, so this only runs while playing.
	if not _playing():
		return
	if _ending >= 0.0:
		_ending -= delta
		if _ending < 0.0:
			_finish()
		return
	var steps := _clock.advance(delta)
	for step in steps:
		if _pilot != null:
			_pilot.play_tick(_run)
		else:
			_run.step()
	if steps > 0:
		_after_steps()
	var follow := _view.runner_position().x * _CAMERA_FOLLOW
	var weight := 1.0 if _app.reduced_motion() else clampf(delta * _CAMERA_SMOOTHING, 0.0, 1.0)
	_camera.position.x = lerpf(_camera.position.x, follow, weight)


func _unhandled_input(event: InputEvent) -> void:
	if not _playing() or _pilot != null:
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
	elif event.is_action_pressed(&"ui_left"):
		swipe = SwipeReader.LEFT
	elif event.is_action_pressed(&"ui_right"):
		swipe = SwipeReader.RIGHT
	elif event.is_action_pressed(&"ui_up"):
		swipe = SwipeReader.UP
	elif event.is_action_pressed(&"ui_down"):
		swipe = SwipeReader.DOWN
	if swipe != SwipeReader.NONE:
		act(swipe)


## Does what a swipe asks: left and right change lane, up jumps, down
## slides. Returns whether the run took it.
func act(swipe: Vector2i) -> bool:
	if not _playing() or _run.is_over:
		return false
	var done: Outcome
	match swipe:
		SwipeReader.LEFT, SwipeReader.RIGHT:
			done = _run.steer(swipe.x)
			if done.is_ok():
				_app.complete_tip(&"steer")
		SwipeReader.UP:
			done = _run.jump()
			if done.is_ok():
				_app.complete_tip(&"jump")
		SwipeReader.DOWN:
			done = _run.slide()
			if done.is_ok():
				_app.complete_tip(&"slide")
		_:
			return false
	if done.is_ok() and swipe.y != 0:
		_feel.cue(SoundKit.TAP, Haptics.Kind.LIGHT)
	_after_steps()
	return done.is_ok()


## Starts a new run. A negative seed picks one from the clock.
func start_run(seed_value: int) -> void:
	if _definitions == null:
		return
	_run = RunnerRun.create(_definitions, _app.new_seed(seed_value), _progress.boosts())
	_events_seen = 0
	_coin_streak = 0
	_ending = -1.0
	_finished = false
	_pilot = null
	_clock = SimClock.new(RunnerRun.TICKS_PER_SECOND)
	_camera.position.x = 0.0
	_view.show_track(_definitions)
	_view.refresh(_run)
	_view.settle()
	_hud.show_state(_run)


## A run the pilot has been playing for [param ticks], and goes on playing,
## for captures.
func debug_run(ticks: int) -> void:
	_debug_start()
	_pilot = RunnerPilot.new(_DEBUG_SEED)
	_pilot.play(_run, ticks)
	_after_steps()
	_view.settle()


## A run that has just begun, as a new player first sees it, tips and all,
## for captures.
func debug_fresh() -> void:
	_debug_start()
	_app.settings.set_value(GameApp.TIPS, true)


## A run that nobody steered, so a capture shows the results.
func debug_finish() -> void:
	_debug_start()
	RunnerPilot.new(_DEBUG_SEED, 0.0).play(_run, RunnerRun.TICKS_PER_SECOND * 120)
	_after_steps()
	_finish()


## The screen a run is started from, with coins in the bank and one
## upgrade bought, for captures.
func debug_ready() -> void:
	_debug_start()
	_progress = RunnerProgress.create(_definitions)
	_progress.deposit(150)
	_progress.buy(_definitions.upgrade_ids[0])
	_hud.open_ready(_progress)


func _debug_start() -> void:
	_app.stop_saving()
	_app.settings.set_value(GameApp.TIPS, false)
	_feel.enabled = false
	start_run(_DEBUG_SEED)
	_shell.start_playing()
	_show_hud(true)
	_hud.close_ready()


## Keeps as much of the track in the picture on a wide phone as on the
## screen the camera was aimed for.
func _fit_camera() -> void:
	var size := get_viewport().get_visible_rect().size
	if size.y <= 0.0:
		return
	var aspect := maxf(size.x / size.y, 0.1)
	var half_width := tan(deg_to_rad(_DESIGN_FOV) / 2.0) * _DESIGN_ASPECT
	var fitted := rad_to_deg(2.0 * atan(half_width / aspect))
	_camera.fov = clampf(fitted, _LEAST_FOV, _DESIGN_FOV)


## Reads what the player has banked and bought. A save that cannot be read
## or no longer fits the game is left on disk and reported.
func _load_progress() -> void:
	var loaded := _app.read_game(PROGRESS_SLOT)
	if loaded.code() == &"save_missing":
		return
	var restored := loaded
	if loaded.is_ok():
		restored = RunnerProgress.restore(_definitions, loaded.value())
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


## A run cannot be continued: it is short, and nothing of it is kept but
## the bests.
func _on_menu_entered() -> void:
	_show_hud(false)
	_hud.close_ready()
	_shell.set_continue_available(false)
	if _run != null and (_run.tick > 0 or _run.is_over):
		start_run(-1)


## A new game and a game played again both begin at the screen where
## upgrades are bought; the run starts when Run is pressed there.
func _on_new_game_requested() -> void:
	if _run.tick > 0 or _run.is_over:
		start_run(-1)
	_show_hud(true)
	_hud.open_ready(_progress)


func _on_run_pressed() -> void:
	# Laid again, so that an upgrade bought a moment ago counts.
	start_run(_run.run_seed)
	_hud.close_ready()
	_app.track(GameApp.GAME_STARTED)


func _on_upgrade_pressed(upgrade_id: StringName) -> void:
	if _progress.buy(upgrade_id).is_ok():
		_feel.cue(SoundKit.LEVEL_UP, Haptics.Kind.MEDIUM)
		_app.track(&"upgrade_bought", {"upgrade": String(upgrade_id)})
		_save_progress()
	else:
		_feel.cue(SoundKit.ERROR, Haptics.Kind.ERROR)
	_hud.open_ready(_progress)


func _playing() -> bool:
	return _run != null and _hud.visible and not _finished and not _hud.ready_open()


func _show_hud(shown: bool) -> void:
	_hud.visible = shown


## What a new player is told, in the order it is told.
func _define_tips() -> void:
	var tips := _app.tips
	tips.define(&"steer", "Swipe left or right to change lane.")
	tips.define(&"jump", "Swipe up to jump a low bar.")
	tips.define(&"slide", "Swipe down to slide under a high one.")
	_hud.add_child(_coach)
	_app.attach_coach(_coach, _tip_target)


## Where on the screen a tip points, or null while it does not apply.
func _tip_target(_id: StringName) -> Variant:
	if _run == null or not _playing() or _run.is_over or _pilot != null:
		return null
	return _hud.swipe_spot()


## Shows what the steps just taken did, and ends the run when it is over.
func _after_steps() -> void:
	for entry in _run.events.since(_events_seen):
		_react(entry)
	_events_seen = _run.events.total
	_view.refresh(_run)
	_hud.show_state(_run)
	if _run.is_over and _ending < 0.0 and not _finished:
		_ending = 0.0 if _app.reduced_motion() else _ENDING_SECONDS


func _react(entry: Dictionary) -> void:
	match entry["kind"]:
		&"coin":
			_coin_streak = mini(_coin_streak + 1, 12)
			_feel.cue(SoundKit.SELECT, -1, 1.0 + _coin_streak * 0.04)
			_view.burst(entry["lane"], RunnerFigures.COIN)
		&"shield", &"magnet":
			_feel.cue(SoundKit.LEVEL_UP, Haptics.Kind.MEDIUM)
			var color := (
				RunnerFigures.SHIELD if entry["kind"] == &"shield" else RunnerFigures.MAGNET
			)
			_view.burst(entry["lane"], color)
		&"shield_broken":
			_feel.cue(SoundKit.PLACE, Haptics.Kind.HEAVY)
			_feel.jolt(_camera, 0.2)
			_view.burst(entry["lane"], RunnerFigures.SHIELD)
		&"hit":
			_feel.cue(SoundKit.ERROR, Haptics.Kind.ERROR)
			_feel.jolt(_camera, 0.35)
			_view.burst(entry["lane"], RunnerFigures.BAR)
		&"steer", &"jump", &"slide":
			_coin_streak = 0


## Shows the results, once.
func _finish() -> void:
	if _finished or _run == null:
		return
	_finished = true
	_ending = -1.0
	var metres := int(_run.distance)
	_app.track(
		GameApp.GAME_FINISHED, {"score": _run.score(), "metres": metres, "coins": _run.coins}
	)
	_feel.cue(SoundKit.FINISH, Haptics.Kind.SUCCESS)
	var lines := PackedStringArray([tr("Score %d") % _run.score()])
	var best := Bests.line(_app.record(BEST_SCORE, _run.score()))
	if not best.is_empty():
		lines.append(best)
	_app.record(BEST_DISTANCE, metres)
	lines.append(tr("You ran %d m and picked up %d coins.") % [metres, _run.coins])
	_progress.deposit(_run.coins)
	_save_progress()
	lines.append(tr("%d coins in the bank.") % _progress.bank)
	lines.append(tr("Track %d") % _run.run_seed)
	_shell.show_results("Run over", "\n".join(lines))


## Text that is put together in code is put together again in a new language.
func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready() and _run != null:
		_hud.show_state(_run)
