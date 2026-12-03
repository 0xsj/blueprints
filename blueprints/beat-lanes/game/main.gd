extends Node3D
## The beat lanes scene. It owns input, the camera, the HUD and the song's
## sound, tells the go at the song what time it is, and asks RhythmRun for
## every rule decision.

const DEFINITIONS_PATH := "res://data/rhythm.json"
## Raise this and add a migration to _app.saves when the saved data changes
## shape. A song is short and is not saved; the stars won are.
const SAVE_VERSION := 1
const PROGRESS_SLOT := &"progress"
const _CAMERA_AT := Vector3(0.0, 8.6, 7.4)
const _CAMERA_LOOKS_AT := Vector3(0.0, 0.0, -7.5)
const _CAMERA_FOV := 58.0
## Seconds the lanes are looked at before a sheet says how the song went.
const _ENDING_SECONDS := 0.8
## The keys that tap the lanes on a keyboard, left to right.
const _KEYS: Array[Key] = [KEY_D, KEY_F, KEY_J, KEY_K, KEY_L, KEY_SEMICOLON]
## The most a tap is taken to have come after the frame before it.
const _MOST_SINCE_FRAME := 0.05
const _TITLES: Array[String] = ["Out of time", "Got through it", "Well played", "Spot on"]
## A setting of this game's own: how late the player's taps arrive, in
## seconds, which is taken off each before it is judged. Taps that come
## early have it less than none.
const TAP_LATENESS := &"tap_lateness"
const _MOST_LATENESS := 0.15
## Taps this far out on average, over this many notes, are told to the
## player at the end of a song.
const _TOLD_LATENESS := 0.025
const _TOLD_NOTES := 8
const _WORDS := {
	RhythmRun.Mark.PERFECT: "Perfect",
	RhythmRun.Mark.GOOD: "Good",
	RhythmRun.Mark.MISSED: "Missed",
}
const _START_OVER := "Start again from the first song? The stars you have won will be lost."

var _definitions: RhythmDefinitions
var _run: RhythmRun
var _progress: LevelProgress
var _coach := UiCoach.new()
var _events_seen := 0
var _ending := -1.0
var _finished := false
## When the last frame was, by the engine's clock, for placing a tap
## between two frames.
var _frame_at := 0
## How far the song would have got by the frames alone.
var _by_frames := 0.0
## Plays the song by itself when set, for captures.
var _pilot: RhythmPilot
## The song's music, when music is allowed, and the songs made so far.
var _player: AudioStreamPlayer
var _streams := {}
## Whether a song's music is played: as the feel addon says, unless a
## capture asks to hear it.
var _music_allowed := Feel.MUSIC_PLAYS
## Which lane each finger, key or button now down is on.
var _down := {}
## For a capture of the music: when it last said where it had got to.
var _said_at := -1.0
var _listening := false
## The songs whose music is being made, and the one a song is waiting for.
var _making := {}
var _awaited := &""

@onready var _camera: Camera3D = $Camera
@onready var _view: RhythmView = $Lanes
@onready var _hud: RhythmHud = $Hud
@onready var _shell: AppShell = $Shell
@onready var _feel: Feel = $Feel
@onready var _lighting: LightingRig = $Lighting
@onready var _app: GameApp = $App


