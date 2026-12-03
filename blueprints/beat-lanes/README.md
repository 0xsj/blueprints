# Beat lanes

A blueprint for rhythm games: notes come down four lanes to a line, and
each is tapped as it gets there. How near the beat a tap lands is what is
scored, a run of notes multiplies the points, and each song wins up to
three stars. Some notes are held down to their end. Four songs are
shipped. The promised behavior is in
[the contract](../../contracts/behavior/beat-lanes.md).

## Run it

From the repository root:

```sh
make run PROJECT=blueprints/beat-lanes
make test PROJECT=blueprints/beat-lanes
```

On a keyboard the lanes are D, F, J and K.

## Layout

```text
rules/     the game, with no nodes: definitions, one go at a song, the automatic player
game/      the scene: the lanes and notes, the HUD, the song made from its chart
data/      rhythm.json: the timing, the scoring and the songs
tests/     headless tests for the rules and the scene
tools/     the automatic player for `make balance`, and the icon
addons/    links to the foundation addons and the levels kit the game uses
```

## Making it your own

- **A song:** an entry under `songs` in `data/rhythm.json`, with its
  `bpm` and its `bars`. A bar is eight characters, one for each eighth
  note: `.` for nothing, `1` to `4` for a note in that lane, and a letter
  for two lanes at once (`a` is 1 and 2, `b` 3 and 4, `c` 1 and 4, `d` 2
  and 3, `e` 1 and 3, `f` 2 and 4). A `-` holds the note before it for
  another eighth, so `1---` is lane 1 held for three eighths more. `lead_in` is the beats of nothing
  before the first bar.
- **Real music:** the music here is made from the chart by arithmetic in
  `game/rhythm_song.gd`: a note for every note and a bass on the beat.
  For a recorded track, load it in `_start_music` in `game/main.gd` in
  place of what `RhythmSong.stream` makes, set the song's `bpm` to the
  track's, and `lead_in` so that the first bar starts where the track's
  does. While music plays, the notes follow where the music has got to,
  not the frames.
- **Music is switched off for now.** `Feel.MUSIC_PLAYS` in the feel addon
  is false in this repository, and the song's music obeys it. Until it
  is true the game is played to what is seen, and each note struck
  sounds its own pitch, so the player plays the tune.
- **How strict it is:** `timing` in the data holds the seconds either
  side of a note that count as perfect and as good, and how late a note
  is before it is missed. `stars` holds the share in time each star
  takes. `make balance BLUEPRINT=beat-lanes` says what a player with a
  given looseness of timing wins.
- **Lanes:** `timing.lanes`, from 2 to 6. The lanes are laid and coloured
  to match; the keys and chord letters are in `game/main.gd` and
  `rules/rhythm_definitions.gd`.
- **Latency:** Settings has Tap timing, a slider from 150 thousandths
  of a second early to as much late, taken off every tap before it is
  judged, and shown as a number such as +30 ms. When a song's taps ran 25 or more out on average, its sheet
  says by how much, which is the number to move the slider by. There is
  no separate setting for sound that is heard late.
- **Hearing the music while it is switched off:** `debug_music` plays a
  song with its music whatever the switch says, tapped perfectly by where
  the music has got to, and prints where the song is by its sound and by
  the frames:
  `godot --path blueprints/beat-lanes -- --no-save --show=debug_music:0`
- **Sound:** the other sounds are synthesised placeholders from the feel
  addon. Put recorded audio under the same names in `audio/`.
- **Identity:** the bundle and package identifiers and the team in
  `export_presets.cfg` are placeholders. The icon is drawn from the shapes
  `tools/icon.gd` arranges; `make icon PROJECT=blueprints/beat-lanes`
  draws it again.

## Captures

`addons/testing/capture.gd` opens the game and saves a screenshot. For a
picture of the third song half played:

```sh
godot --path blueprints/beat-lanes -s res://addons/testing/capture.gd -- \
  --out=/tmp/shot.png --no-save --call=debug_play --arg=2
```

`debug_fresh` shows the first song as its first note comes,
`debug_levels` the list of songs and `debug_finish` a song's sheet. On a
device, a debug build opens the same way with `--show=debug_play:2`.
