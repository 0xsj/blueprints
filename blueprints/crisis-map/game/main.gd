extends Node3D
## The crisis map scene. It owns time, input, drawing and the HUD, and asks
## CrisisGame for every rule decision.

const DEFINITIONS_PATH := "res://data/crisis.json"
## Raise this and add a migration to _app.saves when the saved data changes
## shape.
const SAVE_VERSION := 1
const SAVE_SLOT := &"season"
## What the best of is kept between games.
const BEST_VALUE := &"value_saved"
## Simulation ticks per second at normal speed.
const TICK_RATE := 2
const _SAVE_EVERY_TICKS := 10
const _CAMERA_SMOOTHING := 14.0
## No more words than this float up at once, however fast time is running.
const _MOST_WORDS := 3

var _definitions: CrisisDefinitions
var _game: CrisisGame
var _clock := SimClock.new(TICK_RATE)
var _speed := 1.0
var _selected := HexMap.NONE
## How much of the feed has already been reacted to.
var _seen := 0
var _coach := UiCoach.new()
@onready var _rig: OrbitCameraRig = $CameraRig
@onready var _lighting: LightingRig = $Lighting
@onready var _view: CrisisMapView = $Map
@onready var _hud: CrisisHud = $Hud
@onready var _shell: AppShell = $Shell
@onready var _feel: Feel = $Feel
@onready var _app: GameApp = $App


func _ready() -> void:
	_lighting.apply(LightingRig.GOLDEN)
	_rig.tapped.connect(_on_tapped)
	_hud.speed_chosen.connect(_on_speed_chosen)
	_hud.action_pressed.connect(_on_action_pressed)
	_hud.upgrade_pressed.connect(_on_upgrade_pressed)
	_hud.upgrades_opened.connect(_refresh_hud)
	_hud.upgrades_opened.connect(func() -> void: _app.complete_tip(&"upgrades"))
	_hud.region_closed.connect(_select.bind(HexMap.NONE))
	_hud.season_chosen.connect(_on_season_chosen)

	var loaded := CrisisDefinitions.load_file(DEFINITIONS_PATH)
	if loaded.is_failure():
		var problems: Array = loaded.details().get("problems", [])
		push_error("%s\n%s" % [loaded.message(), "\n".join(problems)])
		_shell.visible = false
		_hud.visible = false
		return
	_definitions = loaded.value()
	_define_tips()
	_app.bests.define(BEST_VALUE, "Most value saved")
	_app.setting_changed.connect(_on_setting_changed)
	_app.music = MusicKit.TENSE
	_app.start(_shell, _feel, _lighting, SAVE_VERSION)
	_shell.new_game_requested.connect(_on_new_game_requested)
	_shell.continue_requested.connect(_show_hud.bind(true))
	_shell.play_again_requested.connect(_on_new_game_requested)
	_shell.menu_entered.connect(_on_menu_entered)
	_shell.paused.connect(_save)

	# A map is drawn behind the menu, so there is always one to look at.
	if not _resume():
		start_season(-1)
	_on_menu_entered()


func _process(delta: float) -> void:
	# The shell pauses the tree outside play, so this only runs while playing.
	if _game == null or _game.phase != CrisisGame.Phase.PLAYING:
		return
	# Nothing burns while the player is still choosing the season.
	if _hud.season_choice_open():
		_clock.reset_baseline()
		return
	var steps := _clock.advance(delta)
	if steps == 0:
		return
	for step in steps:
		_game.step()
		if _game.tick % _SAVE_EVERY_TICKS == 0:
			_save()
	_after_change()


## Starts a new season. A negative seed picks one from the clock. With
## [param by_road] it is a dispatch season, where crews drive from a station.
func start_season(seed_value: int, by_road: bool = false) -> void:
	if _definitions == null:
		return
	_game = CrisisGame.create(_definitions, _app.new_seed(seed_value), by_road)
	_show_season()
	_save()


## The same as debug_autoplay in a dispatch season, so a capture shows
## crews on the road.
func debug_dispatch(ticks: int) -> void:
	_autoplay(ticks, true)


## Shows the choice a new season begins with.
func debug_choice() -> void:
	_app.stop_saving()
	_shell.start_playing()
	_on_new_game_requested()


