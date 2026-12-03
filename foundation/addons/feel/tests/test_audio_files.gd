extends TestCase
## A game's own recorded sounds, found by their file names.

const SCRATCH := "user://test_audio_files"


func _scratch() -> String:
	var directory := ProjectSettings.globalize_path(SCRATCH)
	DirAccess.make_dir_recursive_absolute(directory)
	for file in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute("%s/%s" % [directory, file])
	return directory


func _write(directory: String, file: String, frequency: float) -> void:
	SoundSynth.to_stream(SoundSynth.tone(frequency, 0.2)).save_to_wav("%s/%s" % [directory, file])


func test_files_are_sounds_by_their_names() -> void:
	var found := AudioFiles.named(["tap.wav", "music.ogg", "notes.txt", "win.MP3", ".wav", "x"])
	check_eq(found.size(), 3)
	check_eq(found[&"tap"], "tap.wav")
	check_eq(found[&"music"], "music.ogg")
	check_eq(found[&"win"], "win.MP3")


func test_an_imported_file_keeps_the_name_it_had() -> void:
	# What an exported game lists in place of the files themselves.
	var found := AudioFiles.named(["tap.wav.import", "music.ogg.import", "tap.wav.import"])
	check_eq(found, {&"tap": "tap.wav", &"music": "music.ogg"})


func test_one_sound_in_two_kinds_uses_the_better() -> void:
	check_eq(AudioFiles.named(["tap.mp3", "tap.wav", "tap.ogg"])[&"tap"], "tap.ogg")
	check_eq(AudioFiles.named(["tap.wav", "tap.mp3"])[&"tap"], "tap.wav")


func test_a_directory_that_is_not_there_has_no_sounds() -> void:
	check_eq(AudioFiles.load_all("user://no_such_directory_of_sounds"), {})
	check(AudioFiles.read("user://no_such_directory_of_sounds/tap.wav") == null)


func test_recorded_files_are_read_and_music_goes_round() -> void:
	var directory := _scratch()
	_write(directory, "tap.wav", 440.0)
	_write(directory, "music.wav", 220.0)
	var found := AudioFiles.load_all(directory)
	check_eq(found.size(), 2, "both files were read: %s" % [found.keys()])
	var tune := AudioFiles.repeating(found[&"music"]) as AudioStreamWAV
	check(tune != null)
	check_eq(tune.loop_mode, AudioStreamWAV.LOOP_FORWARD, "music repeats")
	check(tune.loop_end > 1000, "from its end: %d" % tune.loop_end)


func test_feel_plays_a_games_own_recordings() -> void:
	var directory := _scratch()
	_write(directory, "tap.wav", 440.0)
	_write(directory, "splash.wav", 300.0)
	_write(directory, "music.wav", 220.0)
	var feel := Feel.new()
	feel.audio_directory = directory
	(Engine.get_main_loop() as SceneTree).root.add_child(feel)
	check(feel.has_recorded_music(), "the file named music is the music")
	check(feel.sounds.has_sound(&"splash"), "a sound of the game's own can be cued")
	check(not feel.sounds.has_sound(AudioFiles.MUSIC), "music is not a sound to cue")
	check(feel.sounds.has_sound(SoundKit.SUCCESS), "sounds with no file are still synthesised")
	var kit: AudioStreamWAV = SoundKit.build()[SoundKit.TAP]
	var used := SceneHarness.peek(feel.sounds, &"_streams") as Dictionary
	check(used[SoundKit.TAP] != null and (used[SoundKit.TAP] as AudioStreamWAV).data != kit.data)
	feel.free()


func test_a_game_with_no_recordings_is_as_it_was() -> void:
	var feel := Feel.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(feel)
	check(not feel.has_recorded_music())
	check_eq(feel.use_recorded("user://no_such_directory_of_sounds"), 0)
	for sound in SoundKit.NAMES:
		check(feel.sounds.has_sound(sound))
	feel.free()
