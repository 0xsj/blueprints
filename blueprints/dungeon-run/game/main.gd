extends Node3D
## The dungeon run scene. It owns time, input, drawing and the HUD, and asks
## DungeonRun for every rule decision and KeystoneProgress for what is kept
## between runs.

const DEFINITIONS_PATH := "res://data/dungeon.json"
## Raise this and add a migration to _app.saves when the saved data changes
## shape.
const SAVE_VERSION := 1
const SAVE_SLOT := &"keystone"
## Simulation ticks per second.
const TICK_RATE := 2
const _SAVE_EVERY_TICKS := 10
const _CAMERA_SMOOTHING := 14.0
const _DEBUG_SEED := 2026
## How far the picture jolts, in metres at the camera.
const _SHAKE := 0.12
const _HARD_SHAKE := 0.22

var _definitions: DungeonDefinitions
var _progress: KeystoneProgress
## The run being played or just finished, or the one drawn behind the menu.
var _run: DungeonRun
## True while the run on show is only something to look at: nobody started
## it, so it is neither stepped nor saved.
var _preview := true
## True once the player has anything worth keeping.
var _started := false
var _dungeon := &""
var _party: Array = []
var _clock := SimClock.new(TICK_RATE)
## The section the camera was last pointed at.
var _framed_section := 0
var _coach := UiCoach.new()
@onready var _rig: OrbitCameraRig = $CameraRig
@onready var _lighting: LightingRig = $Lighting
@onready var _view: DungeonView = $Dungeon
@onready var _hud: DungeonHud = $Hud
@onready var _shell: AppShell = $Shell
@onready var _feel: Feel = $Feel
@onready var _app: GameApp = $App


func _ready() -> void:
	_hud.top_right_reserve = UiTheme.TOUCH_HEIGHT + 8
	_hud.ticks_per_second = TICK_RATE
	_lighting.apply(LightingRig.DAY)
	_lighting.set_background(Color("#252c38"))
	_rig.fill = 0.4
	# The figures keep moving to their places behind the menu.
	_view.process_mode = Node.PROCESS_MODE_ALWAYS
	_rig.tapped.connect(_on_tapped)
	_view.struck.connect(_on_struck)
	_view.fell.connect(_on_fell)
	_hud.ability_pressed.connect(_on_ability_pressed)
	_hud.advance_pressed.connect(_on_advance_pressed)
	_hud.give_up_pressed.connect(_on_give_up_pressed)
	_hud.setup_done.connect(_on_setup_done)
	_hud.setup_shown.connect(func(open: bool) -> void: _shell.pause_button_shown = not open)
	_hud.pause_pressed.connect(func() -> void: _shell.pause())
	_hud.upgrade_pressed.connect(_on_upgrade_pressed)

	var loaded := DungeonDefinitions.load_file(DEFINITIONS_PATH)
	if loaded.is_failure():
		var problems: Array = loaded.details().get("problems", [])
		push_error("%s\n%s" % [loaded.message(), "\n".join(problems)])
		_shell.visible = false
		_hud.visible = false
		return
	_definitions = loaded.value()
	_progress = KeystoneProgress.create(_definitions)
	_dungeon = _definitions.dungeon_ids[0]
	_party = _definitions.party.duplicate()
	_define_tips()
	_app.setting_changed.connect(_on_setting_changed)
	_app.music = MusicKit.DARK
	_app.start(_shell, _feel, _lighting, SAVE_VERSION)
	_shell.new_game_requested.connect(_on_new_game_requested)
	_shell.continue_requested.connect(_on_continue_requested)
	_shell.play_again_requested.connect(_open_setup)
	_shell.menu_entered.connect(_on_menu_entered)
	_shell.paused.connect(_save)

	_resume()
	if _run == null:
		_show_preview()
	_on_menu_entered()


func _process(delta: float) -> void:
	if _hud.visible:
		_hud.show_marks(_view.marks(_rig.camera))
	# The shell pauses the tree outside play, so this only runs while playing.
	if not _playing() or _hud.setup_open():
		return
	var steps := _clock.advance(delta)
	if steps == 0:
		return
	var reported_before := _run.reported
	for step in steps:
		_run.step()
		if _run.tick % _SAVE_EVERY_TICKS == 0:
			_save()
	_after_change(reported_before)


