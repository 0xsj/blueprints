extends Node3D
## The board game scene. It owns input, drawing, the HUD and the pace at
## which things are shown, and asks BoardGame for every rule decision.
##
## The rules act at once; the scene shows each action as a list of steps
## (dice, then the piece, then what happened) and takes no new action until
## they have played out.

const DEFINITIONS_PATH := "res://data/board.json"
## Raise this and add a migration to _app.saves when the saved data changes
## shape.
const SAVE_VERSION := 1
const SAVE_SLOT := &"game"
## What the best of is kept between games.
const BEST_WORTH := &"winning_worth"
## How long a computer player waits before each thing it does.
const BOT_PAUSE := 0.8
const _CAMERA_SMOOTHING := 14.0
const _DEMO_OPPONENTS := 2
const _DEBUG_SEED := 2026

var _definitions: BoardDefinitions
var _game: BoardGame
## True while the game on the table is only something to look at behind the
## menu: nobody has chosen it, so it is neither continued nor saved.
var _demo := true
var _steps: Array[Callable] = []
var _wait := 0.0
var _selected := BoardGame.NO_ONE
var _coach := UiCoach.new()
## True from when a piece is sent on its way until its landing has been shown.
var _moved := false
@onready var _rig: OrbitCameraRig = $CameraRig
@onready var _lighting: LightingRig = $Lighting
@onready var _view: BoardView = $Board
@onready var _hud: BoardHud = $Hud
@onready var _shell: AppShell = $Shell
@onready var _feel: Feel = $Feel
@onready var _app: GameApp = $App


func _ready() -> void:
	_lighting.apply(LightingRig.DAY)
	# The near edge of a square board looks wider than the far one, so leave
	# more room round it than a round subject needs.
	_rig.fill = 0.72
	_rig.tapped.connect(_on_tapped)
	_hud.roll_pressed.connect(_on_action_pressed.bind(&"roll"))
	_hud.power_pressed.connect(_on_action_pressed.bind(&"power"))
	_hud.accept_pressed.connect(_on_action_pressed.bind(&"accept"))
	_hud.decline_pressed.connect(_on_action_pressed.bind(&"decline"))
	_hud.space_closed.connect(_select.bind(BoardGame.NO_ONE))
	_hud.setup_done.connect(_on_setup_done)
	_hud.setup_shown.connect(func(open: bool) -> void: _shell.pause_button_shown = not open)
	_hud.pause_pressed.connect(func() -> void: _shell.pause())

	var loaded := BoardDefinitions.load_file(DEFINITIONS_PATH)
	if loaded.is_failure():
		var problems: Array = loaded.details().get("problems", [])
		push_error("%s\n%s" % [loaded.message(), "\n".join(problems)])
		_shell.visible = false
		_hud.visible = false
		return
	_definitions = loaded.value()
	_define_tips()
	_app.bests.define(BEST_WORTH, "Richest win")
	_app.setting_changed.connect(_on_setting_changed)
	_app.music = MusicKit.PLAYFUL
	_app.start(_shell, _feel, _lighting, SAVE_VERSION)
	_shell.new_game_requested.connect(_open_setup)
	_shell.play_again_requested.connect(_open_setup)
	_shell.continue_requested.connect(_show_hud.bind(true))
	_shell.menu_entered.connect(_on_menu_entered)
	_shell.paused.connect(_save)

	# A board is drawn behind the menu, so there is always one to look at.
	if not _resume():
		_show_demo()
	_on_menu_entered()


func _process(delta: float) -> void:
	# The shell pauses the tree outside play, so this only runs while playing.
	if _game == null or not _hud.visible or _hud.setup_open():
		return
	if _wait > 0.0:
		_wait -= delta
		return
	if not _steps.is_empty():
		var step: Callable = _steps.pop_front()
		step.call()
		return
	if _game.phase != BoardGame.Phase.OVER and _game.player(_game.current)["bot"]:
		_wait = BOT_PAUSE
		_steps.append(_play_for_computer)


## What a new player is told, in the order it is told.
func _define_tips() -> void:
	var tips := _app.tips
	tips.define(&"roll", "Roll to move round the board.")
	tips.define(&"buy", "Buy property and the others pay you rent when they land on it.")
	tips.define(&"power", "Your hero's power is ready. Use it instead of waiting for luck.")
	_hud.add_child(_coach)
	_app.attach_coach(_coach, _tip_target)


## Where on the screen a tip points, or null while it does not apply.
func _tip_target(id: StringName) -> Variant:
	if _game == null or _demo or not _hud.visible or _hud.setup_open() or _busy():
		return null
	if _game.phase == BoardGame.Phase.OVER or _game.player(_game.current)["bot"]:
		return null
	var deciding := _game.phase == BoardGame.Phase.DECIDE
	match id:
		&"roll":
			if not deciding:
				return _hud.spot(false)
		&"buy":
			if deciding:
				return _hud.spot(true)
		&"power":
			if not deciding and _game.power_ready():
				return _hud.spot(true)
	return null


