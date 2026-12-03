extends Node3D
## The deck delve scene. It owns input, the camera and the HUD, and asks
## DeckRun and its DeckBattle for every rule decision.

const DEFINITIONS_PATH := "res://data/deck.json"
## Raise this and add a migration to _app.saves when the saved data changes
## shape.
const SAVE_VERSION := 1
const RUN_SLOT := &"run"
## What the best of is kept between runs.
const BEST_STAGE := &"stage"
const BEST_HEALTH := &"health"
const _CAMERA_AT := Vector3(0.2, 3.4, 9.2)
const _CAMERA_LOOKS_AT := Vector3(0.2, 0.5, 0.0)
const _CAMERA_FOV := 40.0
## Seconds a fight just ended is looked at before what follows it.
const _ENDING_SECONDS := 0.7
const _DEBUG_SEED := 2026
const _START_OVER := "Start a new delve? The one you are on will be lost."

var _definitions: DeckDefinitions
var _run: DeckRun
var _coach := UiCoach.new()
var _battle_events := 0
var _run_events := 0
var _ending := -1.0
var _finished := false
var _has_save := false

@onready var _camera: Camera3D = $Camera
@onready var _view: DeckView = $Stage
@onready var _hud: DeckHud = $Hud
@onready var _shell: AppShell = $Shell
@onready var _feel: Feel = $Feel
@onready var _lighting: LightingRig = $Lighting
@onready var _app: GameApp = $App


func _ready() -> void:
	_lighting.apply(LightingRig.GOLDEN)
	_camera.fov = _CAMERA_FOV
	_camera.position = _CAMERA_AT
	_camera.look_at(_CAMERA_LOOKS_AT)

	var loaded := DeckDefinitions.load_file(DEFINITIONS_PATH)
	if loaded.is_failure():
		var problems: Array = loaded.details().get("problems", [])
		_shell.visible = false
		_hud.show_error("%s\n%s" % [loaded.message(), "\n".join(problems)])
		return
	_definitions = loaded.value()
	_hud.card_pressed.connect(play_card)
	_hud.enemy_pressed.connect(aim)
	_hud.end_turn_pressed.connect(end_turn)
	_hud.deck_pressed.connect(func() -> void: _hud.open_deck(_run, false))
	_hud.reward_pressed.connect(take)
	_hud.rest_pressed.connect(rest)
	_hud.forget_pressed.connect(func() -> void: _hud.open_deck(_run, true))
	_hud.forget_card_pressed.connect(forget)
	_hud.pause_pressed.connect(func() -> void: _shell.pause())
	_hud.sheet_shown.connect(_on_sheet_shown)
	_define_tips()
	_app.bests.define(BEST_STAGE, "Furthest stage")
	_app.bests.define(BEST_HEALTH, "Most health left at the end")
	_app.setting_changed.connect(_on_setting_changed)
	_app.music = MusicKit.DARK
	_app.start(_shell, _feel, _lighting, SAVE_VERSION)
	_shell.new_game_requested.connect(_on_new_game_requested)
	_shell.continue_requested.connect(_on_continue_requested)
	_shell.play_again_requested.connect(_on_new_game_requested)
	_shell.menu_entered.connect(_on_menu_entered)

	_has_save = _app.read_game(RUN_SLOT).is_ok()
	# A fight stands behind the menu, so there is always one to look at.
	start_run(-1)
	_on_menu_entered()


func _process(delta: float) -> void:
	# The shell pauses the tree outside play, so this only runs while playing.
	if _ending >= 0.0:
		_ending -= delta
		if _ending < 0.0:
			_settle()


## Plays the card at this place in the hand. Returns whether the fight
## took it.
func play_card(hand_index: int) -> bool:
	if not _can_act():
		return false
	var played := _run.battle.play(hand_index)
	if played.is_failure():
		_feel.cue(SoundKit.ERROR, Haptics.Kind.LIGHT)
		return false
	_app.complete_tip(&"card")
	_after()
	return true


## Aims at an enemy, as pressing its panel does.
func aim(index: int) -> bool:
	if not _can_act() or _run.battle.aim(index).is_failure():
		return false
	_feel.cue(SoundKit.TAP, Haptics.Kind.LIGHT)
	_app.complete_tip(&"intent")
	_after()
	return true


## Ends the player's turn.
func end_turn() -> bool:
	if not _can_act() or _run.battle.end_turn().is_failure():
		return false
	_app.complete_tip(&"turn")
	_after()
	return true


## Takes one of the cards on offer, or none for -1.
func take(index: int) -> bool:
	if _run == null or _run.take(index).is_failure():
		return false
	_feel.cue(SoundKit.SELECT if index >= 0 else SoundKit.TAP, Haptics.Kind.LIGHT)
	_enter_stage()
	return true