## Starts a run. A negative seed picks one from the clock.
func start_run(dungeon: StringName, level: int, party: Array, seed_value: int) -> bool:
	if _definitions == null:
		return false
	var created := DungeonRun.create(
		_definitions, dungeon, level, party, _app.new_seed(seed_value), _progress.upgrades()
	)
	if created.is_failure():
		push_warning("Run not started (%s): %s" % [created.code(), created.message()])
		return false
	_run = created.value()
	_preview = false
	_started = true
	_app.track(GameApp.GAME_STARTED, {"dungeon": dungeon, "level": level, "party": party.size()})
	_dungeon = dungeon
	_party = party.duplicate()
	_clock.reset_baseline()
	_show_run()
	_save()
	return true


## Shows a fight the suggested leader has been playing for [param ticks],
## two packs at a time, for captures.
func debug_fight(ticks: int) -> void:
	_debug_start(3)
	for tick in ticks:
		for action in 6:
			if (
				DungeonLeader.suggest(_run, 2).is_empty()
				or DungeonLeader.play(_run, 2).is_failure()
			):
				break
		_run.step()
	_view.refresh(_run)
	_view.settle()
	_refresh_hud()


## Shows a fight with a champion in it after [param ticks]: the first seed
## whose first pack holds one, for captures.
func debug_champion(ticks: int) -> void:
	_debug_start(1)
	for seed_value in 200:
		start_run(_definitions.dungeon_ids[0], 1, _definitions.party, seed_value)
		var first: Array = _run.pack(0)["enemies"]
		if first.any(func(id: int) -> bool: return _run.enemy(id)["champion"]):
			break
	_run.pull(0)
	for tick in ticks:
		_run.step()
	_view.refresh(_run)
	_view.settle()
	_refresh_hud()


## A level 1 run the suggested leader has played to its end, so a capture
## shows the results.
func debug_finish() -> void:
	_debug_start(1)
	var reported_before := _run.reported
	DungeonLeader.finish(_run, 2)
	_after_change(reported_before)


## A run that has just begun, as a new player first sees it, tips and all,
## for captures.
func debug_fresh() -> void:
	_debug_start(1)
	_app.settings.set_value(GameApp.TIPS, true)


## A fight in the second dungeon, whose name is the longer, for captures.
func debug_foundry(ticks: int) -> void:
	_app.stop_saving()
	_app.settings.set_value(GameApp.TIPS, false)
	_feel.enabled = false
	start_run(_definitions.dungeon_ids[-1], 1, _definitions.party, _DEBUG_SEED)
	_shell.start_playing()
	_show_hud(true)
	for tick in ticks:
		DungeonLeader.play(_run, 2)
		_run.step()
	_view.refresh(_run)
	_view.settle()
	_refresh_hud()


## The screen where a run is chosen, for captures.
func debug_setup() -> void:
	_app.stop_saving()
	_feel.enabled = false
	_shell.start_playing()
	_open_setup()


func _debug_start(level: int) -> void:
	_app.stop_saving()
	_app.settings.set_value(GameApp.TIPS, false)
	_feel.enabled = false
	_progress.record({"key_change": level - 1, "valor": 0})
	start_run(_definitions.dungeon_ids[0], level, _definitions.party, _DEBUG_SEED)
	_shell.start_playing()
	_show_hud(true)


## What a new player is told, in the order it is told.
func _define_tips() -> void:
	var tips := _app.tips
	tips.define(&"goal", "Kill every boss and fill the forces bar before the clock runs out.")
	tips.define(&"pull", "Tap a pack of enemies to pull it into a fight.")
	tips.define(&"ability", "Each hero has one ability. Press it when it will help most.")
	tips.define(
		&"interrupt", "A yellow bar is a cast you can stop. Tap the caster, then the lit button."
	)
	tips.define(&"advance", "Nothing bars the way now. Move on when the party is ready.")
	_hud.add_child(_coach)
	_app.attach_coach(_coach, _tip_target)


## Where on the screen a tip points, or null while it does not apply.
func _tip_target(id: StringName) -> Variant:
	if not _playing() or _hud.setup_open():
		return null
	match id:
		&"goal":
			return _hud.spot(&"forces")
		&"pull":
			if _run.in_combat():
				return null
			for index in _run.pack_count():
				var pack := _run.pack(index)
				if pack["section"] == _run.section and pack["state"] == &"waiting":
					return _on_screen(_view.enemy_top(pack["enemies"][0]))
		&"ability":
			for index in _run.hero_count():
				var hero := _run.hero(index)
				var kind: String = hero["ability"]["kind"]
				if _run.in_combat() and kind != "interrupt" and _can_use(hero):
					return _hud.spot(index)
		&"interrupt":
			return _interrupt_target()
		&"advance":
			if _hud.can_advance():
				return _hud.spot(&"advance")
	return null