## Starts a game with the player as [param hero] against computer players. A
## negative seed picks one from the clock.
func start_game(hero: StringName, opponents: int, seed_value: int) -> void:
	if _definitions == null:
		return
	var seed_used := _app.new_seed(seed_value)
	var created := BoardGame.create(_definitions, seed_used, _seats(hero, opponents, seed_used))
	if created.is_failure():
		push_error("Game not started (%s): %s" % [created.code(), created.message()])
		return
	_game = created.value()
	_demo = false
	_show_game()
	_save()
	_app.track(GameApp.GAME_STARTED, {"hero": hero, "opponents": opponents})


## Shows the hero picker, for captures.
func debug_setup() -> void:
	_app.stop_saving()
	_app.settings.set_value(GameApp.TIPS, false)
	_feel.enabled = false
	_shell.start_playing()
	_open_setup()


## Plays [param actions] actions of a four-player game at once, every seat by
## the computer's choices, then hands the first seat back to the player, so a
## capture shows a board in mid-game.
func debug_play(actions: int) -> void:
	_debug_start()
	for action in actions + 400:
		var players_turn := _game.current == 0 and _game.phase == BoardGame.Phase.ROLL
		if (action >= actions and players_turn) or _game.play_suggested().is_failure():
			break
	_show_game()


## Plays until the player is offered a property, so a capture shows the offer.
func debug_offer() -> void:
	_debug_start()
	for action in 400:
		if _game.phase == BoardGame.Phase.OVER:
			break
		if _game.current == 0 and _game.phase == BoardGame.Phase.DECIDE:
			break
		if _game.current == 0:
			_game.roll()
		else:
			_game.play_suggested()
	_show_game()


## Plays into a game and then shows one of every moment at once, so a
## capture can be taken of them. [param actions] is how far to play first.
func debug_moments(actions: int) -> void:
	debug_play(actions)
	var owned := BoardGame.NO_ONE
	for index in _definitions.spaces.size():
		if _game.space(index).get("owner", BoardGame.NO_ONE) != BoardGame.NO_ONE:
			owned = index
			break
	var kinds: Array[StringName] = [&"buy", &"upgrade", &"rent", &"lap", &"shield", &"power"]
	for index in kinds.size():
		var who := index % _game.player_count()
		var at: int = owned if kinds[index] == &"rent" else _game.player(who)["position"]
		_view.show_event(_game, {"kind": kinds[index], "player": who, "space": at})
	_view.show_event(_game, {"kind": &"over", "player": _game.standings()[0], "space": -1})


func _debug_start() -> void:
	_app.stop_saving()
	_app.settings.set_value(GameApp.TIPS, false)
	_feel.enabled = false
	var hero: StringName = _definitions.hero_ids[0]
	start_game(hero, BoardGame.MAX_PLAYERS - 1, _DEBUG_SEED)
	_shell.start_playing()
	_show_hud(true)


## The seats of a game: the player first, then computer players with heroes
## nobody else has while there are enough to go round.
func _seats(hero: StringName, opponents: int, seed_value: int) -> Array:
	var others: Array = []
	for id in _definitions.hero_ids:
		if id != hero:
			others.append(id)
	# The scene's own stream, so the choice does not disturb the game's dice.
	SeededRng.new(seed_value).shuffle(others)
	if others.is_empty():
		others.append(hero)
	var seats := [{"hero": hero, "bot": false}]
	for index in clampi(opponents, 1, BoardGame.MAX_PLAYERS - 1):
		seats.append({"hero": others[index % others.size()], "bot": true})
	return seats


## Sound, vibration and graphics are handled by the app; this is what only
## this game knows how to do.
func _on_setting_changed(key: StringName, value: Variant) -> void:
	if key == Feel.REDUCED_MOTION:
		_view.set_still(value)
		_rig.smoothing = 0.0 if value else _CAMERA_SMOOTHING


## The menu offers Continue only for a game the player chose that is not over.
func _on_menu_entered() -> void:
	_hud.hide_setup()
	_show_hud(false)
	if _game == null:
		return
	_shell.set_continue_available(
		not _demo and _game.phase != BoardGame.Phase.OVER,
		"Start a new game? The current one will be lost."
	)


## The current game stays as it is until the player presses Start.
func _open_setup() -> void:
	_show_hud(true)
	_hud.show_setup(_definitions)


func _on_setup_done(hero: StringName, opponents: int) -> void:
	_feel.cue(SoundKit.SELECT, Haptics.Kind.LIGHT)
	start_game(hero, opponents, -1)


func _show_hud(shown: bool) -> void:
	_hud.visible = shown