func _ready() -> void:
	_lighting.apply(LightingRig.DUSK)
	_lighting.set_background(Color("#1d1b2b"))
	_camera.fov = _CAMERA_FOV
	_camera.position = _CAMERA_AT
	_camera.look_at(_CAMERA_LOOKS_AT)
	_player = AudioStreamPlayer.new()
	_player.bus = SoundPlayer.MUSIC_BUS
	add_child(_player)

	var loaded := RhythmDefinitions.load_file(DEFINITIONS_PATH)
	if loaded.is_failure():
		var problems: Array = loaded.details().get("problems", [])
		_shell.visible = false
		_hud.show_error("%s\n%s" % [loaded.message(), "\n".join(problems)])
		return
	_definitions = loaded.value()
	_progress = LevelProgress.create(_definitions.song_ids())
	_view.build(_definitions.lanes)
	_hud.level_pressed.connect(start_level)
	_hud.next_pressed.connect(_on_next_pressed)
	_hud.again_pressed.connect(_on_again_pressed)
	_hud.levels_pressed.connect(_open_levels)
	_hud.pause_pressed.connect(func() -> void: _shell.pause())
	_hud.sheet_shown.connect(func(open: bool) -> void: _shell.pause_button_shown = not open)
	_define_tips()
	_app.setting_changed.connect(_on_setting_changed)
	(
		_app
		. define_setting(
			{
				"key": TAP_LATENESS,
				"kind": SettingsStore.SLIDER,
				"label": "Tap timing",
				"default": 0.0,
				"min": -_MOST_LATENESS,
				"max": _MOST_LATENESS,
				"shown": SettingsStore.MILLISECONDS,
			}
		)
	)
	_app.start(_shell, _feel, _lighting, SAVE_VERSION)
	_shell.new_game_requested.connect(_on_new_game_requested)
	_shell.continue_requested.connect(_on_continue_requested)
	_shell.menu_entered.connect(_on_menu_entered)

	_load_progress()
	# The lanes lie behind the menu, so there is always something to look at.
	_set_up(_progress.next_index())
	_on_menu_entered()


func _process(delta: float) -> void:
	# The shell pauses the tree outside play, so this only runs while playing.
	_frame_at = Time.get_ticks_usec()
	if _ending >= 0.0:
		_ending -= delta
		if _ending < 0.0:
			_finish()
	if not _can_play():
		return
	var now := _song_time(_run.time + delta)
	if _said_at >= 0.0 and now - _said_at >= 5.0:
		_said_at = now
		print("music: the song is at %.3f s by its sound, %.3f s by the frames" % [now, _by_frames])
	_by_frames += delta
	if _pilot != null:
		_pilot.play_to(_run, now)
	else:
		_run.advance_to(now)
	_after_time()