func _can_use(hero: Dictionary) -> bool:
	return not hero["dead"] and hero["cooldown"] == 0


## The caster to tap, or once it is the target, the button that stops it.
func _interrupt_target() -> Variant:
	var button := DungeonRun.NONE
	for index in _run.hero_count():
		var hero := _run.hero(index)
		if hero["ability"]["kind"] == "interrupt" and _can_use(hero):
			button = index
			break
	if button == DungeonRun.NONE:
		return null
	for id in _run.engaged():
		var enemy := _run.enemy(id)
		if enemy["casting"] > 0 and enemy["interruptible"]:
			if _run.focus() == id:
				return _hud.spot(button)
			return _on_screen(_view.enemy_top(id))
	return null


## A point in the dungeon as a point on the screen, or null behind the camera.
func _on_screen(at: Vector3) -> Variant:
	if at == Vector3.ZERO or _rig.camera.is_position_behind(at):
		return null
	return _rig.camera.unproject_position(at) + Vector2(0.0, 40.0)


func _playing() -> bool:
	return _run != null and not _preview and _run.phase == DungeonRun.Phase.PLAYING and _hud.visible


## Sound, vibration and graphics are handled by the app; this is what only
## this game knows how to do.
func _on_setting_changed(key: StringName, value: Variant) -> void:
	if key == Feel.REDUCED_MOTION:
		_view.set_still(value)
		_hud.still = value
		_rig.smoothing = 0.0 if value else _CAMERA_SMOOTHING


## The menu offers Continue once the player has anything to keep.
func _on_menu_entered() -> void:
	_hud.close_setup()
	_show_hud(false)
	_save()
	_shell.set_continue_available(
		_started, "Start again from key level 1? Your key, valor and upgrades will be lost."
	)


## A new game forgets everything and goes to choose a first run.
func _on_new_game_requested() -> void:
	_progress = KeystoneProgress.create(_definitions)
	_started = true
	_dungeon = _definitions.dungeon_ids[0]
	_party = _definitions.party.duplicate()
	_show_preview()
	_open_setup()
	_save()


## Continue goes back into the run in progress, or to choose the next one.
func _on_continue_requested() -> void:
	if _run != null and not _preview and _run.phase == DungeonRun.Phase.PLAYING:
		_show_hud(true)
	else:
		_open_setup()


func _open_setup() -> void:
	_show_hud(true)
	_hud.open_setup(_definitions, _progress, _dungeon, _party)


func _on_setup_done(dungeon: StringName, level: int, party: Array) -> void:
	if start_run(dungeon, level, party, -1):
		_feel.cue(SoundKit.SELECT, Haptics.Kind.LIGHT)
		_hud.close_setup()
	else:
		_feel.cue(SoundKit.ERROR, Haptics.Kind.ERROR)


func _on_upgrade_pressed(upgrade_id: StringName) -> void:
	if _progress.buy_upgrade(upgrade_id).is_ok():
		_feel.cue(SoundKit.LEVEL_UP, Haptics.Kind.SUCCESS)
		_save()
	else:
		_feel.cue(SoundKit.ERROR, Haptics.Kind.ERROR)
	_hud.show_progress()


func _show_hud(shown: bool) -> void:
	_hud.visible = shown
	if shown:
		_clock.reset_baseline()


## A run nobody started, to fill the room behind the menu and the setup
## screen.
func _show_preview() -> void:
	var created := DungeonRun.create(_definitions, _dungeon, 1, _definitions.party, 0)
	if created.is_failure():
		return
	_run = created.value()
	_preview = true
	_show_run()


