extends TestCase
## `make listen` must leave a file a player can open for every sound and
## every tune, named so that it could go straight into a game's audio
## directory.

const WRITER := preload("res://addons/feel/write_audio.gd")
const OUT := "user://test_write_audio"


func _files() -> PackedStringArray:
	if not DirAccess.dir_exists_absolute(OUT):
		return PackedStringArray()
	var found := DirAccess.get_files_at(OUT)
	found.sort()
	return found


func _clear() -> void:
	if not DirAccess.dir_exists_absolute(OUT):
		return
	for file in DirAccess.get_files_at(OUT):
		DirAccess.remove_absolute(OUT.path_join(file))
	DirAccess.remove_absolute(OUT)


func test_every_sound_and_tune_is_written() -> void:
	_clear()
	var lines: PackedStringArray = WRITER.write_all(OUT)
	check_eq(lines.size(), SoundKit.NAMES.size() + MusicKit.MOODS.size(), "a line for each")
	var files := _files()
	for sound_name in SoundKit.NAMES:
		check(files.has("%s.wav" % sound_name), "%s is there" % sound_name)
	for mood in MusicKit.MOODS:
		check(files.has(WRITER.TUNE_FILE % mood), "the %s tune is there" % mood)
	_clear()


func test_a_written_sound_is_one_a_game_would_take_as_its_own() -> void:
	_clear()
	WRITER.write_all(OUT)
	var named := AudioFiles.named(_files())
	for sound_name in SoundKit.NAMES:
		check(named.has(sound_name), "%s has the name a recording of it needs" % sound_name)
	var tap := AudioFiles.read(OUT.path_join("tap.wav")) as AudioStreamWAV
	check(tap != null, "and can be read back")
	if tap != null:
		check(tap.get_length() > 0.01, "with sound in it")
	var tune := AudioFiles.read(OUT.path_join(WRITER.TUNE_FILE % MusicKit.CALM))
	check(tune != null, "a tune can be read back")
	if tune != null:
		check(absf(tune.get_length() - MusicKit.seconds(MusicKit.CALM)) < 0.1, "at its length")
	_clear()
