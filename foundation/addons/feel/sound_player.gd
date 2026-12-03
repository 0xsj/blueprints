class_name SoundPlayer
extends Node
## Plays named sounds on a sound-effects bus and one music track on a music
## bus, each with its own volume. The contract is contracts/behavior/feel.md.

const SFX_BUS := &"Sfx"
const MUSIC_BUS := &"Music"
const MAX_VOICES := 8
const SILENT_DB := -80.0
## How much quieter softened music is, in decibels: a little under half as loud.
const SOFT_DB := -10.0
const _MIN_PITCH := 0.5
const _MAX_PITCH := 2.0

var _streams: Dictionary = {}
var _voices: Array[AudioStreamPlayer] = []
var _next_voice := 0
var _music: AudioStreamPlayer
var _music_fade: Tween
var _music_soft := false
var _volumes: Dictionary = {SFX_BUS: 1.0, MUSIC_BUS: 1.0}


func _init() -> void:
	# Interface sounds must still play while the game is paused.
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	ensure_bus(SFX_BUS)
	ensure_bus(MUSIC_BUS)
	for index in MAX_VOICES:
		var voice := AudioStreamPlayer.new()
		voice.bus = SFX_BUS
		add_child(voice)
		_voices.append(voice)
	_music = AudioStreamPlayer.new()
	_music.bus = MUSIC_BUS
	add_child(_music)
	for bus: StringName in _volumes:
		set_volume(bus, _volumes[bus])


## The decibel level for a volume from 0 to 1. Zero and below are silent;
## values above 1 are treated as 1.
static func volume_to_db(volume: float) -> float:
	if not is_finite(volume) or volume <= 0.0:
		return SILENT_DB
	return maxf(linear_to_db(minf(volume, 1.0)), SILENT_DB)


## Creates the bus if it does not exist yet and returns its index.
static func ensure_bus(bus: StringName) -> int:
	var index := AudioServer.get_bus_index(bus)
	if index >= 0:
		return index
	AudioServer.add_bus()
	index = AudioServer.bus_count - 1
	AudioServer.set_bus_name(index, bus)
	AudioServer.set_bus_send(index, &"Master")
	return index


## Makes a sound available under [param sound_name], replacing any earlier one.
func register(sound_name: StringName, stream: AudioStream) -> void:
	if stream != null:
		_streams[sound_name] = stream


func register_all(streams: Dictionary) -> void:
	for sound_name: StringName in streams:
		register(sound_name, streams[sound_name])


func has_sound(sound_name: StringName) -> bool:
	return _streams.has(sound_name)


## Plays a registered sound. [param pitch] is clamped to 0.5…2. Returns false,
## playing nothing, for an unknown name. When every voice is busy the oldest
## one is reused.
func play(sound_name: StringName, pitch: float = 1.0) -> bool:
	if not _streams.has(sound_name) or _voices.is_empty():
		return false
	var voice := _voices[_next_voice]
	_next_voice = (_next_voice + 1) % _voices.size()
	voice.stream = _streams[sound_name]
	voice.pitch_scale = clampf(pitch, _MIN_PITCH, _MAX_PITCH) if is_finite(pitch) else 1.0
	voice.play()
	return true


## How many sound effects are sounding right now.
func active_voices() -> int:
	var active := 0
	for voice in _voices:
		if voice.playing:
			active += 1
	return active


## Sets a bus volume from 0 (silent) to 1 (full). Other values are clamped;
## an unknown bus is ignored.
func set_volume(bus: StringName, volume: float) -> void:
	if not _volumes.has(bus):
		return
	var admitted := clampf(volume, 0.0, 1.0) if is_finite(volume) else 0.0
	_volumes[bus] = admitted
	var index := AudioServer.get_bus_index(bus)
	if index >= 0:
		AudioServer.set_bus_volume_db(index, volume_to_db(admitted))
		AudioServer.set_bus_mute(index, admitted <= 0.0)


func volume(bus: StringName) -> float:
	return _volumes.get(bus, 0.0)


## Starts a music track, fading it in. A track that is already playing is
## left alone.
func play_music(stream: AudioStream, fade_seconds: float = 0.6) -> void:
	if stream == null or _music == null or (_music.playing and _music.stream == stream):
		return
	_music.stream = stream
	_music.volume_db = SILENT_DB
	_music.play()
	_fade_music(_music_level(), fade_seconds)


## Plays the music more quietly, by SOFT_DB, or at its full level again.
## For while the game is paused: the music goes on but steps back. It is
## remembered while nothing is playing and holds for the next track.
func soften_music(soft: bool, fade_seconds: float = 0.4) -> void:
	if soft == _music_soft:
		return
	_music_soft = soft
	if _music != null and _music.playing:
		_fade_music(_music_level(), fade_seconds)


func music_soft() -> bool:
	return _music_soft


func _music_level() -> float:
	return SOFT_DB if _music_soft else 0.0


func music_playing() -> bool:
	return _music != null and _music.playing


func stop_music(fade_seconds: float = 0.6) -> void:
	if _music == null or not _music.playing:
		return
	_fade_music(SILENT_DB, fade_seconds)
	_music_fade.tween_callback(_music.stop)


func _fade_music(target_db: float, seconds: float) -> void:
	if _music_fade != null:
		_music_fade.kill()
	_music_fade = create_tween()
	_music_fade.tween_property(_music, "volume_db", target_db, maxf(seconds, 0.01))
