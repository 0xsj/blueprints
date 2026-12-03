class_name MusicKit
extends RefCounted
## Placeholder music made from arithmetic: one short tune for each of a few
## moods, which repeats without a seam. A game has something playing before
## it has a composer; replace a tune by playing a recorded track in its
## place. The contract is contracts/behavior/feel.md.

const CALM := &"calm"
const BRIGHT := &"bright"
const TENSE := &"tense"
const PLAYFUL := &"playful"
const DARK := &"dark"

const MOODS: Array[StringName] = [CALM, BRIGHT, TENSE, PLAYFUL, DARK]

## A rest in a tune.
const REST := -1
# Five notes to the octave, in semitones above the root: whatever order they
# come in, none of them clash.
const _MAJOR: Array[int] = [0, 2, 4, 7, 9]
const _MINOR: Array[int] = [0, 3, 5, 7, 10]
const _TUNE_VOLUME := 0.16
const _BASS_VOLUME := 0.14
## A tune note rings for this many beats, and a bass note for this many.
const _TUNE_HOLD := 1.8
const _BASS_HOLD := 3.6

# Each score: seconds to a beat, the root in hertz, the scale, the shape of
# the tune's notes, and the tune and the bass as steps of the scale, one to
# a beat. Step 5 is the root an octave up. The bass is an octave below.
const _SCORES := {
	CALM:
	{
		"beat": 0.44,
		"root": 220.0,
		"scale": _MAJOR,
		"shape": SoundSynth.Shape.SINE,
		"tune":
		[
			4,
			-1,
			5,
			-1,
			7,
			-1,
			5,
			-1,
			4,
			-1,
			2,
			-1,
			3,
			-1,
			-1,
			-1,
			2,
			-1,
			3,
			-1,
			5,
			-1,
			3,
			-1,
			2,
			-1,
			0,
			-1,
			2,
			-1,
			-1,
			-1
		],
		"bass":
		[
			0,
			-1,
			-1,
			-1,
			-1,
			-1,
			-1,
			-1,
			3,
			-1,
			-1,
			-1,
			-1,
			-1,
			-1,
			-1,
			2,
			-1,
			-1,
			-1,
			-1,
			-1,
			-1,
			-1,
			0,
			-1,
			-1,
			-1,
			3,
			-1,
			-1,
			-1
		],
	},
	BRIGHT:
	{
		"beat": 0.3,
		"root": 261.63,
		"scale": _MAJOR,
		"shape": SoundSynth.Shape.TRIANGLE,
		"tune":
		[
			5,
			-1,
			7,
			5,
			4,
			-1,
			2,
			-1,
			3,
			-1,
			4,
			3,
			2,
			-1,
			-1,
			-1,
			5,
			-1,
			7,
			8,
			7,
			-1,
			5,
			-1,
			4,
			3,
			2,
			-1,
			5,
			-1,
			-1,
			-1
		],
		"bass":
		[
			0,
			-1,
			-1,
			-1,
			3,
			-1,
			-1,
			-1,
			2,
			-1,
			-1,
			-1,
			3,
			-1,
			-1,
			-1,
			0,
			-1,
			-1,
			-1,
			3,
			-1,
			-1,
			-1,
			2,
			-1,
			3,
			-1,
			0,
			-1,
			-1,
			-1
		],
	},
	TENSE:
	{
		"beat": 0.27,
		"root": 196.0,
		"scale": _MINOR,
		"shape": SoundSynth.Shape.TRIANGLE,
		"tune":
		[
			5,
			-1,
			-1,
			6,
			5,
			-1,
			3,
			-1,
			4,
			-1,
			-1,
			3,
			2,
			-1,
			-1,
			-1,
			5,
			-1,
			-1,
			6,
			7,
			-1,
			6,
			-1,
			5,
			-1,
			4,
			-1,
			5,
			-1,
			-1,
			-1
		],
		"bass":
		[
			0,
			-1,
			0,
			-1,
			0,
			-1,
			0,
			-1,
			2,
			-1,
			2,
			-1,
			2,
			-1,
			2,
			-1,
			0,
			-1,
			0,
			-1,
			0,
			-1,
			0,
			-1,
			3,
			-1,
			3,
			-1,
			2,
			-1,
			2,
			-1
		],
	},
	PLAYFUL:
	{
		"beat": 0.25,
		"root": 293.66,
		"scale": _MAJOR,
		"shape": SoundSynth.Shape.TRIANGLE,
		"tune":
		[
			5,
			4,
			5,
			-1,
			7,
			-1,
			5,
			-1,
			3,
			2,
			3,
			-1,
			5,
			-1,
			-1,
			-1,
			5,
			4,
			5,
			-1,
			8,
			-1,
			7,
			-1,
			5,
			4,
			3,
			2,
			0,
			-1,
			-1,
			-1
		],
		"bass":
		[
			0,
			-1,
			-1,
			3,
			-1,
			-1,
			0,
			-1,
			2,
			-1,
			-1,
			3,
			-1,
			-1,
			2,
			-1,
			0,
			-1,
			-1,
			3,
			-1,
			-1,
			0,
			-1,
			3,
			-1,
			2,
			-1,
			0,
			-1,
			-1,
			-1
		],
	},
	DARK:
	{
		"beat": 0.38,
		"root": 146.83,
		"scale": _MINOR,
		"shape": SoundSynth.Shape.SINE,
		"tune":
		[
			5,
			-1,
			-1,
			-1,
			7,
			-1,
			6,
			-1,
			5,
			-1,
			-1,
			-1,
			3,
			-1,
			-1,
			-1,
			4,
			-1,
			-1,
			-1,
			6,
			-1,
			5,
			-1,
			3,
			-1,
			2,
			-1,
			0,
			-1,
			-1,
			-1
		],
		"bass":
		[
			0,
			-1,
			-1,
			-1,
			0,
			-1,
			-1,
			-1,
			3,
			-1,
			-1,
			-1,
			3,
			-1,
			-1,
			-1,
			2,
			-1,
			-1,
			-1,
			2,
			-1,
			-1,
			-1,
			0,
			-1,
			-1,
			-1,
			0,
			-1,
			3,
			-1
		],
	},
}