## A game nobody has chosen, to fill the table behind the menu.
func _show_demo() -> void:
	var hero: StringName = _definitions.hero_ids[0]
	var seed_used := _app.new_seed(-1)
	var created := BoardGame.create(
		_definitions, seed_used, _seats(hero, _DEMO_OPPONENTS, seed_used)
	)
	if created.is_failure():
		push_error("Board not shown (%s): %s" % [created.code(), created.message()])
		return
	_game = created.value()
	_demo = true
	_show_game()


## Continues the saved game, if there is one that can be continued. A save
## that cannot be read or no longer fits the game is left on disk.
func _resume() -> bool:
	var loaded := _app.read_game(SAVE_SLOT)
	if loaded.code() == &"save_missing":
		return false
	var restored := loaded
	if loaded.is_ok():
		restored = BoardGame.restore(_definitions, loaded.value())
	if restored.is_failure():
		push_warning("Saved game not loaded (%s): %s" % [restored.code(), restored.message()])
		return false
	var game: BoardGame = restored.value()
	if game.phase == BoardGame.Phase.OVER:
		return false
	_game = game
	_demo = false
	_show_game()
	return true


## Writes the game to disk, or removes the save once it is over.
func _save() -> void:
	if _game == null or _demo:
		return
	var outcome: Outcome
	if _game.phase == BoardGame.Phase.OVER:
		outcome = _app.erase_game(SAVE_SLOT)
	else:
		outcome = _app.write_game(SAVE_SLOT, _game.to_dictionary())
	if outcome.is_failure():
		push_warning("Game not saved (%s): %s" % [outcome.code(), outcome.message()])


## Draws the current game from scratch and frames it.
func _show_game() -> void:
	_steps.clear()
	_wait = 0.0
	_selected = BoardGame.NO_ONE
	_view.show_game(_game)
	_hud.hide_space()
	var area := _view.bounds()
	# The HUD's column covers the left of the screen, so the board is set to
	# the right of the middle.
	var subject := Rect2(area.position - Vector2(area.size.x * 0.3, 0.0), area.size)
	_rig.frame(area, subject, _view.surface_height(), 0.0, 62.0)
	_refresh_hud()
	if _game.phase == BoardGame.Phase.OVER:
		_steps.append(_show_results)


func _on_tapped(screen_position: Vector2) -> void:
	if _game == null or _hud.setup_open():
		return
	var ground: Variant = _rig.screen_to_ground(screen_position)
	if not (ground is Vector3):
		return
	var index := _view.space_at(ground)
	_select(index)
	if index != BoardGame.NO_ONE:
		_feel.cue(SoundKit.TAP, Haptics.Kind.LIGHT)


func _select(index: int) -> void:
	_selected = index
	_view.select(index)
	if index == BoardGame.NO_ONE:
		_hud.hide_space()
	else:
		_hud.show_space(_game, index)


func _busy() -> bool:
	return _wait > 0.0 or not _steps.is_empty()


## A button of the turn panel. Presses that arrive while something is still
## being shown, or when it is not the player's turn, are dropped.
func _on_action_pressed(action: StringName) -> void:
	if _game == null or _busy() or _game.phase == BoardGame.Phase.OVER:
		return
	if _game.player(_game.current)["bot"]:
		return
	_act(action)


func _play_for_computer() -> void:
	if _game.phase != BoardGame.Phase.OVER and _game.player(_game.current)["bot"]:
		_act(_game.suggest())


## Does one thing in the rules and queues the steps that show it.
func _act(action: StringName) -> void:
	var actor := _game.current
	var cash_before := _cash()
	var reported_before := _game.reported
	var outcome: Outcome
	match action:
		&"power":
			outcome = _game.use_power()
		&"roll":
			outcome = _game.roll()
		&"accept":
			outcome = _game.accept()
		&"decline":
			outcome = _game.decline()
		_:
			return
	if outcome.is_failure():
		_feel.cue(SoundKit.ERROR, Haptics.Kind.ERROR)
		_refresh_hud()
		return
	_save()
	_hud.set_busy()
	if not _game.player(actor)["bot"]:
		_app.complete_tip(&"buy" if action == &"accept" or action == &"decline" else action)

	var result: Dictionary = outcome.value() if outcome.value() is Dictionary else {}
	var count := _definitions.spaces.size()
	match action:
		&"roll":
			var dice: Array[int] = []
			dice.assign(result["dice"])
			_steps.append(_show_roll.bind(dice))
			_steps.append(
				_show_move.bind(actor, BoardLayout.path(count, result["from"], result["steps"]))
			)
		&"power":
			_feel.cue(SoundKit.LEVEL_UP, Haptics.Kind.MEDIUM)
			if result.has("space"):
				var from := _view.shown_space(actor)
				var ahead := posmod(int(result["space"]) - from, count)
				_steps.append(_show_move.bind(actor, BoardLayout.path(count, from, ahead)))
	_steps.append(_settle.bind(actor, cash_before, reported_before))


