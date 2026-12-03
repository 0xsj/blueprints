class_name GameApp
extends Node
## The wiring every game needs around its own rules: launch options, the
## standard settings, saving, and keeping sound, vibration, motion and
## graphics in step with what the player chose. Add one to the game's scene
## and call [method start] once. The contract is contracts/behavior/app.md.

## A setting changed, or was applied for the first time at start.
signal setting_changed(key: StringName, value: Variant)
## Something worth noting happened: see [method track].
signal tracked(event: StringName, details: Dictionary)

## Events every game reports through [method track].
const APP_STARTED := &"app_started"
const GAME_STARTED := &"game_started"
const GAME_FINISHED := &"game_finished"
const TIP_DONE := &"tip_done"
## Reported by the app itself when the player is given what an offer
## promised, with the offer's id and kind.
const OFFER_TAKEN := &"offer_taken"
## Reported when a search for earlier purchases ends, with how many were
## found that the player did not have here.
const PURCHASES_RESTORED := &"purchases_restored"
## The id of the settings button that restores purchases, and what it says.
const RESTORE := &"restore_purchases"
const RESTORE_PURCHASES := "Restore purchases"
const RESTORING := "Looking for purchases…"
const RESTORED := "Purchases restored"
const NOTHING_TO_RESTORE := "Nothing new to restore"
const _RESTORE_NOTE_SECONDS := 3.0
## An addon joins the game by having a file of this name; see AppPlugin.
const PLUGIN_FILE := "app_plugin.gd"
const _ADDONS := "res://addons"

## The setting, offered in debug builds only, that shows the frame meter.
const FRAME_TIME := &"frame_time"
## The setting that shows tips to a new player. Turning it back on shows
## them all again.
const TIPS := &"tips"
const _TIPS_SLOT := &"tips"
const _BESTS_SLOT := &"bests"
## Reported when a result beats the player's best, with what it was a best
## at and the result. The first result of a kind is not reported.
const NEW_BEST := &"new_best"
const _REPORT_AFTER_SECONDS := 10.0
## Frames the scene is given to finish setting up before --show is carried
## out, as a capture gives it before its own call.
const _SHOW_AFTER_FRAMES := 5

var options := LaunchOptions.new()
## Set to a PackedStringArray before [method start] to use those arguments
## in place of the command line's, as a test does to turn saving off.
var launch_arguments: Variant = null
var settings := SettingsStore.new()
var saves: SaveStore
## What a new player is told once. Define them before [method start].
var tips := Tips.new()
## What the game would give for an advert watched or a payment. Define them
## before [method start]; a module decides whether any can be taken.
var offers := Offers.new()
## The best result at each thing the game keeps score of. Define them before
## [method start], which loads them; hand results in with [method record].
var bests := Bests.new()
## What the Restore purchases button says while it has something to report,
## and nothing otherwise.
var restore_note := ""
## The mood of the game's music, one of MusicKit's, or nothing for a game
## without any. Set it before [method start]; the settings then offer a
## music volume.
var music := &""

var _feel: Feel
var _shell: AppShell
var _lighting: LightingRig
var _started := false
var _languages: Array[String] = []
var _meter := FrameMeter.new()
var _meter_label: Label
var _coach: UiCoach
var _tip_target: Callable
var _tips_were_off := false


## Adds a setting of the game's own beside the standard ones. Call before
## [method start]. The description is the same as SettingsStore.define takes.
func define_setting(description: Dictionary) -> bool:
	return settings.define(description)