## Runs the season for [param ticks] with crews sent to the hottest fires, so
## a capture shows fires, crews and burned ground.
func debug_autoplay(ticks: int) -> void:
	_autoplay(ticks, false)


func _autoplay(ticks: int, by_road: bool) -> void:
	_app.stop_saving()
	_app.settings.set_value(GameApp.TIPS, false)
	_feel.enabled = false
	start_season(2026, by_road)
	_shell.start_playing()
	_show_hud(true)
	for tick in ticks:
		if _game.phase != CrisisGame.Phase.PLAYING:
			break
		var hottest := HexMap.NONE
		for index in _game.map.size():
			var region := _game.region(index)
			if (
				region["burning"]
				and (hottest == HexMap.NONE or region["heat"] > _game.region(hottest)["heat"])
			):
				hottest = index
		if hottest != HexMap.NONE and _game.free_crews() > 0:
			_game.assign_crew(hottest)
		_game.step()
	_after_change()
	for index in _game.map.size():
		if _game.region(index)["burning"]:
			_select(index)
			break


## Runs the season for [param ticks] with nobody fighting the fires, so a
## capture shows flames, smoke and burned ground.
func debug_unattended(ticks: int) -> void:
	_app.stop_saving()
	_app.settings.set_value(GameApp.TIPS, false)
	_feel.enabled = false
	start_season(2026)
	_shell.start_playing()
	_show_hud(true)
	_clock.paused = true
	for tick in ticks:
		_game.step()
	_view.refresh(_game)
	_refresh_hud()
	for index in _game.map.size():
		if _game.region(index)["burning"]:
			_select(index)
			break


## The unattended season with every kind of moment showing at once, so a
## capture can catch what is otherwise gone in half a second.
func debug_moments(ticks: int) -> void:
	debug_unattended(ticks)
	var burning: Array[int] = []
	for index in _game.map.size():
		if _game.region(index)["burning"]:
			burning.append(index)
	var kinds: Array[StringName] = [&"ignition", &"out", &"town_lost"]
	for at in mini(burning.size(), kinds.size()):
		_view.show_event(kinds[at], burning[at])
	if burning.size() > 1:
		_float(tr("Out!"), burning[1], true)
	if burning.size() > 2:
		_float(tr("Town lost"), burning[2], false)
	if not burning.is_empty():
		_view.show_water_drop(burning[-1])


## Sound, vibration and graphics are handled by the app; this is what only
## this game knows how to do.
func _on_setting_changed(key: StringName, value: Variant) -> void:
	if key == Feel.REDUCED_MOTION:
		_view.set_still(value)
		_rig.smoothing = 0.0 if value else _CAMERA_SMOOTHING
		if _game != null:
			_view.refresh(_game)


## The menu offers Continue only for a season that has begun and not ended.
func _on_menu_entered() -> void:
	_hud.close_season_choice()
	_show_hud(false)
	_shell.set_continue_available(
		_has_progress(), "Start a new season? The current one will be lost."
	)


## A new season begins with a choice of how its crews travel.
func _on_new_game_requested() -> void:
	_show_hud(true)
	_hud.hide_region()
	_hud.close_upgrades()
	_hud.open_season_choice()


## An untouched season of the kind chosen is played as it is; anything else
## is replaced.
func _on_season_chosen(by_road: bool) -> void:
	var untouched := _game.phase == CrisisGame.Phase.PLAYING and _game.tick == 0
	if not untouched or _game.dispatch != by_road:
		start_season(-1, by_road)
	_clock.reset_baseline()
	# Reported when a player begins, not for the map behind the menu.
	_app.track(GameApp.GAME_STARTED, {"by_road": by_road})


func _has_progress() -> bool:
	return _game.phase == CrisisGame.Phase.PLAYING and _game.tick > 0


func _show_hud(shown: bool) -> void:
	_hud.visible = shown
	if shown:
		_clock.reset_baseline()


## Continues the saved season, if there is one that can be continued. A save
## that cannot be read or no longer fits the game is left on disk.
func _resume() -> bool:
	var loaded := _app.read_game(SAVE_SLOT)
	if loaded.code() == &"save_missing":
		return false
	var restored := loaded
	if loaded.is_ok():
		restored = CrisisGame.restore(_definitions, loaded.value())
	if restored.is_failure():
		push_warning("Saved season not loaded (%s): %s" % [restored.code(), restored.message()])
		return false
	var game: CrisisGame = restored.value()
	if game.phase != CrisisGame.Phase.PLAYING:
		return false
	_game = game
	_show_season()
	return true


