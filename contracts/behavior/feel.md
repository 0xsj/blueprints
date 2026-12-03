# Feel

Status: implemented in `foundation/addons/feel`. The synthesis, volume
mapping, vibration patterns and reduced-motion paths are checked by headless
tests under Godot 4.7.2 on 2026-11-24. Playback was observed only as voices
reported active, and motion only in screenshots. Nobody has yet listened to
the sounds or felt the vibrations on a device.

The addon gives a game feedback for what the player does: sound, vibration
and motion. It depends on the kernel. `Feel` is the node a game adds; the
other classes can be used on their own.

## SoundSynth

Makes short mono sounds from arithmetic, at 16 000 samples per second.

- `tone` produces one note: sine, triangle, square or noise, with an optional
  slide to a second pitch. It starts at zero, rises over the attack time and
  decays to zero at its end.
- Pitch is clamped to 20…7000 Hz, length to 3 seconds and volume to 0…1. A
  non-finite pitch, length or volume, or a length of zero or less, gives no
  samples.
- Noise comes from a seeded stream, so the same call always gives the same
  samples.
- `sequence` joins sounds end to end. `mix` plays two together, as long as the
  longer one, clamped to full scale.
- `to_stream` returns a playable 16-bit stream.

## SoundKit

Seven placeholder sounds, synthesised on request: `tap`, `select`, `place`,
`success`, `error`, `level_up` and `finish`. Each is under two seconds and the
whole kit under four. They are stand-ins: register recorded audio under the
same names to replace them.

## SoundPlayer

- It creates an `Sfx` bus and a `Music` bus if they do not exist, each feeding
  the master bus.
- `play(name, pitch)` plays a registered sound and returns false for an
  unknown name. Pitch is clamped to 0.5…2. Up to eight sounds overlap; a ninth
  takes over the oldest voice.
- `set_volume(bus, volume)` takes 0 (muted) to 1 (full), clamps other values
  and ignores unknown buses. A non-finite volume is treated as 0.
- `play_music` fades a track in and leaves an already-playing track alone;
  `stop_music` fades it out.
- `soften_music(soft)` plays the music 10 decibels quieter, or at its full
  level again, fading between the two. It is remembered while nothing is
  playing, and a track started while soft starts soft.
- It keeps playing while the scene tree is paused.

## Haptics

- `pulse(kind)` requests one short vibration: light, medium, heavy, success or
  error. Every pattern lasts 100 ms or less.
- With `enabled` false it requests nothing and returns false.
- On a device without a vibration motor the request has no effect.
- Android builds need the vibrate permission in their export preset.

## Motion

Three animations, each taking a `reduced` flag:

- `pop`: a quick swell and settle, for controls and 3D nodes.
- `drop_in`: a 3D node falls into its place and lands with a squash.
- `rise_and_fade`: a control floats up while fading, then is removed.

With `reduced` true, or when the target is not in the scene tree, nothing
moves: the target is put in its final state at once. `rise_and_fade` still
fades and removes its target when reduced.

## Feel

- It creates a `SoundPlayer` and registers the placeholder kit.
- `cue(name, haptic, pitch)` plays a sound and, when a kind is given,
  vibrates. It emits `cued(name)` every time it is asked, heard or not.
- `apply_setting(key, value)` follows the settings `sfx_volume`,
  `music_volume`, `haptics` and `reduced_motion`. Unknown keys and values of
  the wrong kind are ignored.
- `SETTINGS` lists the sound, vibration and reduced-motion settings with
  labels and defaults, for a game to define on its settings store. Music
  volume is listed separately, for games that have music.
- With `enabled` false, cues do nothing, motion is skipped and music stops;
  music that is wanted starts again when it is turned back on.
- Music is switched off for now (since 2026-12-01): while `Feel.MUSIC_PLAYS`
  is false nothing is played, a game's own recording included. The mood
  asked for, the volume setting and `make listen` carry on as before, so
  setting the constant to true brings the music back.