## Sets everything up: reads the launch options, defines the sound, vibration,
## motion and graphics settings, gives the shell its title and settings, loads
## saved settings and applies them all. [param save_version] is the version of
## the game's own save data. An empty [param title] uses the project's name.
func start(
	shell: AppShell,
	feel: Feel,
	lighting: LightingRig = null,
	save_version: int = 1,
	title: String = ""
) -> void:
	if _started:
		return
	_started = true
	_feel = feel
	_shell = shell
	_lighting = lighting
	if launch_arguments is PackedStringArray:
		options = LaunchOptions.parse(launch_arguments)
	else:
		options = LaunchOptions.from_command_line()
	saves = SaveStore.new(save_version)
	for entry in Feel.SETTINGS:
		settings.define(entry)
		if entry["key"] == Feel.SFX_VOLUME and MusicKit.has_mood(music):
			settings.define(Feel.MUSIC_SETTING)
	settings.define(Quality.SETTING)
	settings.define(TextSize.SETTING)
	_languages = Languages.find()
	if OS.is_debug_build() and not Engine.is_editor_hint() and launch_arguments == null:
		# One line in a debug build's log, for when a device shows the wrong
		# language: what the game offers and what the device asked for.
		print(
			(
				"languages: offers %s, device %s (%s), files in res://locale %s"
				% [
					_languages,
					OS.get_locale(),
					OS.get_locale_language(),
					DirAccess.get_files_at(Languages.GAME_DIRECTORY)
				]
			)
		)
	if not _languages.is_empty():
		Languages.load_all(_languages)
		settings.define(Languages.setting(_languages))
	for path in plugin_paths():
		var plugin: Variant = (load(path) as GDScript).new()
		if plugin is AppPlugin:
			add_child(plugin)
			plugin.attach(self)
		elif plugin is Node:
			plugin.free()
	if not tips.pending().is_empty():
		settings.define_toggle(TIPS, "Show tips", true)
		if options.saving and saves.has(_TIPS_SLOT):
			var kept := saves.read(_TIPS_SLOT)
			if kept.is_ok():
				tips.restore(kept.value()["data"].get("done"))
	load_bests()
	if OS.is_debug_build():
		settings.define_toggle(FRAME_TIME, "Show frame time", options.show_frame_time)
	settings.changed.connect(_apply)
	var shown_title := title
	if shown_title.is_empty():
		shown_title = ProjectSettings.get_setting("application/config/name", "")
	shell.setup(shown_title, settings, saves if options.saving else null)
	shell.settings_action_pressed.connect(_on_settings_action)
	# The shell is silent by itself; its buttons click through the game's feel.
	shell.control_used.connect(feel.cue.bind(SoundKit.TAP, Haptics.Kind.LIGHT))
	# Paused, the music steps back; it comes forward when play goes on or
	# the player leaves for the menu.
	shell.paused.connect(feel.soften_music.bind(true))
	shell.resumed.connect(feel.soften_music.bind(false))
	shell.menu_entered.connect(feel.soften_music.bind(false))
	offers.changed.connect(_show_restore)
	_show_restore()
	for key in settings.keys():
		_apply(key, settings.value(key))
	if MusicKit.has_mood(music):
		feel.play_music(music)
	track(APP_STARTED)
	if not options.show_method.is_empty() and launch_arguments == null:
		_show_soon()
	if OS.is_debug_build() and launch_arguments == null:
		# One line in the device log, once the frame rate has settled.
		get_tree().create_timer(_REPORT_AFTER_SECONDS, true).timeout.connect(
			func() -> void: print("graphics: ", Quality.report())
		)


## Carries out the --show launch option on [param scene], the game's scene:
## calls the debug_ method it named. False, with nothing called, in a release
## build, when nothing was asked for, or when the scene has no such method.
func show_requested(scene: Node) -> bool:
	if not OS.is_debug_build() or options.show_method.is_empty() or scene == null:
		return false
	if not scene.has_method(options.show_method):
		print("--show: the scene has no method '%s'" % options.show_method)
		return false
	if options.show_argument == null:
		scene.call(options.show_method)
	else:
		scene.call(options.show_method, options.show_argument)
	return true


func _show_soon() -> void:
	for frame in _SHOW_AFTER_FRAMES:
		await get_tree().process_frame
	show_requested(get_parent())


## The plugin scripts found in the addons directory, in addon order.
static func plugin_paths(addons: String = _ADDONS) -> PackedStringArray:
	var found := PackedStringArray()
	var names := DirAccess.get_directories_at(addons)
	names.sort()
	for addon in names:
		var path := "%s/%s/%s" % [addons, addon, PLUGIN_FILE]
		if ResourceLoader.exists(path, "Script"):
			found.append(path)
	return found


