extends Node3D
## The branching tale scene. It owns the camera and the HUD, sets the
## scene for each passage, and asks StoryRun for every rule decision.

const DEFINITIONS_PATH := "res://data/story.json"
## Raise this and add a migration to _app.saves when the saved data changes
## shape.
const SAVE_VERSION := 1
const RUN_SLOT := &"reading"
const PROGRESS_SLOT := &"progress"
## The camera looks at a point right of the middle of the scene, so that
## what matters in it sits left of the panel of words.
const _CAMERA_AT := Vector3(2.6, 3.0, 10.5)
const _CAMERA_LOOKS_AT := Vector3(2.6, 1.6, 0.0)
const _CAMERA_FOV := 46.0
## How far the camera drifts from side to side, and how slowly.
const _DRIFT := 0.35
const _DRIFT_SECONDS := 9.0
## Which lighting each mood a passage names is shown in.
const _MOODS := {
	&"golden": LightingRig.GOLDEN,
	&"dusk": LightingRig.DUSK,
	&"night": LightingRig.DUSK,
	&"storm": LightingRig.DUSK,
	&"day": LightingRig.DAY,
}
## Moods in which a fire or a lamp in the scene is burning.
const _LIT: Array[StringName] = [&"storm"]
const _START_OVER := "Start the story again? Your place in it will be lost."

var _definitions: StoryDefinitions
var _run: StoryRun
var _progress: StoryProgress
var _coach := UiCoach.new()
var _time := 0.0
var _has_save := false

@onready var _camera: Camera3D = $Camera
@onready var _view: StoryView = $Scene
@onready var _hud: StoryHud = $Hud
@onready var _shell: AppShell = $Shell
@onready var _feel: Feel = $Feel
@onready var _lighting: LightingRig = $Lighting
@onready var _app: GameApp = $App


func _ready() -> void:
	_lighting.apply(LightingRig.GOLDEN)
	_camera.fov = _CAMERA_FOV
	_camera.position = _CAMERA_AT
	_camera.look_at(_CAMERA_LOOKS_AT)

	var loaded := StoryDefinitions.load_file(DEFINITIONS_PATH)
	if loaded.is_failure():
		var problems: Array = loaded.details().get("problems", [])
		_shell.visible = false
		_hud.show_error("%s\n%s" % [loaded.message(), "\n".join(problems)])
		return
	_definitions = loaded.value()
	_progress = StoryProgress.create(_definitions)
	_hud.choice_pressed.connect(choose)
	_hud.again_pressed.connect(begin_again)
	_hud.sheet_shown.connect(func(open: bool) -> void: _shell.pause_button_shown = not open)
	_define_tips()
	_app.setting_changed.connect(_on_setting_changed)
	_app.music = MusicKit.CALM
	_app.start(_shell, _feel, _lighting, SAVE_VERSION)
	_shell.new_game_requested.connect(_on_new_game_requested)
	_shell.continue_requested.connect(_on_continue_requested)
	_shell.menu_entered.connect(_on_menu_entered)

	_load_progress()
	# The reading left off, or the story's first scene, lies behind the menu.
	if not _load_run():
		_use(StoryRun.create(_definitions))
	_on_menu_entered()


func _process(delta: float) -> void:
	# The shell pauses the tree outside play, so this only runs while playing.
	if _app.reduced_motion():
		_camera.position = _CAMERA_AT
		return
	_time += delta
	_camera.position.x = _CAMERA_AT.x + sin(_time * TAU / _DRIFT_SECONDS) * _DRIFT


## Takes a choice, by its place among the passage's choices. Returns
## whether the story took it.
func choose(index: int) -> bool:
	if not _reading() or _run.choose(index).is_failure():
		return false
	_feel.cue(SoundKit.TAP, Haptics.Kind.LIGHT)
	_app.complete_tip(&"choose")
	if _run.is_over():
		_end()
	else:
		_save_run()
	_show()
	return true


## Begins the story again from its start, as the button at an ending does.
func begin_again() -> void:
	if _definitions == null:
		return
	_use(StoryRun.create(_definitions))
	_save_run()
	_app.track(GameApp.GAME_STARTED)


## The story's first passage as a new reader sees it, the tip and all,
## for captures.
func debug_fresh() -> void:
	_debug_start()
	_app.settings.set_value(GameApp.TIPS, true)