## Whether there is a tune for a mood.
static func has_mood(mood: StringName) -> bool:
	return _SCORES.has(mood)


## How long a mood's tune is before it repeats, in seconds; 0 for a mood
## there is no tune for.
static func seconds(mood: StringName) -> float:
	if not _SCORES.has(mood):
		return 0.0
	var score: Dictionary = _SCORES[mood]
	return (score["tune"] as Array).size() * float(score["beat"])


## The pitch, in hertz, of a step of a scale above a root.
static func pitch(root: float, scale: Array, step: int) -> float:
	if scale.is_empty() or step < 0:
		return root
	var octave := step / scale.size()
	var semitones: int = scale[step % scale.size()] + 12 * octave
	return root * pow(2.0, semitones / 12.0)


## The samples of a mood's tune: mono floats in -1…1, starting and ending
## in silence so that it repeats without a click. Empty for a mood there is
## no tune for.
static func samples(mood: StringName) -> PackedFloat32Array:
	var track := PackedFloat32Array()
	if not _SCORES.has(mood):
		return track
	var score: Dictionary = _SCORES[mood]
	var beat: float = score["beat"]
	var tune: Array = score["tune"]
	var per_beat := int(beat * SoundSynth.MIX_RATE)
	track.resize(per_beat * tune.size())
	_lay(track, tune, score, per_beat, 1.0, score["shape"], _TUNE_VOLUME, _TUNE_HOLD)
	_lay(
		track, score["bass"], score, per_beat, 0.5, SoundSynth.Shape.SINE, _BASS_VOLUME, _BASS_HOLD
	)
	for index in track.size():
		track[index] = clampf(track[index], -1.0, 1.0)
	return track


## A mood's tune as a stream that repeats for as long as it is played, or
## null for a mood there is no tune for.
static func stream(mood: StringName) -> AudioStreamWAV:
	var track := samples(mood)
	if track.is_empty():
		return null
	var made := SoundSynth.to_stream(track)
	made.loop_mode = AudioStreamWAV.LOOP_FORWARD
	made.loop_begin = 0
	made.loop_end = track.size()
	return made


## Adds one line of a score to a track: a note wherever the line has a step,
## each ringing for [param hold] beats or until the track ends, whichever
## is sooner.
static func _lay(
	track: PackedFloat32Array,
	line: Array,
	score: Dictionary,
	per_beat: int,
	octave: float,
	shape: SoundSynth.Shape,
	volume: float,
	hold: float
) -> void:
	for beat in line.size():
		var step: int = line[beat]
		if step == REST:
			continue
		var start := beat * per_beat
		var room := float(track.size() - start) / SoundSynth.MIX_RATE
		var length := minf(hold * per_beat / SoundSynth.MIX_RATE, room)
		var frequency := pitch(score["root"], score["scale"], step) * octave
		var note := SoundSynth.tone(frequency, length, shape, volume, 0.012)
		for index in mini(note.size(), track.size() - start):
			track[start + index] += note[index]