## Says that something worth noting happened, for whatever is listening: an
## analytics plugin, a test, nothing at all. The game goes on the same
## either way. [param details] should be a few plain values.
func track(event: StringName, details: Dictionary = {}) -> void:
	if event != &"":
		tracked.emit(event, details)


## Has the tips shown by [param coach]. Every frame the first tip not yet
## done for which [param target_of] gives a place on the screen is pointed
## out there; it is called with a tip's id and returns a Vector2, or
## anything else while that tip does not apply. Pressing OK on a tip marks
## it done.
func attach_coach(coach: UiCoach, target_of: Callable) -> void:
	_coach = coach
	_tip_target = target_of
	coach.dismissed.connect(complete_tip)


## Marks a tip as done, for good. Call it when the player has done what the
## tip was about, whether or not it was showing.
func complete_tip(id: StringName) -> void:
	if tips.complete(id):
		_save_tips()
		track(TIP_DONE, {"tip": String(id)})


## Takes the saved bests back. [method start] does this; it is here for a
## game that defines what it keeps the best of only later.
func load_bests() -> void:
	if not options.saving or saves == null or not saves.has(_BESTS_SLOT):
		return
	var kept := saves.read(_BESTS_SLOT)
	if kept.is_ok():
		bests.restore(kept.value()["data"].get("bests"))


## Hands in a result for something the game keeps the best of, saves it when
## it is a new best, and returns what Bests.submit does. Bests.line turns
## that into a line for the results screen.
func record(id: StringName, value: int) -> Dictionary:
	var result := bests.submit(id, value)
	if not result.get("new_best", false):
		return result
	if not result["first"]:
		track(NEW_BEST, {"best": String(id), "value": result["value"]})
	if options.saving and saves != null:
		var saved := saves.write(_BESTS_SLOT, {"bests": bests.to_dictionary()})
		if saved.is_failure():
			push_warning("Bests not saved (%s): %s" % [saved.code(), saved.message()])
	return result


func _save_tips() -> void:
	if not options.saving or saves == null:
		return
	var saved := saves.write(_TIPS_SLOT, {"done": tips.to_array()})
	if saved.is_failure():
		push_warning("Tips not saved (%s): %s" % [saved.code(), saved.message()])


## Whether tips are being shown at all.
func tips_on() -> bool:
	return settings.value(TIPS) == true


## The seed for a new game. See LaunchOptions.seed_for.
func new_seed(requested: int = -1) -> int:
	return options.seed_for(requested, LaunchOptions.clock_seed())


func reduced_motion() -> bool:
	return settings.value(Feel.REDUCED_MOTION) == true


## Stops loading and saving for the rest of the session, for automated runs.
func stop_saving() -> void:
	options.saving = false


## Saves the game's own data. Succeeds without writing when saving is off.
func write_game(slot: StringName, data: Dictionary) -> Outcome:
	if not options.saving or saves == null:
		return Outcome.success()
	return saves.write(slot, data)


## Loads the game's own data: the saved dictionary, migrated to the current
## version. Fails with [code]save_missing[/code] when there is nothing to
## load or saving is off.
func read_game(slot: StringName) -> Outcome:
	if not options.saving or saves == null or not saves.has(slot):
		return Outcome.failure(&"save_missing", "There is no saved game.")
	var loaded := saves.read(slot)
	if loaded.is_failure():
		return loaded
	return Outcome.success(loaded.value()["data"])


## Removes the game's own save. Succeeds without doing anything when saving
## is off.
func erase_game(slot: StringName) -> Outcome:
	if not options.saving or saves == null:
		return Outcome.success()
	return saves.erase(slot)


func _init() -> void:
	# Frames are measured on the menu and the pause screen too.
	process_mode = Node.PROCESS_MODE_ALWAYS
	offers.taken.connect(_on_offer_taken)