## The passage at [param place] in the story's list, come to the
## shortest way, for captures.
func debug_passage(place: int) -> void:
	_debug_start()
	var id := _definitions.passage_ids[clampi(place, 0, _definitions.passage_ids.size() - 1)]
	var found: Dictionary = StoryExplorer.explore(_definitions).value()
	for index: int in found["paths"].get(id, []):
		_run.choose(index)
	if _run.is_over():
		_progress.find(_run.at)
	_show()


func _debug_start() -> void:
	_app.stop_saving()
	_app.settings.set_value(GameApp.TIPS, false)
	_feel.enabled = false
	_progress = StoryProgress.create(_definitions)
	_use(StoryRun.create(_definitions))
	_shell.start_playing()
	_show_hud(true)


## Takes a reading as the one being read, and shows where it has got to.
func _use(run: StoryRun) -> void:
	_run = run
	_show()


func _reading() -> bool:
	return _run != null and _hud.visible


## Sets the scene for the passage the reading is at, and shows its words.
func _show() -> void:
	var passage := _run.passage()
	var mood: StringName = passage["mood"]
	_lighting.apply(_MOODS.get(mood, LightingRig.DAY))
	_view.show_scene(passage["scene"], passage["cast"], _LIT.has(mood))
	_hud.show_state(_run, _progress)


## Notes the ending reached, and forgets the reading that reached it.
func _end() -> void:
	var is_new := _progress.find(_run.at)
	_feel.cue(SoundKit.FINISH if is_new else SoundKit.SUCCESS, Haptics.Kind.SUCCESS)
	_app.track(
		GameApp.GAME_FINISHED, {"ending": String(_run.at), "choices": _run.steps, "new": is_new}
	)
	var outcome := _app.write_game(PROGRESS_SLOT, _progress.to_dictionary())
	if outcome.is_failure() and outcome.code() != &"saving_off":
		push_warning("Progress not saved (%s): %s" % [outcome.code(), outcome.message()])
	_app.erase_game(RUN_SLOT)
	_has_save = false


func _save_run() -> void:
	if _run == null or _run.is_over():
		return
	var outcome := _app.write_game(RUN_SLOT, _run.to_dictionary())
	_has_save = outcome.is_ok() and _run.steps > 0
	if outcome.is_failure() and outcome.code() != &"saving_off":
		push_warning("Reading not saved (%s): %s" % [outcome.code(), outcome.message()])


## Reads the saved reading. Returns false when there is none. A save that
## cannot be read or no longer fits the story is left on disk and
## reported.
func _load_run() -> bool:
	var loaded := _app.read_game(RUN_SLOT)
	if loaded.code() == &"save_missing":
		return false
	var restored := loaded
	if loaded.is_ok():
		restored = StoryRun.restore(_definitions, loaded.value())
	if restored.is_failure():
		push_warning("Reading not loaded (%s): %s" % [restored.code(), restored.message()])
		return false
	_use(restored.value())
	_has_save = _run.steps > 0
	return true


func _load_progress() -> void:
	var loaded := _app.read_game(PROGRESS_SLOT)
	if loaded.code() == &"save_missing":
		return
	var restored := loaded
	if loaded.is_ok():
		restored = StoryProgress.restore(_definitions, loaded.value())
	if restored.is_failure():
		push_warning("Progress not loaded (%s): %s" % [restored.code(), restored.message()])
		return
	_progress = restored.value()


## Sound, vibration and graphics are handled by the app; the camera's
## drift is stilled where it is made.
func _on_setting_changed(_key: StringName, _value: Variant) -> void:
	pass


func _on_menu_entered() -> void:
	_hud.close_endings()
	_show_hud(false)
	_shell.set_continue_available(_has_save, _START_OVER)


## A new game begins the story again; the endings found are kept.
func _on_new_game_requested() -> void:
	_show_hud(true)
	begin_again()


func _on_continue_requested() -> void:
	_show_hud(true)
	_show()


func _show_hud(shown: bool) -> void:
	_hud.visible = shown


func _define_tips() -> void:
	_app.tips.define(&"choose", "Tap a choice to go on. Some only open if you earned them earlier.")
	_hud.add_child(_coach)
	_app.attach_coach(_coach, _tip_target)


## Where on the screen a tip points, or null while it does not apply.
func _tip_target(_id: StringName) -> Variant:
	if not _reading() or _run.is_over():
		return null
	return _hud.choice_spot()


## Text that is put together in code is put together again in a new language.
func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready() and _run != null:
		_hud.show_state(_run, _progress)
