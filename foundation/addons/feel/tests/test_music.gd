extends TestCase
## The placeholder music: a tune for each mood that repeats without a seam,
## and a Feel that keeps track of which is wanted.


func test_every_mood_has_a_tune_of_its_stated_length() -> void:
	check(MusicKit.MOODS.size() >= 5)
	for mood in MusicKit.MOODS:
		check(MusicKit.has_mood(mood))
		var track := MusicKit.samples(mood)
		var seconds := MusicKit.seconds(mood)
		check(seconds > 6.0 and seconds < 20.0, "%s is a short tune: %s s" % [mood, seconds])
		check(
			absi(track.size() - int(seconds * SoundSynth.MIX_RATE)) <= 32,
			"%s is as long as it says" % mood
		)


func test_a_tune_can_be_heard_and_never_clips() -> void:
	for mood in MusicKit.MOODS:
		var track := MusicKit.samples(mood)
		var peak := 0.0
		var energy := 0.0
		for sample in track:
			peak = maxf(peak, absf(sample))
			energy += sample * sample
		var loudness := sqrt(energy / track.size())
		check(peak > 0.1, "%s can be heard: peak %s" % [mood, peak])
		check(peak < 0.7, "%s has room to spare: peak %s" % [mood, peak])
		check(loudness > 0.01, "%s is not mostly silence: %s" % [mood, loudness])


func test_a_tune_repeats_without_a_click() -> void:
	for mood in MusicKit.MOODS:
		var track := MusicKit.samples(mood)
		check(absf(track[0]) < 0.001, "%s starts in silence" % mood)
		check(absf(track[track.size() - 1]) < 0.002, "%s ends in silence" % mood)
		var made := MusicKit.stream(mood)
		check_eq(made.loop_mode, AudioStreamWAV.LOOP_FORWARD)
		check_eq(made.loop_begin, 0)
		check_eq(made.loop_end, track.size(), "%s repeats from its end" % mood)
		check_eq(made.mix_rate, SoundSynth.MIX_RATE)


func test_the_moods_differ_and_each_is_the_same_every_time() -> void:
	check_eq(MusicKit.samples(MusicKit.CALM), MusicKit.samples(MusicKit.CALM))
	check(MusicKit.samples(MusicKit.CALM) != MusicKit.samples(MusicKit.DARK))
	check(
		MusicKit.seconds(MusicKit.PLAYFUL) < MusicKit.seconds(MusicKit.CALM),
		"a calm tune is slower"
	)


func test_a_mood_there_is_no_tune_for() -> void:
	check(not MusicKit.has_mood(&"polka"))
	check_eq(MusicKit.samples(&"polka").size(), 0)
	check_near(MusicKit.seconds(&"polka"), 0.0, 1e-6)
	check(MusicKit.stream(&"polka") == null)


func test_steps_of_a_scale_are_pitches() -> void:
	var scale: Array = [0, 2, 4, 7, 9]
	check_near(MusicKit.pitch(220.0, scale, 0), 220.0, 1e-3)
	check_near(MusicKit.pitch(220.0, scale, 5), 440.0, 1e-3, "five steps up is an octave")
	check_near(MusicKit.pitch(220.0, scale, 3), 220.0 * pow(2.0, 7.0 / 12.0), 1e-3, "a fifth")
	check_near(MusicKit.pitch(220.0, [], 3), 220.0, 1e-3)


func test_feel_keeps_track_of_the_music_wanted() -> void:
	var feel := Feel.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(feel)
	var heard: Array[StringName] = []
	feel.music_changed.connect(func(mood: StringName) -> void: heard.append(mood))
	check_eq(feel.music, &"")
	check(not feel.play_music(&"polka"), "a mood there is no tune for is refused")
	check_eq(feel.music, &"")
	check(feel.play_music(MusicKit.CALM))
	check(feel.play_music(MusicKit.CALM), "asking again is fine")
	check_eq(feel.music, MusicKit.CALM)
	check(feel.play_music(MusicKit.DARK))
	feel.stop_music()
	feel.stop_music()
	check_eq(
		heard, [MusicKit.CALM, MusicKit.DARK, &""] as Array[StringName], "each change is told once"
	)
	# A headless run has nothing to hear with, so no tune is made or played.
	check(not feel.music_playing())
	feel.enabled = false
	check(feel.play_music(MusicKit.BRIGHT), "it is still remembered while feedback is off")
	check_eq(feel.music, MusicKit.BRIGHT)
	feel.free()


func test_music_steps_back_and_comes_forward() -> void:
	var feel := Feel.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(feel)
	check(not feel.sounds.music_soft(), "music starts at its full level")
	feel.soften_music(true)
	check(feel.sounds.music_soft())
	feel.soften_music(true)
	check(feel.sounds.music_soft(), "asking twice changes nothing")
	feel.soften_music(false)
	check(not feel.sounds.music_soft())
	check(SoundPlayer.SOFT_DB < -3.0 and SoundPlayer.SOFT_DB > -20.0, "quieter, not silent")
	feel.free()


func test_a_track_started_while_soft_starts_soft() -> void:
	var player := SoundPlayer.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(player)
	player.soften_music(true)
	player.play_music(MusicKit.stream(MusicKit.PLAYFUL), 0.0)
	check(player.music_playing())
	check(player.music_soft(), "it is still soft once a track is playing")
	player.soften_music(false, 0.0)
	check(not player.music_soft())
	player.free()