## Loads what was saved: the progress, and the run that was being played if
## there was one. A save that cannot be read or no longer fits the game is
## left on disk.
func _resume() -> void:
	var loaded := _app.read_game(SAVE_SLOT)
	if loaded.code() == &"save_missing":
		return
	if loaded.is_failure():
		push_warning("Save not loaded (%s): %s" % [loaded.code(), loaded.message()])
		return
	var data: Dictionary = loaded.value()
	var kept: Variant = data.get("progress")
	var restored := KeystoneProgress.restore(_definitions, kept if kept is Dictionary else {})
	if restored.is_failure():
		push_warning("Progress not loaded (%s): %s" % [restored.code(), restored.message()])
		return
	_progress = restored.value()
	_started = true
	var dungeon := StringName(str(data.get("dungeon", "")))
	if _definitions.dungeons.has(dungeon):
		_dungeon = dungeon
	var party: Variant = data.get("party")
	if party is Array and _definitions.party_is_valid(party):
		_party = party

	var saved: Variant = data.get("run")
	if not (saved is Dictionary):
		return
	var run := DungeonRun.restore(_definitions, saved)
	if run.is_failure():
		push_warning("Run not loaded (%s): %s" % [run.code(), run.message()])
		return
	var playing: DungeonRun = run.value()
	if playing.phase != DungeonRun.Phase.PLAYING:
		return
	_run = playing
	_preview = false
	_show_run()


## Writes the progress to disk, with the run while it is being played.
func _save() -> void:
	if not _started or _progress == null:
		return
	var data := {
		"progress": _progress.to_dictionary(),
		"dungeon": String(_dungeon),
		"party": _party.map(func(id: Variant) -> String: return str(id)),
	}
	if _run != null and not _preview and _run.phase == DungeonRun.Phase.PLAYING:
		data["run"] = _run.to_dictionary()
	var outcome := _app.write_game(SAVE_SLOT, data)
	if outcome.is_failure():
		push_warning("Not saved (%s): %s" % [outcome.code(), outcome.message()])


## Draws the current run from scratch and frames its room.
func _show_run() -> void:
	_view.show_run(_run)
	_frame()
	_refresh_hud()


## Points the camera at the room the party is in.
func _frame() -> void:
	_framed_section = _run.section
	var near := _view.near_end()
	# Set a little off the middle, clear of the status panel and the hero cards.
	var subject := Rect2(near.position.x - 1.0, near.position.y + 0.6, near.size.x, near.size.y)
	_rig.frame(_view.bounds(), subject, 0.0, 0.0, 46.0)


## A tap on an enemy in the fight makes it the target; a tap on one that is
## waiting pulls its pack.
func _on_tapped(screen_position: Vector2) -> void:
	if not _playing() or _hud.setup_open():
		return
	var id := _view.enemy_at(_rig.camera, screen_position)
	if id == DungeonRun.NONE:
		return
	var enemy := _run.enemy(id)
	var reported_before := _run.reported
	if enemy["engaged"]:
		_run.set_focus(id)
		_feel.cue(SoundKit.TAP, Haptics.Kind.LIGHT)
	elif _run.pull(enemy["pack"]).is_ok():
		# Whoever pulls has understood what the run is for.
		_app.complete_tip(&"goal")
		_app.complete_tip(&"pull")
		_feel.cue(SoundKit.PLACE, Haptics.Kind.MEDIUM)
		_save()
	else:
		_feel.cue(SoundKit.ERROR, Haptics.Kind.ERROR)
	_after_change(reported_before)


func _on_ability_pressed(hero_index: int) -> void:
	if not _playing():
		return
	var reported_before := _run.reported
	var kind: String = _run.hero(hero_index).get("ability", {}).get("kind", "")
	if _run.use_ability(hero_index).is_ok():
		_app.complete_tip(&"interrupt" if kind == "interrupt" else &"ability")
		if kind == "heal":
			_view.show_heal()
		_feel.cue(SoundKit.SELECT, Haptics.Kind.MEDIUM)
	else:
		_feel.cue(SoundKit.ERROR, Haptics.Kind.ERROR)
	_after_change(reported_before)


func _on_advance_pressed() -> void:
	if not _playing():
		return
	var reported_before := _run.reported
	if _run.advance().is_ok():
		_app.complete_tip(&"advance")
		_feel.cue(SoundKit.SUCCESS, Haptics.Kind.LIGHT)
		_save()
	else:
		_feel.cue(SoundKit.ERROR, Haptics.Kind.ERROR)
	_after_change(reported_before)


func _on_give_up_pressed() -> void:
	if not _playing():
		return
	var reported_before := _run.reported
	_run.give_up()
	_after_change(reported_before)


## Redraws after the run has changed, reacts to what happened, and ends the
## run when it is over.
func _after_change(reported_before: int) -> void:
	_view.refresh(_run)
	if _run.section != _framed_section:
		_frame()
	_react(reported_before)
	_refresh_hud()
	if _run.phase != DungeonRun.Phase.PLAYING:
		_finish()