## Uses a rest to get health back.
func rest() -> bool:
	if _run == null or _run.rest().is_failure():
		return false
	_feel.cue(SoundKit.SUCCESS, Haptics.Kind.SUCCESS)
	_enter_stage()
	return true


## Uses a rest to forget the card at this place in the deck.
func forget(deck_index: int) -> bool:
	if _run == null or _run.forget(deck_index).is_failure():
		return false
	_feel.cue(SoundKit.PLACE, Haptics.Kind.MEDIUM)
	_enter_stage()
	return true


## Starts a new run. A negative seed picks one from the clock.
func start_run(seed_value: int) -> void:
	if _definitions == null:
		return
	_use(DeckRun.create(_definitions, _app.new_seed(seed_value)))


## A run just begun, as a new player first sees it, tips and all, for
## captures.
func debug_fresh() -> void:
	_debug_start()
	_app.settings.set_value(GameApp.TIPS, true)


## The fight at stage [param stage], counted from 0, which the pilot has
## played up to and a turn into, for captures.
func debug_stage(stage: int) -> void:
	_debug_start()
	var pilot := DeckPilot.new()
	for action in 4000:
		var there := _run.stage >= stage and _run.state == DeckRun.State.BATTLE
		if _run.is_over() or (there and _run.battle.turn >= 2):
			break
		pilot.act(_run)
	_use(_run)


## The cards on offer after the first fight, for captures.
func debug_reward() -> void:
	_debug_until(DeckRun.State.REWARD)


## The first rest, for captures.
func debug_rest() -> void:
	_debug_until(DeckRun.State.REST)


## The deck, a few stages in, for captures.
func debug_deck() -> void:
	debug_stage(3)
	_hud.open_deck(_run, false)


## A run the pilot played to its end, so a capture shows the results.
func debug_finish() -> void:
	_debug_start()
	DeckPilot.new().play(_run)
	_finish()


func _debug_until(state: DeckRun.State) -> void:
	_debug_start()
	var pilot := DeckPilot.new()
	for action in 4000:
		if _run.is_over() or _run.state == state:
			break
		pilot.act(_run)
	_use(_run)


func _debug_start() -> void:
	_app.stop_saving()
	_app.settings.set_value(GameApp.TIPS, false)
	_feel.enabled = false
	_view.still = true
	start_run(_DEBUG_SEED)
	_shell.start_playing()
	_show_hud(true)


## Takes a run as the one being played, and shows the stage it is at.
func _use(run: DeckRun) -> void:
	_run = run
	_ending = -1.0
	_finished = false
	_run_events = _run.events.total
	_hud.close_sheets()
	_show_stage()


## Shows the stage the run has come to, saves the run there, and ends the
## run when it is over.
func _enter_stage() -> void:
	_hud.close_sheets()
	_save_run()
	_show_stage()


func _show_stage() -> void:
	_battle_events = 0 if _run.battle == null else _run.battle.events.total
	match _run.state:
		DeckRun.State.BATTLE:
			_view.show_battle(_run.battle)
		DeckRun.State.REST:
			_view.show_rest()
		_:
			if _run.battle != null:
				_view.refresh(_run.battle)
	_hud.show_state(_run)
	if not _hud.visible:
		return
	match _run.state:
		DeckRun.State.REWARD:
			_hud.open_reward(_run)
		DeckRun.State.REST:
			_hud.open_rest(_run)
		DeckRun.State.WON, DeckRun.State.LOST:
			_finish()


func _can_act() -> bool:
	return (
		_run != null
		and _hud.visible
		and not _hud.sheet_open()
		and not _finished
		and _ending < 0.0
		and _run.state == DeckRun.State.BATTLE
		and not _run.battle.is_over()
	)


## Shows what the fight has just noted, and when it has ended waits a
## moment before what follows.
func _after() -> void:
	var battle := _run.battle
	for entry in battle.events.since(_battle_events):
		_react(entry)
	_battle_events = battle.events.total
	_view.refresh(battle)
	_hud.show_state(_run)
	if battle.is_over() and _ending < 0.0:
		_ending = 0.0 if _app.reduced_motion() else _ENDING_SECONDS


func _react(entry: Dictionary) -> void:
	match entry["kind"]:
		&"enemy_hurt":
			_view.hit_enemy(entry["enemy"])
			_feel.cue(SoundKit.PLACE, Haptics.Kind.LIGHT)
		&"enemy_fell":
			_feel.cue(SoundKit.SELECT, Haptics.Kind.MEDIUM)
		&"blocked":
			_feel.cue(SoundKit.TAP)
		&"hurt":
			if entry["amount"] > 0:
				_view.hit_player()
				_feel.cue(SoundKit.ERROR, Haptics.Kind.HEAVY)
				_feel.jolt(_camera, 0.18)