func _show_roll(dice: Array[int]) -> void:
	_wait = _view.roll_dice(dice)
	if not dice.is_empty():
		_feel.cue(SoundKit.TAP, Haptics.Kind.LIGHT)


func _show_move(player_index: int, stops: Array[int]) -> void:
	_wait = _view.move_piece(player_index, stops)
	_moved = true


## Shows where things stand once an action has played out: a piece an event
## moved goes the rest of its way first, then the board, the money and the
## HUD catch up with the rules.
func _settle(actor: int, cash_before: Array[int], reported_before: int) -> void:
	var player := _game.player(actor)
	var shown := _view.shown_space(actor)
	if not player["out"] and shown != player["position"]:
		var stops := BoardLayout.shortest_path(
			_definitions.spaces.size(), shown, player["position"]
		)
		_steps.push_front(_settle.bind(actor, cash_before, reported_before))
		_show_move(actor, stops)
		return
	_view.refresh(_game)
	if _moved:
		_moved = false
		_view.show_landing(actor)
	var cash_now := _cash()
	for index in cash_now.size():
		var change := cash_now[index] - cash_before[index]
		if change != 0:
			_float_change(index, change)
	_react(actor, reported_before)
	_refresh_hud()
	if _game.phase == BoardGame.Phase.OVER:
		_steps.append(_show_results)


## Plays a cue for the most telling thing that has just been reported.
func _react(actor: int, reported_before: int) -> void:
	var kinds := {}
	for entry in _game.feed_since(reported_before):
		kinds[entry["kind"]] = true
		_view.show_event(_game, entry)
		if entry["kind"] == &"out":
			_float_word(tr("Out!"), entry["player"])
			_feel.jolt(_rig.camera, 0.1)
	var mine: bool = not _game.player(actor)["bot"]
	if kinds.has(&"over"):
		return
	if kinds.has(&"out") or kinds.has(&"sale"):
		_feel.cue(SoundKit.ERROR, Haptics.Kind.HEAVY)
	elif kinds.has(&"buy") or kinds.has(&"upgrade"):
		_feel.cue(SoundKit.PLACE, Haptics.Kind.MEDIUM)
	elif kinds.has(&"rent") or kinds.has(&"tax"):
		_feel.cue(SoundKit.ERROR if mine else SoundKit.SELECT, Haptics.Kind.MEDIUM if mine else -1)
	elif kinds.has(&"lap") or kinds.has(&"event") or kinds.has(&"shield"):
		_feel.cue(SoundKit.SUCCESS, Haptics.Kind.LIGHT if mine else -1)


func _show_results() -> void:
	_save()
	var first := _game.winner()
	var winner := _game.player(first)
	var won: bool = not winner.get("bot", true)
	_app.track(GameApp.GAME_FINISHED, {"won": won, "rounds": _game.round_number})
	_feel.cue(SoundKit.FINISH if won else SoundKit.ERROR, Haptics.Kind.SUCCESS)
	var lines := PackedStringArray()
	var place := 1
	for index in _game.standings():
		var player := _game.player(index)
		var note := tr("out") if player["out"] else str(player["worth"])
		lines.append("%d. %s  %s" % [place, tr(player["name"]), note])
		place += 1
	# A win is measured by what the player was worth at the end of it.
	if won:
		var best := Bests.line(_app.record(BEST_WORTH, winner["worth"]))
		if not best.is_empty():
			lines.append(best)
	var title := tr("You win") if won else tr("%s wins") % tr(winner.get("name", ""))
	_shell.show_results(title, "\n".join(lines))


func _cash() -> Array[int]:
	var amounts: Array[int] = []
	for index in _game.player_count():
		amounts.append(_game.player(index)["cash"])
	return amounts


## Floats a gain or loss above a player's piece.
func _float_change(player_index: int, change: int) -> void:
	var label := UiParts.floating_label("%+d" % change, change > 0)
	_hud.add_child(label)
	UiParts.centre_on(label, _rig.camera.unproject_position(_view.piece_top(player_index)))
	_feel.rise_and_fade(label)


## Floats a word above a player's piece.
func _float_word(text: String, player_index: int) -> void:
	var label := UiParts.floating_label(text, false)
	_hud.add_child(label)
	var above := _view.piece_top(player_index) + Vector3(0.0, 0.5, 0.0)
	UiParts.centre_on(label, _rig.camera.unproject_position(above))
	_feel.rise_and_fade(label)


## Text that is put together in code is put together again in a new language.
func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready() and _game != null:
		_refresh_hud()


func _refresh_hud() -> void:
	_hud.show_state(_game, _busy())
	if _selected != BoardGame.NO_ONE:
		_hud.show_space(_game, _selected)
