class_name Feel
extends Node
## One place for feedback: sound, vibration and motion, each following the
## player's settings. Add it to the scene and call [method cue] when something
## happens. The contract is contracts/behavior/feel.md.

## A cue was asked for, whether or not it could be heard: with
## [member enabled] off it is still reported, so a test can listen.
signal cued(sound_name: StringName)
## The music wanted changed: a mood of MusicKit, or nothing for none. It is
## reported whether or not anything can be heard.
signal music_changed(mood: StringName)

const SFX_VOLUME := &"sfx_volume"
const MUSIC_VOLUME := &"music_volume"
const HAPTICS := &"haptics"
const REDUCED_MOTION := &"reduced_motion"

## The settings this node understands, ready to define on a settings store.
## Music volume is listed separately because a game without music should not
## offer it.
const SETTINGS: Array[Dictionary] = [
	{"key": SFX_VOLUME, "kind": &"slider", "label": "Sound", "default": 0.8},
	{"key": HAPTICS, "kind": &"toggle", "label": "Vibration", "default": true},
	{"key": REDUCED_MOTION, "kind": &"toggle", "label": "Reduce motion", "default": false},
]
const JOLT_SWINGS := 6
const JOLT_SWING_SECONDS := 0.04
## Off for now: the tunes distracted from judging the games. No music is
## played while this is false, a game's own recording included; everything
## else about music (the mood asked for, the volume setting) carries on, so
## setting it to true brings the music back as it was.
const MUSIC_PLAYS := false
const MUSIC_SETTING := {"key": MUSIC_VOLUME, "kind": &"slider", "label": "Music", "default": 0.6}

## When false, cues are silent and still and motion is skipped. For automated
## runs that would otherwise fire hundreds of cues.
var enabled := true:
	set(value):
		enabled = value
		_follow_music()
var reduced_motion := false
var sounds: SoundPlayer
var haptics := Haptics.new()

## The mood of the music wanted, or nothing. See [method play_music].
var music := &""
## Where the game's recorded sounds are looked for. Set it before the node
## is in the scene to look somewhere else; see [method use_recorded].
var audio_directory := AudioFiles.DIRECTORY

var _jolts := {}
## Tunes already made, by mood, and the moods being made now.
var _tunes := {}
var _making := {}
## The game's own recorded music, when it has any.
var _recorded_music: AudioStream


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	sounds = SoundPlayer.new()
	add_child(sounds)
	sounds.register_all(SoundKit.build())
	use_recorded(audio_directory)
	# Music asked for before now starts here.
	_follow_music()


## Follows a changed setting. Unknown keys and values of the wrong kind are
## ignored, so it can be connected straight to a settings store.
func apply_setting(key: StringName, value: Variant) -> void:
	match key:
		SFX_VOLUME:
			if value is float or value is int:
				sounds.set_volume(SoundPlayer.SFX_BUS, value)
		MUSIC_VOLUME:
			if value is float or value is int:
				sounds.set_volume(SoundPlayer.MUSIC_BUS, value)
		HAPTICS:
			if value is bool:
				haptics.enabled = value
		REDUCED_MOTION:
			if value is bool:
				reduced_motion = value


## Plays a sound and, when [param haptic] is a Haptics.Kind, vibrates.
func cue(sound_name: StringName, haptic: int = -1, pitch: float = 1.0) -> void:
	cued.emit(sound_name)
	if not enabled:
		return
	sounds.play(sound_name, pitch)
	if haptic >= 0:
		haptics.pulse(haptic as Haptics.Kind)


## Takes the recorded sounds in a directory in place of the synthesised
## ones: each file is the sound of its name, and one named music is played
## whenever music is wanted, whatever its mood. Returns how many were taken.
## Done once when the node is ready; a directory that is not there takes
## nothing and changes nothing.
func use_recorded(directory: String) -> int:
	var found := AudioFiles.load_all(directory)
	if found.has(AudioFiles.MUSIC):
		_recorded_music = AudioFiles.repeating(found[AudioFiles.MUSIC])
		found.erase(AudioFiles.MUSIC)
	if sounds != null:
		sounds.register_all(found)
		_follow_music()
	return found.size() + (1 if _recorded_music != null else 0)