func _unhandled_input(event: InputEvent) -> void:
	if not _can_play():
		_down.clear()
		return
	var finger: Variant = null
	var lane := -1
	var pressed := false
	if event is InputEventScreenTouch:
		finger = event.index
		pressed = event.pressed
		lane = lane_at(event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		finger = &"mouse"
		pressed = event.pressed
		lane = lane_at(event.position)
	elif event is InputEventKey and not event.echo:
		lane = _KEYS.find(event.keycode)
		if lane < 0 or lane >= _definitions.lanes:
			return
		finger = event.keycode
		pressed = event.pressed
	if finger == null:
		return
	# An event comes between two frames; the song has moved on since the last.
	var since := clampf((Time.get_ticks_usec() - _frame_at) / 1000000.0, 0.0, _MOST_SINCE_FRAME)
	_run.advance_to(_song_time(_run.time + since))
	if pressed:
		_down[finger] = lane
		tap(lane)
	elif _down.has(finger):
		# The lane the finger went down on, wherever it has slid to since.
		lane = _down[finger]
		_down.erase(finger)
		if not _down.values().has(lane):
			release(lane)


## Which lane a point of the screen taps: the one whose pad is under it
## or, anywhere above or below, in line with it as the camera sees the
## floor at the pads. Off either side taps the lane at that side, so the
## whole screen is the instrument.
func lane_at(at: Vector2) -> int:
	var origin := _camera.project_ray_origin(at)
	var along := _camera.project_ray_normal(at)
	var pads := _view.pad_position(0)
	var across: Variant = Plane(Vector3.BACK, pads.z).intersects_ray(origin, along)
	if across == null:
		return (
			0 if at.x < get_viewport().get_visible_rect().size.x / 2.0 else _definitions.lanes - 1
		)
	return _view.lane_of((across as Vector3).x)


## Where on the screen a lane's pad is.
func pad_spot(lane: int) -> Vector2:
	return _camera.unproject_position(_view.pad_position(lane))


## Taps a lane, counted from 0, at the time the song has got to.
func tap(lane: int) -> void:
	if not _can_play():
		return
	_view.flash(lane)
	var struck := _run.tap(lane, _lateness())
	if struck.is_ok():
		_app.complete_tip(&"tap")
	_after_time()


## Lets go of a lane, as lifting the finger from it does.
func release(lane: int) -> void:
	if _can_play() and _run.release(lane):
		_after_time()


## Starts the song at this place in the list, if it is open.
func start_level(index: int) -> void:
	if _definitions == null or not _progress.is_open(index):
		return
	_set_up(index)
	_hud.close_sheets()
	_show_hud(true)
	_hud.say("Ready")
	_start_music()
	_app.track(GameApp.GAME_STARTED, {"song": String(_run.song["id"])})


## The first song as a new player sees it, as its first note comes, tips
## and all, for captures.
func debug_fresh() -> void:
	_debug_start(0)
	_app.settings.set_value(GameApp.TIPS, true)
	_run.advance_to(float(_run.song["notes"][0]["time"]) - 0.9)
	_after_time()


## The song at [param index] half played by a player that makes the odd
## mistake, and goes on playing, for captures.
func debug_play(index: int) -> void:
	_debug_start(index)
	_pilot = RhythmPilot.new(5, 0.07, 0.04)
	_pilot.play_to(_run, float(_run.song["seconds"]) * 0.5)
	_after_time()


## The song at [param index] with its music, played perfectly by where
## the music has got to, for hearing the two together and for checking
## that they stay together. This plays music whatever the feel addon
## says, so it is only ever asked for by name.
func debug_music(index: int) -> void:
	_music_allowed = true
	_listening = true
	_debug_start(index)
	_pilot = RhythmPilot.new()
	_said_at = 0.0
	print("music: asked for %s" % _run.song["id"])


## The list of songs with some of them played, for captures.
func debug_levels() -> void:
	_debug_start(0)
	_progress = LevelProgress.create(_definitions.song_ids())
	for index in mini(2, _definitions.songs.size()):
		_progress.record(_definitions.songs[index]["id"], 3 - index)
	_open_levels()


## The song at [param index] played to its end, for captures of the sheet.
func debug_finish(index: int) -> void:
	_debug_start(index)
	RhythmPilot.new(5, 0.07, 0.04).play(_run)
	_after_time()
	_finish()


func _debug_start(index: int) -> void:
	_app.stop_saving()
	_app.settings.set_value(GameApp.TIPS, false)
	_feel.enabled = false
	_progress = LevelProgress.create(_definitions.song_ids())
	for song: Dictionary in _definitions.songs:
		_progress.record(song["id"], 1)
	_shell.start_playing()
	start_level(clampi(index, 0, _definitions.songs.size() - 1))


## Makes a fresh go at a song and shows it.
func _set_up(index: int) -> void:
	_run = RhythmRun.create(_definitions, index)
	_events_seen = 0
	_ending = -1.0
	_finished = false
	_pilot = null
	_awaited = &""
	_down.clear()
	_by_frames = 0.0
	_said_at = -1.0
	_player.stop()
	_register_notes()
	_view.refresh(_run)
	_hud.show_state(_run)


func _can_play() -> bool:
	return (
		_run != null
		and _hud.visible
		and not _hud.sheet_open()
		and not _finished
		and not _run.is_over
		and _awaited == &""
	)


## What time it is in the song. While its music plays that is where the
## music has got to, as it is heard, so that the notes stay with it
## whatever the frames do; with no music it is [param otherwise].
func _song_time(otherwise: float) -> float:
	if not _player.playing:
		return otherwise
	var heard := _player.get_playback_position() + AudioServer.get_time_since_last_mix()
	return heard - AudioServer.get_output_latency()


## Whether a song's music is to be made and played: where it is allowed
## and can be heard. Where there is no sound to hear nothing is made,
## unless it was asked for by name: the clock of the sound runs even when
## no one can hear it.
func _music_wanted() -> bool:
	return _music_allowed and (DisplayServer.get_name() != "headless" or _listening)


## Plays the song's music from its start. If it is not made yet the song
## waits for it, and starts when it is.
func _start_music() -> void:
	if not _music_wanted():
		return
	var id: StringName = _run.song["id"]
	if _streams.has(id):
		_player.stream = _streams[id]
		_player.play()
		return
	_awaited = id
	_prepare_music(_run.song)


## Has a song's music made, away from the main thread, if it is wanted and
## not made or being made already: it takes a third of a second on a fast
## machine and more on a phone, which a song must not start with.
func _prepare_music(song: Dictionary) -> void:
	var id: StringName = song["id"]
	if not _music_wanted() or _streams.has(id) or _making.has(id):
		return
	_making[id] = true
	WorkerThreadPool.add_task(_make_music.bind(get_instance_id(), song.duplicate(true)))


## Run on a worker thread: makes a song's music and hands it to the scene
## that asked, if it is still there.
static func _make_music(asker: int, song: Dictionary) -> void:
	var began := Time.get_ticks_msec()
	var made := RhythmSong.stream(song)
	_deliver_music.call_deferred(asker, song["id"], made, Time.get_ticks_msec() - began)


static func _deliver_music(asker: int, id: StringName, made: AudioStream, took: int) -> void:
	var scene := instance_from_id(asker)
	if scene != null:
		scene.call(&"_music_made", id, made, took)


func _music_made(id: StringName, made: AudioStream, took: int) -> void:
	_making.erase(id)
	_streams[id] = made
	if _listening:
		print("music: %s made in %d ms, off the main thread" % [id, took])
	if _awaited == id:
		_awaited = &""
		if _run != null and _run.song["id"] == id and _run.time == 0.0:
			_start_music()


## Gives each lane the sound of its note in this song: a note struck is
## heard, so the player plays the tune even with the music off.
func _register_notes() -> void:
	if _feel.sounds == null:
		return
	for lane in _definitions.lanes:
		_feel.sounds.register(_note_sound(lane), RhythmSong.note_stream(_run.song, lane))


## How late the player has said their taps arrive.
func _lateness() -> float:
	var set_to: Variant = _app.settings.value(TAP_LATENESS)
	return clampf(set_to, -_MOST_LATENESS, _MOST_LATENESS) if set_to is float else 0.0


static func _note_sound(lane: int) -> StringName:
	return StringName("lane_%d" % lane)


## Reads the stars the player has won. A save that cannot be read or no
## longer fits the game is left on disk and reported.
func _load_progress() -> void:
	var loaded := _app.read_game(PROGRESS_SLOT)
	if loaded.code() == &"save_missing":
		return
	var restored := loaded
	if loaded.is_ok():
		restored = LevelProgress.restore(_definitions.song_ids(), loaded.value())
	if restored.is_failure():
		push_warning("Progress not loaded (%s): %s" % [restored.code(), restored.message()])
		return
	_progress = restored.value()


func _save_progress() -> void:
	var outcome := _app.write_game(PROGRESS_SLOT, _progress.to_dictionary())
	if outcome.is_failure():
		push_warning("Progress not saved (%s): %s" % [outcome.code(), outcome.message()])


func _on_setting_changed(key: StringName, value: Variant) -> void:
	if key == Feel.REDUCED_MOTION and value is bool:
		_view.still = value


func _on_menu_entered() -> void:
	_show_hud(false)
	_hud.close_sheets()
	_player.stop()
	_shell.set_continue_available(_progress.cleared() > 0, _START_OVER)
	if _run != null and (_run.time > 0.0 or _run.is_over):
		_set_up(_progress.next_index())


## A new game forgets the stars won and begins at the list of songs.
func _on_new_game_requested() -> void:
	_progress = LevelProgress.create(_definitions.song_ids())
	_save_progress()
	_show_hud(true)
	_open_levels()


func _on_continue_requested() -> void:
	_show_hud(true)
	_open_levels()


func _open_levels() -> void:
	_player.stop()
	# The songs that can be chosen have their music made while the list is read.
	for index in _definitions.songs.size():
		if _progress.is_open(index):
			_prepare_music(_definitions.songs[index])
	_hud.open_levels(_definitions.songs, _progress)


func _on_next_pressed() -> void:
	start_level(mini(_run.song_index + 1, _definitions.songs.size() - 1))


func _on_again_pressed() -> void:
	start_level(_run.song_index)


func _show_hud(shown: bool) -> void:
	_hud.visible = shown


## What a new player is told.
func _define_tips() -> void:
	_app.tips.define(&"tap", "Tap a lane as its note reaches the line. Any height will do.")
	_hud.add_child(_coach)
	_app.attach_coach(_coach, _tip_target)


## Where on the screen a tip points, or null while it does not apply.
func _tip_target(id: StringName) -> Variant:
	if id != &"tap" or not _can_play():
		return null
	return pad_spot(0)


## Shows what the time just gone by did, and ends the song when it is over.
func _after_time() -> void:
	for entry in _run.events.since(_events_seen):
		_react(entry)
	_events_seen = _run.events.total
	_view.refresh(_run)
	_hud.show_state(_run)
	if _run.is_over and _ending < 0.0 and not _finished:
		_ending = 0.0 if _app.reduced_motion() else _ENDING_SECONDS


func _react(entry: Dictionary) -> void:
	match entry["kind"]:
		&"struck":
			_hud.say(_WORDS[entry["mark"]])
			_view.burst(entry["lane"])
			var perfect: bool = entry["mark"] == RhythmRun.Mark.PERFECT
			_feel.cue(_note_sound(entry["lane"]), Haptics.Kind.LIGHT if perfect else -1)
		&"missed":
			_hud.say(_WORDS[RhythmRun.Mark.MISSED])
		&"held":
			_hud.say("Held")
			_view.burst(entry["lane"])
			_feel.cue(SoundKit.SELECT, Haptics.Kind.LIGHT)
		&"dropped":
			_hud.say("Let go")
		&"stray":
			_feel.cue(SoundKit.ERROR)


## Says how the song went, once, and keeps the stars.
func _finish() -> void:
	if _finished or _run == null:
		return
	_finished = true
	_ending = -1.0
	_player.stop()
	var id: StringName = _run.song["id"]
	var stars := _run.stars()
	var percent := int(round(_run.accuracy() * 100.0))
	(
		_app
		. track(
			GameApp.GAME_FINISHED,
			{
				"song": String(id),
				"stars": stars,
				"accuracy": percent,
				"score": _run.score,
				"best_run": _run.best_combo,
			}
		)
	)
	var lines := PackedStringArray(
		[
			tr("In time: %d%%  ·  Score: %d") % [percent, _run.score],
			tr("Perfect %d  ·  Good %d  ·  Missed %d") % [_run.perfects, _run.goods, _run.misses],
		]
	)
	var late := _run.mean_lateness()
	if int(_run.song["holds"]) > 0:
		lines.append(tr("Held to the end: %d of %d") % [_run.holds_kept, _run.song["holds"]])
	elif absf(late) < _TOLD_LATENESS or _run.perfects + _run.goods < _TOLD_NOTES:
		lines.append(tr("Longest run: %d") % _run.best_combo)
	if absf(late) >= _TOLD_LATENESS and _run.perfects + _run.goods >= _TOLD_NOTES:
		var told := "Taps came %d ms late: see Tap timing in Settings."
		if late < 0.0:
			told = "Taps came %d ms early: see Tap timing in Settings."
		lines.append(tr(told) % int(round(absf(late) * 1000.0)))
	var last := _run.song_index >= _definitions.songs.size() - 1
	if stars == 0:
		_feel.cue(SoundKit.ERROR, Haptics.Kind.ERROR)
		lines.append(tr("Half the notes in time wins a star."))
	else:
		_feel.cue(SoundKit.FINISH, Haptics.Kind.SUCCESS)
		if _progress.record(id, stars):
			_save_progress()
		if last:
			lines.append(tr("That was the last song."))
	_hud.open_end(_TITLES[stars], "\n".join(lines), stars, stars > 0 and not last)
	if _listening:
		print(
			(
				"music: over. perfect %d, good %d, missed %d, held %d, mean lateness %d ms"
				% [
					_run.perfects,
					_run.goods,
					_run.misses,
					_run.holds_kept,
					int(round(_run.mean_lateness() * 1000.0))
				]
			)
		)


## Text that is put together in code is put together again in a new language.
func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready() and _run != null:
		_hud.show_state(_run)