## Writes the season to disk, or removes the save once it is over.
func _save() -> void:
	if _game == null:
		return
	var outcome: Outcome
	if _game.phase == CrisisGame.Phase.PLAYING:
		outcome = _app.write_game(SAVE_SLOT, _game.to_dictionary())
	else:
		outcome = _app.erase_game(SAVE_SLOT)
	if outcome.is_failure():
		push_warning("Season not saved (%s): %s" % [outcome.code(), outcome.message()])


## Draws the current season from scratch and frames it.
func _show_season() -> void:
	_selected = HexMap.NONE
	_seen = _game.reported
	_speed = 1.0
	_clock.speed = _speed
	_clock.paused = false
	_view.show_game(_game)
	_hud.hide_region()
	_hud.close_upgrades()

	# North is up, so the wind arrow in the status bar matches the map.
	var area := _view.bounds()
	# The HUD's column covers the left of the screen, so the map is set a
	# little to the right of the middle.
	var subject := Rect2(area.position - Vector2(area.size.x * 0.16, 0.0), area.size)
	_rig.frame(area, subject, 0.3, 0.0, 52.0)
	_refresh_hud()


func _on_tapped(screen_position: Vector2) -> void:
	if _game == null or _hud.upgrades_open() or _hud.season_choice_open():
		return
	var ground: Variant = _rig.screen_to_ground(screen_position)
	if not (ground is Vector3):
		return
	var index := _view.region_at(ground)
	_select(index)
	if index != HexMap.NONE:
		_feel.cue(SoundKit.TAP, Haptics.Kind.LIGHT)


## What a new player is told, in the order it is told.
func _define_tips() -> void:
	var tips := _app.tips
	tips.define(&"fire", "A fire has started. Tap the burning region.")
	tips.define(&"crew", "Send a crew to fight it. Crews are few, so choose where they go.")
	tips.define(&"speed", "Time can be paused or sped up here.")
	tips.define(&"upgrades", "You can afford an upgrade.")
	_hud.add_child(_coach)
	_app.attach_coach(_coach, _tip_target)


## Where on the screen a tip points, or null while it does not apply.
func _tip_target(id: StringName) -> Variant:
	if _game == null or not _hud.visible or _hud.upgrades_open():
		return null
	if _game.phase != CrisisGame.Phase.PLAYING:
		return null
	var chosen := _game.region(_selected)
	match id:
		&"fire":
			if chosen.get("burning", false):
				return null
			for index in _game.map.size():
				if _game.region(index)["burning"]:
					return _rig.camera.unproject_position(_view.region_top(index))
		&"crew":
			if chosen.get("burning", false):
				return _hud.spot(&"assign")
		&"speed":
			if _app.tips.done(&"crew"):
				return _hud.spot(&"speed")
		&"upgrades":
			# Not before the first fire has been dealt with.
			if not _app.tips.done(&"crew"):
				return null
			for upgrade_id in _definitions.upgrade_ids:
				var upgrade := _definitions.upgrade(upgrade_id)
				var open := true
				for needed: StringName in upgrade["requires"]:
					open = open and _game.owns(needed)
				if open and not _game.owns(upgrade_id) and _game.budget >= upgrade["cost"]:
					return _hud.spot(&"upgrades")
	return null


func _select(index: int) -> void:
	_selected = index
	if _game.region(index).get("burning", false):
		_app.complete_tip(&"fire")
	_view.select(index)
	if index == HexMap.NONE:
		_hud.hide_region()
	else:
		_hud.show_region(_game, index)


func _on_speed_chosen(speed: float) -> void:
	_speed = speed
	_clock.paused = speed <= 0.0
	if speed > 0.0:
		_clock.speed = speed
		_clock.reset_baseline()
	_app.complete_tip(&"speed")
	_feel.cue(SoundKit.SELECT, Haptics.Kind.LIGHT)
	_refresh_hud()


