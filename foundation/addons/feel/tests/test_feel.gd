extends TestCase


func test_tone_length_and_range() -> void:
	var samples := SoundSynth.tone(440.0, 0.25)
	check_eq(samples.size(), int(0.25 * SoundSynth.MIX_RATE))
	var peak := 0.0
	for sample in samples:
		peak = maxf(peak, absf(sample))
	check(peak > 0.2, "the note is audible")
	check(peak <= 0.5 + 1e-6, "the note stays under its volume")


func test_tone_starts_and_ends_silent() -> void:
	for shape: SoundSynth.Shape in [
		SoundSynth.Shape.SINE,
		SoundSynth.Shape.TRIANGLE,
		SoundSynth.Shape.SQUARE,
		SoundSynth.Shape.NOISE
	]:
		var samples := SoundSynth.tone(600.0, 0.1, shape, 0.8)
		check_near(samples[0], 0.0, 1e-6, "shape %d starts at zero" % shape)
		check(absf(samples[samples.size() - 1]) < 0.001, "shape %d ends near zero" % shape)


func test_tone_is_repeatable() -> void:
	check_eq(
		SoundSynth.tone(300.0, 0.05, SoundSynth.Shape.NOISE),
		SoundSynth.tone(300.0, 0.05, SoundSynth.Shape.NOISE),
		"noise comes from a seeded stream"
	)


func test_tone_admits_its_inputs() -> void:
	check_eq(SoundSynth.tone(440.0, 0.0).size(), 0, "no length")
	check_eq(SoundSynth.tone(440.0, -1.0).size(), 0, "negative length")
	check_eq(SoundSynth.tone(NAN, 0.1).size(), 0, "non-finite pitch")
	check_eq(SoundSynth.tone(440.0, INF).size(), 0, "non-finite length")
	check_eq(
		SoundSynth.tone(440.0, 60.0).size(),
		int(SoundSynth.MAX_SECONDS * SoundSynth.MIX_RATE),
		"length is capped"
	)
	var loud := SoundSynth.tone(440.0, 0.05, SoundSynth.Shape.SQUARE, 9.0)
	var peak := 0.0
	for sample in loud:
		peak = maxf(peak, absf(sample))
	check(peak <= 1.0, "volume is capped at full scale")


func test_sequence_and_mix() -> void:
	var first := SoundSynth.tone(440.0, 0.05)
	var second := SoundSynth.tone(660.0, 0.1)
	check_eq(SoundSynth.sequence([first, second]).size(), first.size() + second.size())
	var mixed := SoundSynth.mix(first, second)
	check_eq(mixed.size(), second.size(), "a mix is as long as its longer part")
	var full := PackedFloat32Array([0.9, -0.9])
	check_eq(SoundSynth.mix(full, full), PackedFloat32Array([1.0, -1.0]), "a mix cannot clip")
	check_eq(SoundSynth.silence(0.1).size(), int(0.1 * SoundSynth.MIX_RATE))
	check_eq(SoundSynth.silence(-1.0).size(), 0)


func test_pcm_conversion() -> void:
	var bytes := SoundSynth.to_pcm16(PackedFloat32Array([0.0, 1.0, -1.0, 5.0]))
	check_eq(bytes.size(), 8)
	check_eq(bytes.decode_s16(0), 0)
	check_eq(bytes.decode_s16(2), 32767)
	check_eq(bytes.decode_s16(4), -32767)
	check_eq(bytes.decode_s16(6), 32767, "out-of-range samples are clamped")
	var stream := SoundSynth.to_stream(SoundSynth.tone(440.0, 0.1))
	check_eq(stream.mix_rate, SoundSynth.MIX_RATE)
	check_eq(stream.format, AudioStreamWAV.FORMAT_16_BITS)
	check_near(stream.get_length(), 0.1, 0.001)


func test_kit_has_every_named_sound() -> void:
	var samples := SoundKit.samples()
	check_eq(samples.size(), SoundKit.NAMES.size())
	var total := 0
	for sound_name in SoundKit.NAMES:
		check(samples.has(sound_name), "%s exists" % sound_name)
		var data: PackedFloat32Array = samples[sound_name]
		check(data.size() > 0, "%s has samples" % sound_name)
		check(data.size() <= 2 * SoundSynth.MIX_RATE, "%s is short" % sound_name)
		total += data.size()
	check(total <= 4 * SoundSynth.MIX_RATE, "the whole kit is under four seconds of audio")
	check_eq(SoundKit.build().size(), SoundKit.NAMES.size())


