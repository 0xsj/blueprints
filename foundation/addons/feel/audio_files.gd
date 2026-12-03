class_name AudioFiles
extends RefCounted
## Finds the recorded sounds a game has put beside its code, so that they
## take the place of the synthesised ones without a line of the game being
## changed. A file is known by its name: tap.wav is the sound called "tap",
## music.ogg is the game's music. The contract is
## contracts/behavior/feel.md.

## Where a game keeps them.
const DIRECTORY := "res://audio"
## The name of the file that is the game's music.
const MUSIC := &"music"
## The kinds of file that can be played, best first: when a sound has more
## than one file, the first kind here is the one used.
const KINDS: Array[String] = ["ogg", "wav", "mp3"]
# What the engine adds to a file's name once it has imported or exported it.
const _SUFFIXES: Array[String] = [".import", ".remap"]


## The sounds among a directory's file names, as names to file names. A
## file the engine has imported is listed under the name it had; anything
## that is not a sound is left out.
static func named(files: PackedStringArray) -> Dictionary:
	var found := {}
	for file in files:
		var plain := file
		for suffix in _SUFFIXES:
			plain = plain.trim_suffix(suffix)
		var kind := plain.get_extension().to_lower()
		var sound := plain.get_basename()
		if sound.is_empty() or not KINDS.has(kind):
			continue
		var had: String = found.get(StringName(sound), "")
		if had.is_empty() or KINDS.find(kind) < KINDS.find(had.get_extension().to_lower()):
			found[StringName(sound)] = plain
	return found


## Every sound in a directory, as names to streams ready to play. A
## directory that is not there, or a file that cannot be read, gives
## nothing for it.
static func load_all(directory: String = DIRECTORY) -> Dictionary:
	var streams := {}
	if not DirAccess.dir_exists_absolute(directory):
		return streams
	var files := named(DirAccess.get_files_at(directory))
	for sound: StringName in files:
		var stream := read("%s/%s" % [directory, files[sound]])
		if stream != null:
			streams[sound] = stream
	return streams


## One file as a stream, or null. A file in the project is read as the
## engine imported it; one anywhere else is read as it stands.
static func read(path: String) -> AudioStream:
	if ResourceLoader.exists(path, "AudioStream"):
		return load(path) as AudioStream
	if not FileAccess.file_exists(path):
		return null
	match path.get_extension().to_lower():
		"ogg":
			return AudioStreamOggVorbis.load_from_file(path)
		"wav":
			return AudioStreamWAV.load_from_file(path)
		"mp3":
			return AudioStreamMP3.load_from_file(path)
	return null


## Makes a piece of music go round for as long as it is played, whatever
## kind of file it came from. Returns the stream it was given.
static func repeating(stream: AudioStream) -> AudioStream:
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true
	elif stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = true
	elif stream is AudioStreamWAV:
		var wave := stream as AudioStreamWAV
		if wave.loop_mode == AudioStreamWAV.LOOP_DISABLED:
			wave.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wave.loop_begin = 0
			wave.loop_end = int(wave.get_length() * wave.mix_rate)
	return stream
