class_name SoundSynth
extends RefCounted
## Makes short sounds from arithmetic, so a game has audio before it has any
## audio files. Samples are mono floats in -1…1. The contract is
## contracts/behavior/feel.md.

enum Shape { SINE, TRIANGLE, SQUARE, NOISE }

const MIX_RATE := 16000
const MAX_SECONDS := 3.0
const MIN_FREQUENCY := 20.0
const MAX_FREQUENCY := 7000.0


## One note. It rises over [param attack] seconds and then decays to exactly
## zero at the end, so it never clicks. With [param end_frequency] above zero
## the pitch slides to it. Out-of-range values are clamped; a non-finite or
## non-positive length gives no samples.
static func tone(
	frequency: float,
	seconds: float,
	shape: Shape = Shape.SINE,
	volume: float = 0.5,
	attack: float = 0.005,
	end_frequency: float = 0.0
) -> PackedFloat32Array:
	var samples := PackedFloat32Array()
	if not (is_finite(frequency) and is_finite(seconds) and is_finite(volume)):
		return samples
	var count := int(clampf(seconds, 0.0, MAX_SECONDS) * MIX_RATE)
	if count <= 0:
		return samples
	samples.resize(count)
	var start := clampf(frequency, MIN_FREQUENCY, MAX_FREQUENCY)
	var finish := start
	if is_finite(end_frequency) and end_frequency > 0.0:
		finish = clampf(end_frequency, MIN_FREQUENCY, MAX_FREQUENCY)
	var level := clampf(volume, 0.0, 1.0)
	var attack_samples := maxf(clampf(attack, 0.0, MAX_SECONDS) * MIX_RATE, 1.0)
	var noise := SeededRng.new(count)
	var phase := 0.0
	for index in count:
		var progress := float(index) / count
		phase = fposmod(phase + lerpf(start, finish, progress) / MIX_RATE, 1.0)
		var wave := 0.0
		match shape:
			Shape.SINE:
				wave = sin(phase * TAU)
			Shape.TRIANGLE:
				wave = 1.0 - 4.0 * absf(phase - 0.5)
			Shape.SQUARE:
				wave = 1.0 if phase < 0.5 else -1.0
			Shape.NOISE:
				wave = noise.next_float() * 2.0 - 1.0
		var rise := minf(index / attack_samples, 1.0)
		var fall := (1.0 - progress) * (1.0 - progress)
		samples[index] = wave * level * rise * fall
	return samples


static func silence(seconds: float) -> PackedFloat32Array:
	var samples := PackedFloat32Array()
	if is_finite(seconds) and seconds > 0.0:
		samples.resize(int(minf(seconds, MAX_SECONDS) * MIX_RATE))
	return samples


## Plays the parts one after another.
static func sequence(parts: Array[PackedFloat32Array]) -> PackedFloat32Array:
	var joined := PackedFloat32Array()
	for part in parts:
		joined.append_array(part)
	return joined


## Plays two sounds at once. The result is as long as the longer one and is
## kept inside -1…1.
static func mix(first: PackedFloat32Array, second: PackedFloat32Array) -> PackedFloat32Array:
	var mixed := PackedFloat32Array()
	mixed.resize(maxi(first.size(), second.size()))
	for index in mixed.size():
		var total := 0.0
		if index < first.size():
			total += first[index]
		if index < second.size():
			total += second[index]
		mixed[index] = clampf(total, -1.0, 1.0)
	return mixed


## 16-bit little-endian PCM for the samples.
static func to_pcm16(samples: PackedFloat32Array) -> PackedByteArray:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for index in samples.size():
		bytes.encode_s16(index * 2, int(roundf(clampf(samples[index], -1.0, 1.0) * 32767.0)))
	return bytes


## A playable stream for the samples.
static func to_stream(samples: PackedFloat32Array) -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = MIX_RATE
	stream.stereo = false
	stream.data = to_pcm16(samples)
	return stream