## Looks for what the player bought once before, as the Restore purchases
## button does. Returns false when there is nothing to ask or a purchase is
## under way. The button says what is happening and then what was found.
func restore_purchases() -> bool:
	if not offers.restorable() or offers.busy():
		return false
	restore_note = RESTORING
	_show_restore()
	if offers.restore(_on_restored):
		return true
	clear_restore_note()
	return false


## Puts the Restore purchases button back to what it usually says.
func clear_restore_note() -> void:
	restore_note = ""
	_show_restore()


func _on_restored(found: int) -> void:
	restore_note = RESTORED if found > 0 else NOTHING_TO_RESTORE
	track(PURCHASES_RESTORED, {"found": found})
	_show_restore()
	if is_inside_tree():
		get_tree().create_timer(_RESTORE_NOTE_SECONDS, true).timeout.connect(_forget_note)


func _forget_note() -> void:
	if restore_note != RESTORING:
		clear_restore_note()


func _on_settings_action(id: StringName) -> void:
	if id == RESTORE:
		restore_purchases()


## Shows the Restore purchases button in the settings only while there is a
## store and something that is bought once.
func _show_restore() -> void:
	if _shell == null:
		return
	if not offers.restorable():
		_shell.set_settings_action(RESTORE, "")
	elif not restore_note.is_empty():
		_shell.set_settings_action(RESTORE, restore_note, false)
	else:
		_shell.set_settings_action(RESTORE, RESTORE_PURCHASES, not offers.busy())


func _on_offer_taken(id: StringName, kind: Offers.Kind) -> void:
	track(OFFER_TAKEN, {"offer": String(id), "kind": Offers.KIND_NAMES[kind]})


func _process(delta: float) -> void:
	if _meter_label != null and _meter.add(delta):
		_meter_label.text = _meter.text()
	_point_out()


## Shows the tip that applies now, or none.
func _point_out() -> void:
	if _coach == null or not _tip_target.is_valid():
		return
	# Only while the game itself is on show: not over the menu, the pause
	# screen or the results.
	var playing := _shell != null and _shell.flow.screen == ShellFlow.Screen.PLAYING
	if playing and tips_on():
		for id in tips.pending():
			var target: Variant = _tip_target.call(id)
			if target is Vector2:
				_coach.show_tip(id, tips.text(id), target)
				return
	_coach.hide_tip()


## Shows or hides the frame meter: one small line at the top of the screen,
## above everything else.
func _show_meter(shown: bool) -> void:
	if not shown:
		if _meter_label != null:
			_meter_label.get_parent().get_parent().queue_free()
			_meter_label = null
		return
	if _meter_label != null:
		return
	_meter.reset()
	var layer := CanvasLayer.new()
	layer.layer = 50
	add_child(layer)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(margin)
	SafeArea.follow(margin, 4)
	_meter_label = Label.new()
	_meter_label.text = _meter.text()
	_meter_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_meter_label.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_meter_label.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_meter_label.add_theme_font_size_override("font_size", 20)
	_meter_label.add_theme_color_override("font_color", Color.WHITE)
	_meter_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_meter_label.add_theme_constant_override("outline_size", 8)
	margin.add_child(_meter_label)


func _apply(key: StringName, value: Variant) -> void:
	if key == FRAME_TIME:
		_show_meter(value == true)
	if key == TIPS:
		# Turning tips back on shows them all again.
		if value == true and _tips_were_off:
			tips.reset()
			_save_tips()
		_tips_were_off = value != true
	if key == Feel.REDUCED_MOTION and _coach != null:
		_coach.still = value == true
	if _feel != null:
		_feel.apply_setting(key, value)
	if key == Languages.SETTING and value is String:
		# A language asked for on the command line holds for the whole run.
		Languages.apply(options.language if not options.language.is_empty() else value, _languages)
	if key == TextSize.KEY:
		# A size asked for on the command line holds for the whole run.
		TextSize.apply(options.text_size if not options.text_size.is_empty() else value, self)
	if key == Quality.SETTING["key"] and value is String:
		Quality.apply(Quality.resolve(value), get_viewport(), _lighting)
	setting_changed.emit(key, value)