## Takes in a fight that has ended, and shows what follows it.
func _settle() -> void:
	_ending = -1.0
	_run.settle()
	if _run.state == DeckRun.State.REWARD:
		_feel.cue(SoundKit.SUCCESS, Haptics.Kind.SUCCESS)
	_show_stage()


## Shows the results, once, and forgets the saved run.
func _finish() -> void:
	if _finished or _run == null:
		return
	_finished = true
	_ending = -1.0
	_hud.close_sheets()
	_forget_save()
	var won := _run.state == DeckRun.State.WON
	var reached := _run.stage + 1
	_app.track(
		GameApp.GAME_FINISHED,
		{"won": won, "stage": reached, "health": _run.health, "deck": _run.deck.size()}
	)
	_feel.cue(SoundKit.FINISH if won else SoundKit.ERROR, Haptics.Kind.SUCCESS)
	var lines := PackedStringArray()
	if won:
		lines.append(tr("Every stage cleared, with %d health left.") % _run.health)
		_app.record(BEST_HEALTH, _run.health)
	else:
		lines.append(tr("You fell at stage %d of %d.") % [reached, _run.stage_count()])
	var best := Bests.line(_app.record(BEST_STAGE, reached if not won else _run.stage_count()))
	if not best.is_empty():
		lines.append(best)
	lines.append(tr("%d fights won with a deck of %d cards.") % [_run.fights_won, _run.deck.size()])
	lines.append(tr("Delve %d") % _run.run_seed)
	_shell.show_results("The delve is done" if won else "You fell", "\n".join(lines))


func _save_run() -> void:
	if _run == null or _run.is_over():
		return
	var outcome := _app.write_game(RUN_SLOT, _run.to_dictionary())
	_has_save = outcome.is_ok()
	if outcome.is_failure() and outcome.code() != &"saving_off":
		push_warning("Run not saved (%s): %s" % [outcome.code(), outcome.message()])


func _forget_save() -> void:
	_app.erase_game(RUN_SLOT)
	_has_save = false


## Sound, vibration and graphics are handled by the app; this is what only
## this game knows how to do.
func _on_setting_changed(key: StringName, value: Variant) -> void:
	if key == Feel.REDUCED_MOTION:
		_view.still = value


func _on_sheet_shown(open: bool) -> void:
	_shell.pause_button_shown = not open
	# Closing the deck brings back whatever sheet it was opened over.
	if not open and _run != null and not _hud.sheet_open() and _hud.visible:
		if _run.state == DeckRun.State.REST:
			_hud.open_rest(_run)
		elif _run.state == DeckRun.State.REWARD:
			_hud.open_reward(_run)


func _on_menu_entered() -> void:
	_show_hud(false)
	_hud.close_sheets()
	_shell.set_continue_available(_has_save, _START_OVER)


func _on_new_game_requested() -> void:
	start_run(-1)
	_show_hud(true)
	_save_run()
	_show_stage()
	_app.track(GameApp.GAME_STARTED)


## Takes the saved run up at the start of the stage it had reached. A
## save that cannot be read or no longer fits the game is left on disk
## and reported, and a new run begun.
func _on_continue_requested() -> void:
	var loaded := _app.read_game(RUN_SLOT)
	var restored := loaded
	if loaded.is_ok():
		restored = DeckRun.restore(_definitions, loaded.value())
	if restored.is_failure():
		push_warning("Run not loaded (%s): %s" % [restored.code(), restored.message()])
		start_run(-1)
	else:
		_use(restored.value())
	_show_hud(true)
	_show_stage()


func _show_hud(shown: bool) -> void:
	_hud.visible = shown


## What a new player is told, in the order it is told.
func _define_tips() -> void:
	var tips := _app.tips
	tips.define(&"card", "Tap a card to play it. Each one costs energy.")
	tips.define(&"intent", "Each enemy shows what it will do next. Tap one to aim at it.")
	tips.define(&"turn", "End the turn when there is no more you want to play.")
	_hud.add_child(_coach)
	_app.attach_coach(_coach, _tip_target)


## Where on the screen a tip points, or null while it does not apply.
func _tip_target(id: StringName) -> Variant:
	if not _can_act():
		return null
	match id:
		&"card":
			return _hud.hand_spot()
		&"intent":
			return _hud.enemy_spot()
		&"turn":
			return _hud.end_turn_spot()
	return null


## Text that is put together in code is put together again in a new language.
func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready() and _run != null:
		_hud.show_state(_run)
