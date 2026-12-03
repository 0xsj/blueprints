extends Node3D
## The arena survivor scene. It owns input, the camera and the HUD, steps
## the run in time with the clock, and asks SurvivorRun for every rule
## decision.

const DEFINITIONS_PATH := "res://data/survivor.json"
## Raise this and add a migration to _app.saves when the saved data changes
## shape. A run is short and is not saved; the bests are.
const SAVE_VERSION := 1
## What the best of is kept between runs.
const BEST_SECONDS := &"seconds"
const BEST_KILLS := &"kills"
## The camera looks down on the player from this far above level and this
## far back, and follows them.
const _CAMERA_PITCH := 56.0
const _CAMERA_DISTANCE := 24.0
const _CAMERA_FOV := 46.0
const _CAMERA_SMOOTHING := 8.0
## Seconds the arena is looked at before the results cover it.
const _ENDING_SECONDS := 0.9
## A stopped enemy is not heard again for this long.
const _KILL_GAP := 0.1
## How far the player has to go for the tip about moving to be done.
const _MOVED_ENOUGH := 3.0
const _DEBUG_SEED := 2026

var _definitions: SurvivorDefinitions
var _run: SurvivorRun
var _clock := SimClock.new(SurvivorRun.TICKS_PER_SECOND)
var _coach := UiCoach.new()
var _events_seen := 0
var _ending := -1.0
var _finished := false
var _since_kill := 1.0
## Where a test or a key has the player heading, when no thumb does.
var _heading := Vector2.ZERO
## While set, this plays the run in place of the player, for captures.
var _pilot: SurvivorPilot

@onready var _camera: Camera3D = $Camera
@onready var _view: SurvivorView = $Arena
@onready var _hud: SurvivorHud = $Hud
@onready var _shell: AppShell = $Shell
@onready var _feel: Feel = $Feel
@onready var _lighting: LightingRig = $Lighting
@onready var _app: GameApp = $App


func _ready() -> void:
	_lighting.apply(LightingRig.DAY)
	_camera.fov = _CAMERA_FOV

	var loaded := SurvivorDefinitions.load_file(DEFINITIONS_PATH)
	if loaded.is_failure():
		var problems: Array = loaded.details().get("problems", [])
		_shell.visible = false
		_hud.show_error("%s\n%s" % [loaded.message(), "\n".join(problems)])
		return
	_definitions = loaded.value()
	_view.build(_definitions)
	_hud.choice_pressed.connect(choose)
	_define_tips()
	_app.bests.define(BEST_SECONDS, "Longest run")
	_app.bests.define(BEST_KILLS, "Most stopped")
	_app.setting_changed.connect(_on_setting_changed)
	_app.music = MusicKit.DARK
	_app.start(_shell, _feel, _lighting, SAVE_VERSION)
	_shell.new_game_requested.connect(_on_new_game_requested)
	_shell.play_again_requested.connect(_on_new_game_requested)
	_shell.menu_entered.connect(_on_menu_entered)

	# The arena lies behind the menu, so there is always something to look at.
	start_run(-1)
	_on_menu_entered()


func _process(delta: float) -> void:
	# The shell pauses the tree outside play, so this only runs while playing.
	_since_kill += delta
	_follow(delta)
	if _ending >= 0.0:
		_ending -= delta
		if _ending < 0.0:
			_finish()
		return
	if not _playing():
		return
	var steps := _clock.advance(delta)
	for step in steps:
		if _pilot != null:
			_pilot.play_tick(_run)
		else:
			_run.steer(_wanted())
			_run.step()
	if steps > 0:
		_after_steps()