func test_volume_to_decibels() -> void:
	check_near(SoundPlayer.volume_to_db(1.0), 0.0, 1e-6)
	check_near(SoundPlayer.volume_to_db(0.5), -6.0206, 0.001)
	check_eq(SoundPlayer.volume_to_db(0.0), SoundPlayer.SILENT_DB)
	check_eq(SoundPlayer.volume_to_db(-1.0), SoundPlayer.SILENT_DB)
	check_eq(SoundPlayer.volume_to_db(NAN), SoundPlayer.SILENT_DB)
	check_near(SoundPlayer.volume_to_db(7.0), 0.0, 1e-6, "above full is treated as full")


func test_haptic_patterns() -> void:
	var light := Haptics.pattern(Haptics.Kind.LIGHT)
	var heavy := Haptics.pattern(Haptics.Kind.HEAVY)
	check(light["milliseconds"] < heavy["milliseconds"], "heavy lasts longer than light")
	check(light["amplitude"] < heavy["amplitude"], "heavy is stronger than light")
	for kind: Haptics.Kind in Haptics.Kind.values():
		var chosen := Haptics.pattern(kind)
		check(chosen["milliseconds"] > 0 and chosen["milliseconds"] <= 100, "duration is short")
		check(chosen["amplitude"] > 0.0 and chosen["amplitude"] <= 1.0, "amplitude is in range")


func test_disabled_haptics_do_nothing() -> void:
	var haptics := Haptics.new()
	haptics.enabled = false
	check(not haptics.pulse(Haptics.Kind.HEAVY), "no vibration is requested")


func test_reduced_motion_goes_straight_to_the_end() -> void:
	var node := Node3D.new()
	node.position = Vector3(2.0, 0.5, 3.0)
	node.scale = Vector3(4.0, 4.0, 4.0)
	check_eq(Motion.drop_in(node, true), null, "nothing animates")
	check_eq(node.position, Vector3(2.0, 0.5, 3.0), "it is where it should end up")
	check_eq(node.scale, Vector3.ONE)
	check_eq(Motion.pop(node, true), null)
	check_eq(node.scale, Vector3.ONE)
	node.free()

	var control := Control.new()
	control.scale = Vector2(3.0, 3.0)
	check_eq(Motion.pop(control, true), null)
	check_eq(control.scale, Vector2.ONE)
	control.free()
	var plain := Node.new()
	check_eq(Motion.pop(plain, false), null, "a plain node has nothing to animate")
	plain.free()


func test_settings_list_is_usable() -> void:
	var keys := []
	for entry in Feel.SETTINGS:
		keys.append(entry["key"])
		check(entry["kind"] == &"slider" or entry["kind"] == &"toggle", "known kind")
		check(not (entry["label"] as String).is_empty(), "has a label")
	check_eq(keys, [Feel.SFX_VOLUME, Feel.HAPTICS, Feel.REDUCED_MOTION])
	check_eq(Feel.MUSIC_SETTING["key"], Feel.MUSIC_VOLUME)


func test_a_jolt_swings_the_picture_and_leaves_it_where_it_was() -> void:
	var feel := Feel.new()
	var camera := Camera3D.new()
	SceneHarness.add(feel)
	SceneHarness.add(camera)
	var tween := feel.jolt(camera, 0.2)
	check(tween != null and tween.is_valid(), "the camera is set swinging")
	var again := feel.jolt(camera, 0.1)
	check(not tween.is_valid() and again.is_valid(), "a new jolt replaces one still going")
	again.custom_step(0.01)
	check(camera.h_offset > 0.0 and camera.v_offset < 0.0, "it moves off its rest")
	again.custom_step(5.0)
	check_near(camera.h_offset, 0.0, 1e-6, "and comes back to it")
	check_near(camera.v_offset, 0.0, 1e-6)
	check(feel.jolt(camera, 0.0) == null, "no strength, no jolt")
	check(feel.jolt(null, 0.2) == null)
	SceneHarness.close(camera)
	SceneHarness.close(feel)


func test_nothing_jolts_with_reduced_motion_or_feedback_off() -> void:
	var feel := Feel.new()
	var camera := Camera3D.new()
	SceneHarness.add(feel)
	SceneHarness.add(camera)
	feel.reduced_motion = true
	check(feel.jolt(camera, 0.2) == null, "reduced motion holds the picture still")
	feel.reduced_motion = false
	feel.enabled = false
	check(feel.jolt(camera, 0.2) == null, "and so does feedback switched off")
	check_near(camera.h_offset, 0.0, 1e-6)
	SceneHarness.close(camera)
	var loose := Camera3D.new()
	feel.enabled = true
	check(feel.jolt(loose, 0.2) == null, "a camera outside the scene is left alone")
	loose.free()
	SceneHarness.close(feel)