## Plays a cue for the most telling thing reported since
## [param reported_before], and says what was stopped or landed.
func _react(reported_before: int) -> void:
	var kinds := {}
	for entry in _run.feed_since(reported_before):
		kinds[entry["kind"]] = true
		if entry["kind"] == &"interrupt":
			_float(tr("Stopped!"), _view.enemy_top(entry["enemy"]), true)
		elif entry["kind"] == &"death":
			_float(tr("Down!"), _view.hero_top(entry["hero"]), false)
	if kinds.has(&"wipe"):
		_feel.jolt(_rig.camera, _HARD_SHAKE)
	elif kinds.has(&"cast_lands"):
		_feel.jolt(_rig.camera, _SHAKE)
	if kinds.has(&"wipe"):
		_feel.cue(SoundKit.ERROR, Haptics.Kind.HEAVY, 0.7)
	elif kinds.has(&"death"):
		_feel.cue(SoundKit.ERROR, Haptics.Kind.HEAVY)
	elif kinds.has(&"boss_down"):
		_feel.cue(SoundKit.FINISH, Haptics.Kind.SUCCESS)
	elif kinds.has(&"interrupt") or kinds.has(&"pack_down"):
		_feel.cue(SoundKit.SUCCESS, Haptics.Kind.LIGHT)
	elif kinds.has(&"cast_lands"):
		_feel.cue(SoundKit.ERROR, Haptics.Kind.MEDIUM, 1.3)
	elif kinds.has(&"cast"):
		_feel.cue(SoundKit.TAP, Haptics.Kind.LIGHT, 1.5)


## A number over a figure whose health has just changed.
func _on_struck(at: Vector3, change: int, hero: bool) -> void:
	if not _playing() or _rig.camera.is_position_behind(at):
		return
	# Gains are good news and losses bad for a hero; for an enemy, the reverse.
	var good := change > 0 if hero else change < 0
	var label := UiParts.floating_label("%+d" % change if hero else str(-change), good, 26)
	_hud.add_child(label)
	UiParts.centre_on(label, _rig.camera.unproject_position(at))
	_feel.rise_and_fade(label)


func _on_fell(_at: Vector3, boss: bool) -> void:
	if boss:
		_feel.jolt(_rig.camera, _HARD_SHAKE)


## Takes the finished run's result into the progress and shows it.
func _finish() -> void:
	var result := _run.result()
	var before := _progress.key_level
	_progress.record(result)
	_save()
	var noted := {}
	for key: String in ["dungeon", "level", "completed", "timed", "chests", "deaths", "elapsed"]:
		noted[key] = result[key]
	_app.track(GameApp.GAME_FINISHED, noted)
	var took := "%d:%02d" % [result["elapsed"] / TICK_RATE / 60, result["elapsed"] / TICK_RATE % 60]
	var lines := PackedStringArray()
	var title := "Given up"
	if result["completed"]:
		title = "In time!" if result["timed"] else "Out of time"
		lines.append(
			(
				(
					tr("Cleared in %s with %d death.")
					if result["deaths"] == 1
					else tr("Cleared in %s with %d deaths.")
				)
				% [took, result["deaths"]]
			)
		)
	_feel.cue(SoundKit.FINISH if result["timed"] else SoundKit.ERROR, Haptics.Kind.SUCCESS)
	if _progress.key_level > before:
		lines.append(tr("Your key goes up to level %d.") % _progress.key_level)
	elif _progress.key_level < before:
		lines.append(tr("Your key drops to level %d.") % _progress.key_level)
	else:
		lines.append(tr("Your key stays at level %d.") % _progress.key_level)
	if result["valor"] > 0:
		lines.append(tr("You earn %d valor.") % result["valor"])
	_shell.show_results(title, "\n".join(lines))


## Floats a word up from a point in the dungeon.
func _float(text: String, at: Vector3, good: bool) -> void:
	if at == Vector3.ZERO or _rig.camera.is_position_behind(at):
		return
	var label := UiParts.floating_label(text, good, 34)
	_hud.add_child(label)
	UiParts.centre_on(label, _rig.camera.unproject_position(at))
	_feel.rise_and_fade(label)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready() and _run != null:
		_refresh_hud()


func _refresh_hud() -> void:
	if _run != null:
		_hud.show_run(_run)