## Whether the game's music is its own recording, not a synthesised tune.
func has_recorded_music() -> bool:
	return _recorded_music != null


## Asks for the music of a mood of MusicKit, which then plays for as long
## as this node is enabled; a tune already playing is left alone. Returns
## false, and changes nothing, for a mood there is no tune for. A tune is
## made the first time it is wanted, away from the main thread, and starts
## when it is ready. Nothing is made where there is no sound to hear, as in
## a headless run.
func play_music(mood: StringName) -> bool:
	if not MusicKit.has_mood(mood):
		return false
	if music != mood:
		music = mood
		music_changed.emit(mood)
	_follow_music()
	return true


## Stops the music and wants none.
func stop_music() -> void:
	if music != &"":
		music = &""
		music_changed.emit(music)
	_follow_music()


## Plays the music more quietly while [param soft], as the app does while
## the game is paused, and at its full level again afterwards.
func soften_music(soft: bool) -> void:
	if sounds != null:
		sounds.soften_music(soft)


## Whether a tune is sounding now.
func music_playing() -> bool:
	return sounds != null and sounds.music_playing()


## Makes what is heard match what is wanted.
func _follow_music() -> void:
	if sounds == null:
		return
	if music == &"" or not enabled or not MUSIC_PLAYS or not _can_be_heard():
		sounds.stop_music()
		return
	if _recorded_music != null:
		sounds.play_music(_recorded_music)
	elif _tunes.has(music):
		sounds.play_music(_tunes[music])
	elif not _making.has(music):
		_making[music] = true
		WorkerThreadPool.add_task(_make_tune.bind(get_instance_id(), music))


static func _can_be_heard() -> bool:
	return DisplayServer.get_name() != "headless"


## Run on a worker thread: makes a tune and hands it to the node that asked,
## if it is still there.
static func _make_tune(asker: int, mood: StringName) -> void:
	var tune := MusicKit.stream(mood)
	_deliver_tune.call_deferred(asker, mood, tune)


static func _deliver_tune(asker: int, mood: StringName, tune: AudioStream) -> void:
	var feel := instance_from_id(asker) as Feel
	if feel == null:
		return
	feel._making.erase(mood)
	feel._tunes[mood] = tune
	feel._follow_music()


func pop(target: Node) -> void:
	Motion.pop(target, _still())


func drop_in(target: Node3D) -> void:
	Motion.drop_in(target, _still())


func rise_and_fade(target: Control) -> void:
	Motion.rise_and_fade(target, _still())


## Jolts the picture a camera shows, for a heavy blow: it swings from side
## to side a few times, less each time, and comes to rest where it was.
## [param strength] is how far the first swing goes, in metres at the
## camera. Only the camera's own offsets are moved, so whatever aims it is
## not disturbed. A new jolt replaces one still going. Returns the tween, or
## null when motion is reduced, feedback is off or there is no camera in the
## tree.
func jolt(camera: Camera3D, strength: float) -> Tween:
	if _still() or camera == null or not camera.is_inside_tree() or strength <= 0.0:
		return null
	var id := camera.get_instance_id()
	var going: Tween = _jolts.get(id)
	if going != null:
		going.kill()
	for other: int in _jolts.keys():
		if not is_instance_id_valid(other):
			_jolts.erase(other)
	var tween := camera.create_tween()
	for step in JOLT_SWINGS:
		var left := 1.0 - float(step) / JOLT_SWINGS
		var side := strength * left * (1.0 if step % 2 == 0 else -1.0)
		tween.tween_property(camera, "h_offset", side, JOLT_SWING_SECONDS)
		tween.parallel().tween_property(camera, "v_offset", -side * 0.6, JOLT_SWING_SECONDS)
	tween.tween_property(camera, "h_offset", 0.0, JOLT_SWING_SECONDS)
	tween.parallel().tween_property(camera, "v_offset", 0.0, JOLT_SWING_SECONDS)
	_jolts[id] = tween
	return tween


func _still() -> bool:
	return reduced_motion or not enabled