func _on_action_pressed(action: StringName) -> void:
	if _selected == HexMap.NONE:
		return
	var outcome: Outcome
	match action:
		CrisisHud.ASSIGN:
			outcome = _game.assign_crew(_selected)
		CrisisHud.RECALL:
			outcome = _game.recall_crew(_selected)
		CrisisHud.FIREBREAK:
			outcome = _game.build_firebreak(_selected)
		CrisisHud.DROP:
			outcome = _game.water_drop(_selected)
		_:
			return
	if outcome.is_failure():
		_feel.cue(SoundKit.ERROR, Haptics.Kind.ERROR)
	else:
		if action == CrisisHud.ASSIGN:
			_app.complete_tip(&"crew")
		_feel.cue(SoundKit.PLACE, Haptics.Kind.MEDIUM)
		if action == CrisisHud.DROP:
			_view.show_water_drop(_selected)
		elif action == CrisisHud.FIREBREAK:
			_view.show_firebreak(_selected)
	_after_change()


func _on_upgrade_pressed(upgrade_id: StringName) -> void:
	if _game.buy_upgrade(upgrade_id).is_ok():
		_feel.cue(SoundKit.LEVEL_UP, Haptics.Kind.SUCCESS)
	else:
		_feel.cue(SoundKit.ERROR, Haptics.Kind.ERROR)
	_after_change()


## Redraws after the season has changed, reacts to what happened, and ends
## the season when it is over.
func _after_change() -> void:
	_view.refresh(_game)
	_react_to_feed()
	_refresh_hud()
	if _game.phase == CrisisGame.Phase.PLAYING:
		return
	_save()
	var won := _game.phase == CrisisGame.Phase.WON
	_app.track(
		GameApp.GAME_FINISHED,
		{"won": won, "score": _game.score(), "towns_lost": _game.towns_lost()}
	)
	_feel.cue(SoundKit.FINISH if won else SoundKit.ERROR, Haptics.Kind.SUCCESS)
	var lines := PackedStringArray([tr("Value saved %d") % _game.score()])
	# Only a season that was survived counts: a lost one has no score to beat.
	if won:
		var best := Bests.line(_app.record(BEST_VALUE, _game.score()))
		if not best.is_empty():
			lines.append(best)
	lines.append(tr("Towns lost %d") % _game.towns_lost())
	lines.append(tr("Season %d") % _game.run_seed)
	_shell.show_results("Season survived" if won else "Too many towns lost", "\n".join(lines))


## Shows on the map everything that has happened since last time, and plays
## a cue for the most serious of it.
func _react_to_feed() -> void:
	var fresh := _game.feed_since(_seen)
	_seen = _game.reported
	var kinds := {}
	var words := 0
	for entry in fresh:
		var kind: StringName = entry["kind"]
		var region: int = entry["region"]
		kinds[kind] = true
		_view.show_event(kind, region)
		if words >= _MOST_WORDS or not _game.map.has(region):
			continue
		if kind == &"town_lost":
			_float(tr("Town lost"), region, false)
			words += 1
		elif kind == &"out":
			_float(tr("Out!"), region, true)
			words += 1
		elif kind == &"crew_arrived":
			_float(tr("Crew here"), region, true)
			words += 1
	if kinds.has(&"town_lost"):
		_feel.jolt(_rig.camera, 0.14)
		_feel.cue(SoundKit.ERROR, Haptics.Kind.HEAVY)
	elif kinds.has(&"ignition") or kinds.has(&"spread"):
		_feel.cue(SoundKit.ERROR, Haptics.Kind.MEDIUM, 1.4)
	elif kinds.has(&"out"):
		_feel.cue(SoundKit.SUCCESS, Haptics.Kind.LIGHT)
	elif kinds.has(&"event"):
		_feel.cue(SoundKit.SELECT)


## Floats a word up from a region.
func _float(text: String, region: int, good: bool) -> void:
	var label := UiParts.floating_label(text, good)
	_hud.add_child(label)
	UiParts.centre_on(label, _rig.camera.unproject_position(_view.region_top(region)))
	_feel.rise_and_fade(label)


## Text that is put together in code is put together again in a new language.
func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready() and _game != null:
		_refresh_hud()


func _refresh_hud() -> void:
	_hud.show_state(_game, _speed)
	if _selected != HexMap.NONE:
		_hud.show_region(_game, _selected)