func _unhandled_input(event: InputEvent) -> void:
	if not _playing() or _pilot != null:
		_hud.stick.released()
		return
	if event is InputEventScreenTouch and event.index == 0:
		if event.pressed:
			_hud.stick.pressed(event.position)
		else:
			_hud.stick.released()
	elif event is InputEventScreenDrag and event.index == 0:
		_hud.stick.moved(event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_hud.stick.pressed(event.position)
		else:
			_hud.stick.released()
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_hud.stick.moved(event.position)


## Heads the player this way until told otherwise, as the arrow keys do;
## a thumb on the screen takes over while it is there.
func steer(direction: Vector2) -> void:
	_heading = direction


## Takes one of the things on offer after a level gained. Returns whether
## the run took it.
func choose(index: int) -> bool:
	if _run == null or _run.choose(index).is_failure():
		return false
	_feel.cue(SoundKit.LEVEL_UP, Haptics.Kind.MEDIUM)
	_after_steps()
	return true


## Starts a new run. A negative seed picks one from the clock.
func start_run(seed_value: int) -> void:
	if _definitions == null:
		return
	_run = SurvivorRun.create(_definitions, _app.new_seed(seed_value))
	_events_seen = 0
	_ending = -1.0
	_finished = false
	_heading = Vector2.ZERO
	_pilot = null
	_clock = SimClock.new(SurvivorRun.TICKS_PER_SECOND)
	_hud.stick.released()
	_hud.close_choices()
	_view.build(_definitions)
	_view.refresh(_run)
	_view.settle()
	_follow(1000.0)
	_hud.show_state(_run)


## A run just begun, as a new player first sees it, tips and all, for
## captures.
func debug_fresh() -> void:
	_debug_start()
	_app.settings.set_value(GameApp.TIPS, true)


## A run the pilot has played for [param seconds], and goes on playing,
## for captures.
func debug_run(seconds: int) -> void:
	_debug_start()
	_pilot = SurvivorPilot.new()
	_pilot.play(_run, SurvivorRun.TICKS_PER_SECOND * seconds)
	# What happened on the way is not shown all at once.
	_events_seen = _run.events.total
	_after_steps()
	_view.settle()
	_follow(1000.0)


## The sheet for a level gained, as the pilot first meets it, for captures.
func debug_choice() -> void:
	_debug_start()
	var pilot := SurvivorPilot.new()
	for tick in SurvivorRun.TICKS_PER_SECOND * 120:
		if _run.awaiting_choice() or _run.is_over():
			break
		pilot.play_tick(_run)
	_after_steps()
	_view.settle()
	_follow(1000.0)


## A run the pilot saw out, or one nobody moved in when [param won] is 0,
## so a capture shows the results.
func debug_finish(won: int) -> void:
	_debug_start()
	var pilot := SurvivorPilot.new()
	pilot.moves = won != 0
	pilot.play(_run, SurvivorRun.TICKS_PER_SECOND * 600)
	_after_steps()
	_finish()


func _debug_start() -> void:
	_app.stop_saving()
	_app.settings.set_value(GameApp.TIPS, false)
	_feel.enabled = false
	start_run(_DEBUG_SEED)
	_shell.start_playing()
	_show_hud(true)


func _playing() -> bool:
	return (
		_run != null
		and _hud.visible
		and not _finished
		and not _run.is_over()
		and not _run.awaiting_choice()
	)


## Which way the player wants to go: the thumb's, else the keys', else
## what was last asked for.
func _wanted() -> Vector2:
	if _hud.stick.is_held():
		return _hud.stick.direction()
	var keys := Input.get_vector(&"ui_left", &"ui_right", &"ui_up", &"ui_down")
	return keys if keys != Vector2.ZERO else _heading


## Keeps the camera over the player.
func _follow(delta: float) -> void:
	var pitch := deg_to_rad(_CAMERA_PITCH)
	var over := _view.player_position() + Vector3(0.0, 0.0, 0.8)
	var wanted := over + Vector3(0.0, sin(pitch), cos(pitch)) * _CAMERA_DISTANCE
	var weight := 1.0 if _app.reduced_motion() else clampf(delta * _CAMERA_SMOOTHING, 0.0, 1.0)
	_camera.position = _camera.position.lerp(wanted, weight)
	_camera.rotation = Vector3(-pitch, 0.0, 0.0)


## Sound, vibration and graphics are handled by the app; this is what only
## this game knows how to do.
func _on_setting_changed(key: StringName, value: Variant) -> void:
	if key == Feel.REDUCED_MOTION:
		_view.still = value


## A run cannot be continued: it is short, and nothing of it is kept but
## the bests.
func _on_menu_entered() -> void:
	_show_hud(false)
	_shell.set_continue_available(false)
	if _run != null and (_run.tick > 0 or _run.is_over()):
		start_run(-1)


func _on_new_game_requested() -> void:
	if _run.tick > 0 or _run.is_over():
		start_run(-1)
	_show_hud(true)
	_app.track(GameApp.GAME_STARTED)


func _show_hud(shown: bool) -> void:
	_hud.visible = shown


## What a new player is told, in the order it is told.
func _define_tips() -> void:
	var tips := _app.tips
	tips.define(&"move", "Drag anywhere to move. Your weapons fire by themselves.")
	tips.define(&"gems", "Walk over the green gems. Enough of them gains a level.")
	_hud.add_child(_coach)
	_app.attach_coach(_coach, _tip_target)


## Where on the screen a tip points, or null while it does not apply.
func _tip_target(id: StringName) -> Variant:
	if not _playing() or _pilot != null:
		return null
	match id:
		&"move":
			return _hud.stick_spot()
		&"gems":
			return _hud.xp_spot() if not _run.gems.is_empty() else null
	return null


## Shows what the steps just taken did, offers a choice when a level was
## gained, and ends the run when it is over.
func _after_steps() -> void:
	for entry in _run.events.since(_events_seen):
		_react(entry)
	_events_seen = _run.events.total
	_view.refresh(_run)
	_hud.show_state(_run)
	if _run.position.length() >= _MOVED_ENOUGH:
		_app.complete_tip(&"move")
	if _run.awaiting_choice():
		# Opened again after each choice, since a second may follow the first.
		_hud.stick.released()
		_hud.open_choices(_run)
	else:
		_hud.close_choices()
	_shell.pause_button_shown = not _hud.choices_open()
	if _run.is_over() and _ending < 0.0 and not _finished:
		_ending = 0.0 if _app.reduced_motion() else _ENDING_SECONDS


func _react(entry: Dictionary) -> void:
	match entry["kind"]:
		&"killed":
			_view.burst(entry["at"], _definitions.enemy(entry["enemy"])["color"])
			if _since_kill >= _KILL_GAP:
				_since_kill = 0.0
				_feel.cue(SoundKit.TAP)
		&"hurt":
			_feel.cue(SoundKit.ERROR, Haptics.Kind.HEAVY)
			_feel.jolt(_camera, 0.2)
		&"gathered":
			_feel.cue(SoundKit.SELECT)
			_app.complete_tip(&"gems")
		&"pulsed":
			_view.show_pulse(entry["at"], entry["radius"])
		&"level_up":
			_feel.cue(SoundKit.SUCCESS, Haptics.Kind.SUCCESS)


## Shows the results, once.
func _finish() -> void:
	if _finished or _run == null:
		return
	_finished = true
	_ending = -1.0
	_hud.stick.released()
	_hud.close_choices()
	_shell.pause_button_shown = true
	var lasted := int(_run.seconds())
	_app.track(
		GameApp.GAME_FINISHED,
		{"won": _run.is_won, "seconds": lasted, "kills": _run.kills, "level": _run.level}
	)
	_feel.cue(SoundKit.FINISH if _run.is_won else SoundKit.ERROR, Haptics.Kind.SUCCESS)
	var lines := PackedStringArray()
	if _run.is_won:
		lines.append(tr("You lasted the whole %s.") % SurvivorHud.clock_text(lasted))
	else:
		var whole := SurvivorHud.clock_text(_definitions.run_seconds)
		lines.append(tr("You lasted %s of %s.") % [SurvivorHud.clock_text(lasted), whole])
	var best := Bests.line(_app.record(BEST_SECONDS, lasted))
	if not best.is_empty():
		lines.append(best)
	_app.record(BEST_KILLS, _run.kills)
	lines.append(tr("Level %d, with %d stopped.") % [_run.level, _run.kills])
	lines.append(tr("Arena %d") % _run.run_seed)
	_shell.show_results("You made it" if _run.is_won else "Overrun", "\n".join(lines))


## Text that is put together in code is put together again in a new language.
func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready() and _run != null:
		_hud.show_state(_run)
		if _hud.choices_open():
			_hud.open_choices(_run)
