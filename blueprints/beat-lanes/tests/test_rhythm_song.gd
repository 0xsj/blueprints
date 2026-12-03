extends TestCase

const Small := preload("res://tests/test_rhythm_definitions.gd")


func test_a_song_is_made_as_long_as_it_runs_and_sounds_where_its_notes_are() -> void:
	var song: Dictionary = Small.content().songs[1]
	var track := RhythmSong.samples(song)
	check_eq(track.size(), int(float(song["seconds"]) * SoundSynth.MIX_RATE))
	var loudest := 0.0
	for sample in track:
		loudest = maxf(loudest, absf(sample))
	check(loudest > 0.1 and loudest <= 1.0, "heard, and never past full: %f" % loudest)
	var first := int(float(song["notes"][0]["time"]) * SoundSynth.MIX_RATE)
	var energy := 0.0
	for index in range(first, first + 800):
		energy += absf(track[index])
	check(energy > 20.0, "there is sound at the first note")
	check(RhythmSong.stream(song) != null)


func test_the_lanes_climb_in_pitch_and_a_minor_song_differs() -> void:
	var song: Dictionary = Small.content().songs[0]
	check(RhythmSong.note_samples(song, 0) != RhythmSong.note_samples(song, 1))
	var minor := song.duplicate()
	minor["scale"] = &"minor"
	check(RhythmSong.note_samples(song, 1) != RhythmSong.note_samples(minor, 1))
	check_eq(RhythmSong.note_samples(song, 0), RhythmSong.note_samples(minor, 0), "one root")
	check(RhythmSong.note_stream(song, 3) != null)


func test_a_held_note_rings_for_as_long_as_it_is_held() -> void:
	var song: Dictionary = Small.held_content().songs[0]
	var tapped := RhythmSong.note_samples(song, 0)
	var held := RhythmSong.note_samples(song, 0, 1.5)
	check(held.size() > tapped.size() * 1.5)
	check_eq(RhythmSong.samples(song).size(), int(float(song["seconds"]) * SoundSynth.MIX_RATE))
