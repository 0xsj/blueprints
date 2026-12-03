class_name RhythmSong
extends RefCounted
## Makes a song's music from its chart, by arithmetic: a note of the tune
## wherever the chart has a note, pitched by its lane, over a bass note on
## every beat. A game has something to play to before it has a composer;
## play a recorded track in its place and write the chart to that. The
## scene plays what this makes only while the app's music is allowed.

const _TUNE_VOLUME := 0.2
const _BASS_VOLUME := 0.16
const _MAJOR: Array[int] = [0, 4, 7, 12, 16, 19]
const _MINOR: Array[int] = [0, 3, 7, 12, 15, 19]


## The samples of a song: mono floats in -1…1 at SoundSynth's rate, as
## long as the song runs.
static func samples(song: Dictionary) -> PackedFloat32Array:
	var rate := SoundSynth.MIX_RATE
	var beat: float = 60.0 / float(song["bpm"])
	var track := PackedFloat32Array()
	track.resize(int(float(song["seconds"]) * rate))
	var root: float = song["root"]
	for at in int(float(song["seconds"]) / beat):
		var low := root / 2.0 if at % 4 == 0 else root * 0.75
		_lay(
			track,
			SoundSynth.tone(low, beat * 0.9, SoundSynth.Shape.SINE, _BASS_VOLUME, 0.01),
			at * beat
		)
	for note: Dictionary in song["notes"]:
		_lay(track, note_samples(song, note["lane"], note["length"]), note["time"])
	for index in track.size():
		track[index] = clampf(track[index], -1.0, 1.0)
	return track


## The note a lane sounds in a song: the lanes climb a chord of the
## song's scale from its root. A held note rings for as long as it is held.
static func note_samples(song: Dictionary, lane: int, held: float = 0.0) -> PackedFloat32Array:
	var scale := _MINOR if song["scale"] == &"minor" else _MAJOR
	var pitch := float(song["root"]) * pow(2.0, scale[lane % scale.size()] / 12.0)
	var length := maxf(60.0 / float(song["bpm"]) * 0.8, held * 1.15)
	return SoundSynth.tone(pitch, length, SoundSynth.Shape.TRIANGLE, _TUNE_VOLUME, 0.008)


static func note_stream(song: Dictionary, lane: int) -> AudioStreamWAV:
	return SoundSynth.to_stream(note_samples(song, lane))


## A song as a stream that plays once.
static func stream(song: Dictionary) -> AudioStreamWAV:
	return SoundSynth.to_stream(samples(song))


static func _lay(track: PackedFloat32Array, sound: PackedFloat32Array, at_seconds: float) -> void:
	var start := int(at_seconds * SoundSynth.MIX_RATE)
	for index in mini(sound.size(), track.size() - start):
		track[start + index] += sound[index]
