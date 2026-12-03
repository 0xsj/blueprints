class_name SoundKit
extends RefCounted
## A small set of placeholder interface sounds, synthesised when asked for.
## Replace them with recorded audio by registering streams under the same
## names. The contract is contracts/behavior/feel.md.

const TAP := &"tap"
const SELECT := &"select"
const PLACE := &"place"
const SUCCESS := &"success"
const ERROR := &"error"
const LEVEL_UP := &"level_up"
const FINISH := &"finish"

const NAMES: Array[StringName] = [TAP, SELECT, PLACE, SUCCESS, ERROR, LEVEL_UP, FINISH]

# Note frequencies in hertz.
const _C5 := 523.25
const _E5 := 659.25
const _G5 := 783.99
const _C6 := 1046.5


## Sample data for every sound in NAMES.
static func samples() -> Dictionary:
	var sine := SoundSynth.Shape.SINE
	var triangle := SoundSynth.Shape.TRIANGLE
	# A low thud with a short bright note on top.
	var place := SoundSynth.mix(
		SoundSynth.tone(150.0, 0.16, sine, 0.6, 0.002, 70.0),
		SoundSynth.tone(_G5, 0.2, triangle, 0.25, 0.01)
	)
	var success: Array[PackedFloat32Array] = [
		SoundSynth.tone(_E5, 0.09, triangle, 0.35),
		SoundSynth.tone(_C6, 0.22, triangle, 0.35),
	]
	var level_up: Array[PackedFloat32Array] = [
		SoundSynth.tone(_C5, 0.08, triangle, 0.35),
		SoundSynth.tone(_E5, 0.08, triangle, 0.35),
		SoundSynth.tone(_G5, 0.08, triangle, 0.35),
		SoundSynth.tone(_C6, 0.3, triangle, 0.38),
	]
	var last_chord := SoundSynth.mix(
		SoundSynth.tone(_C5, 0.6, triangle, 0.32), SoundSynth.tone(_C6, 0.6, sine, 0.2)
	)
	var finish: Array[PackedFloat32Array] = [
		SoundSynth.tone(_G5, 0.14, triangle, 0.35),
		SoundSynth.tone(_E5, 0.14, triangle, 0.35),
		last_chord,
	]
	return {
		TAP: SoundSynth.tone(880.0, 0.05, sine, 0.3),
		SELECT: SoundSynth.tone(660.0, 0.09, triangle, 0.35, 0.004, 990.0),
		PLACE: place,
		SUCCESS: SoundSynth.sequence(success),
		ERROR: SoundSynth.tone(196.0, 0.2, SoundSynth.Shape.SQUARE, 0.18, 0.004, 147.0),
		LEVEL_UP: SoundSynth.sequence(level_up),
		FINISH: SoundSynth.sequence(finish),
	}


## Playable streams for every sound in NAMES.
static func build() -> Dictionary:
	var streams := {}
	var all := samples()
	for sound_name: StringName in all:
		streams[sound_name] = SoundSynth.to_stream(all[sound_name])
	return streams
