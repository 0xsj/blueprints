extends SceneTree
## Writes every sound and every tune the kits make as a WAV file, so that a
## person can listen to them without starting a game, and has files to work
## from when replacing them.
##
## Run it from a project, with or without --headless:
##   godot --headless --path . -s res://addons/feel/write_audio.gd -- --out=DIRECTORY
## A sound is written under the name a recording of it would have in the
## project's audio directory (tap.wav). A tune is written as
## music_<mood>.wav; the one a game plays would be music.wav there. The
## contract is contracts/behavior/feel.md.

const TUNE_FILE := "music_%s.wav"


func _initialize() -> void:
	var out := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			out = argument.trim_prefix("--out=")
	if out.is_empty():
		printerr("ERROR: say where to write with --out=DIRECTORY")
		quit(2)
		return
	var written := write_all(out)
	if written.is_empty():
		printerr("ERROR: nothing could be written to %s" % out)
		quit(1)
		return
	for line in written:
		print(line)
	quit(0)


## Writes the files into [param directory], making it when it is not there,
## and returns a line for each: its name, what it is and how long it lasts.
## Empty when the directory cannot be made or a file cannot be written.
static func write_all(directory: String) -> PackedStringArray:
	var lines := PackedStringArray()
	if DirAccess.make_dir_recursive_absolute(directory) != OK:
		return lines
	var sounds := SoundKit.build()
	for sound_name: StringName in SoundKit.NAMES:
		var stream: AudioStreamWAV = sounds[sound_name]
		var file := "%s.wav" % sound_name
		if stream.save_to_wav(directory.path_join(file)) != OK:
			return PackedStringArray()
		lines.append("wrote %s: sound, %.2f s" % [file, stream.get_length()])
	for mood in MusicKit.MOODS:
		var file := TUNE_FILE % mood
		if MusicKit.stream(mood).save_to_wav(directory.path_join(file)) != OK:
			return PackedStringArray()
		lines.append("wrote %s: music, %.1f s, repeats" % [file, MusicKit.seconds(mood)])
	return lines