- `play_music(mood)` asks for the tune of one of MusicKit's moods, which
  then plays, repeating, for as long as the node is enabled. A tune already
  playing is left alone. A mood there is no tune for returns false and
  changes nothing. `stop_music()` wants none. `music` is the mood wanted,
  and `music_changed(mood)` is emitted when that changes, heard or not.
- A tune is made the first time it is wanted, on a worker thread, and
  starts when it is ready; about a tenth of a second on a desktop. Where
  there is nothing to hear with, as in a headless run, none is made and
  `music_playing()` stays false.
- `jolt(camera, strength)` jolts the picture a camera shows: six swings
  from side to side of 0.04 seconds each, the first `strength` metres at
  the camera and each one less, ending where it began. It moves only the
  camera's own offsets, so whatever aims the camera is not disturbed. A new
  jolt replaces one still going on the same camera. It returns the tween,
  or null and does nothing with reduced motion, with `enabled` false, with
  no strength, or for a camera that is not in the scene.

## AudioFiles

A game's own recorded sounds, found by their file names, so that they
replace the synthesised ones with no change to the game's code.

- The directory is `res://audio`. A file there is the sound of its name:
  `tap.wav` is `tap`. `.ogg`, `.wav` and `.mp3` are sounds; anything else is
  left out. When a sound has files of more than one kind, the first of
  those three is used.
- `named(files)` does that for a list of file names. An exported game lists
  `tap.wav.import` where the project had `tap.wav`; both are the sound `tap`.
- `load_all(directory)` returns names to streams. A directory that is not
  there gives none, and so does a file that cannot be read. A file in the
  project is read as the engine imported it; one elsewhere, as it stands.
- `repeating(stream)` makes a piece of music go round: it turns looping on
  for an Ogg or MP3 stream, and for a WAV that was not already set to loop.
- When Feel becomes ready it takes these in place of the kit:
  `use_recorded(directory)` registers each file under its name, so a file
  of a name the kit lacks is a new sound to cue, and keeps the one named
  `music` aside. While there is one, it is what plays whenever music is
  wanted, whatever the mood asked for; `has_recorded_music()` says so.
  Set `audio_directory` before the node is in the scene to look elsewhere.
- Seen working with WAV, Ogg and MP3 files, from an exported pack as well
  as in the project. Not
  provided: a different recording for each mood, or for menu and play.

## MusicKit

Placeholder music made from arithmetic, as SoundKit's sounds are.

- There is a tune for each of five moods: `calm`, `bright`, `tense`,
  `playful` and `dark`. `has_mood(mood)` says whether there is one.
- `samples(mood)` is the tune as mono floats in -1…1: a line of plucked
  notes over a bass an octave below, on a five-note scale, 32 beats long.
  It is the same every time. It starts and ends in silence, and
  `stream(mood)` repeats from its end, so there is no click where it comes
  round. `seconds(mood)` is its length: 8 to 14 seconds.
- A mood there is no tune for gives no samples, no stream and 0 seconds.
- `pitch(root, scale, step)` is the pitch of a step of a scale; a step
  past the scale's end is in the octave above.

## Hearing them without a game

`write_audio.gd` is a script the engine runs from a project
(`-s res://addons/feel/write_audio.gd -- --out=DIRECTORY`, with or without
a window). It writes every sound of `SoundKit` as `<name>.wav`, the name a
recording of it would need in the audio directory, and every tune of
`MusicKit` as `music_<mood>.wav`, and prints a line for each with its
length. It writes the synthesised ones whatever recordings the project has.
Without `--out`, or when a file cannot be written, it writes an error and
ends with a failure. `make listen` runs it, into `listen/` in this
repository and `.cache/listen/` in a generated project, where the engine
will not take the files for the game's own. The script is part of the
addon and so goes out with an exported game, where nothing calls it.

## Not provided

- Recorded sounds and composed music; both kits are synthesised
  placeholders that nobody has listened to.
- Different music for the menu, for play and for the results.
- Positional audio, ducking, effects and per-sound volume.
- Finer vibration patterns and platform haptic engines.
- Particles and animation of 3D models. A lasting shake, as for an
  earthquake; `jolt` is one blow.
