# Beat lanes

Status: implemented in `blueprints/beat-lanes`. The rules and the scene are
checked by headless tests under Godot 4.7.2. See
[readiness](../../docs/READINESS.md) for what has been run on devices.

A song sends notes down lanes to a line. A lane is tapped as its note
reaches the line; how near the note's time the tap comes decides what it
is worth. A song wins up to three stars, and winning one opens the next.

## Rules and scene

`rules/` holds the game: `RhythmDefinitions`, `RhythmRun` and
`RhythmPilot`. They use no nodes, input, clock or files beyond the
definitions file. A run is told what time it is in the song; it never
reads a clock. Only the pilot uses chance, from a seed. `game/` holds the
scene, which owns the time, and asks the rules for every decision.

## Definitions

Content is read from `data/rhythm.json` through the data addon and checked
on the way in. An invalid file yields a `definitions_invalid` failure
listing every problem; a missing file yields `definitions_missing`. Nothing
is silently repaired.

- `timing`: `lanes` (2 to 6, default 4), and `perfect`, `good` and `miss`
  in seconds, each not more than the next.
- `scoring`: points for a `perfect`, a `good` and a `hold` kept,
  `combo_step` and `most_multiplier`.
- `stars`: the accuracy, from 0 to 1, that `three`, `two` and `one` take,
  each not less than the next.
- `songs`: up to 100. Each has an `id` (no two alike), a `name`, a `bpm`
  from 30 to 300, and `bars`, up to 400; optionally `lead_in` in beats
  (default 4), and a `root` in hertz and a `scale`, `major` or `minor`,
  for the music made from it.
- A bar is eight characters, one to an eighth note of four beats: `.`
  for nothing, a digit for a note in that lane counted from 1, or one of
  `a` to `f` for two lanes at once, or `-`, which holds the note or notes
  of the place before for an eighth more, over a bar line too. A `-`
  that does not follow a note or another `-`, any other character, a
  lane there is not, or a bar of another length is a problem. A song
  needs a note.
- A note's time is its beat times 60 over the bpm. A song runs two beats
  past its last bar.

## A go at a song

`RhythmRun.create(definitions, index)` begins at time 0 with every note
waiting.

- `advance_to(seconds)` moves the song on. Time only goes forwards. A
  note still waiting more than `miss` seconds after its time is missed,
  which ends the run of notes. At the song's length the go is over.
- `tap(lane)` strikes the earliest note of that lane still waiting and
  within `good` seconds of now, either side: perfect within `perfect`
  seconds, good otherwise. It fails with `no_note` when there is none,
  which counts a stray and ends the run of notes but costs no accuracy;
  with `bad_lane`; and with `over`.
- `tap(lane, early)` judges the tap as though it came that much sooner.
- Two notes at one time take a tap each.
- A note with a length, once struck, is held. It is kept, adding the
  hold points times the multiplier, when the song reaches its end with
  the lane still down, or when `release(lane)` comes within `good`
  seconds of that end. Released sooner it is dropped, which ends the run
  of notes and costs no accuracy. A tap on a lane lets go of it first. A
  held note never struck is only missed.
- `mean_lateness()` is how late the notes struck were on average.
- A note struck scores its points times the multiplier: 1, and one more
  for every `combo_step` notes in a row before it, up to the most.
- `accuracy()` is perfects plus half the goods, over the notes struck or
  missed so far; 1 before any.
- `stars()` is none until the song is over, and then by accuracy.
- `waiting(from, to)` is the notes still to strike in a span of time.
- `events` reports `struck` (note, lane, mark), `missed`, `stray`,
  `held`, `dropped` and `over`.

## The pilot

`RhythmPilot.new(seed, error, lets_go)` taps every note up to `error`
seconds early or late, by chance, and lets a share go by; a fourth value
makes every tap that much later. With none of them it strikes every note
perfectly. It never lifts from a held note. The same seed plays the same way.

## The scene

- The lanes lie behind the menu. New game opens the list of songs with
  the first open; a song with a star opens the next. Continue is offered
  once a star is won.
- Notes are drawn for a little over two seconds before their time,
  sliding to the line, and go when struck. A held note is drawn as long
  as it lasts, and what is left of it stays while it is held.
- A touch taps the lane whose pad it is in line with, at any height; off
  either side taps the lane at that side. On a keyboard D, F, J and K
  tap the lanes. A tap is placed in time between two frames. Lifting the
  finger, key or button lets go of the lane it went down on, unless
  another is still down there.
- A note struck lights its pad, bursts on the line, sounds its lane's
  pitch and shows Perfect or Good; a perfect vibrates. A note let go
  shows Missed. A stray tap sounds an error. A note kept to its end
  shows Held, and one dropped Let go.
- Settings has Tap timing, from 0.15 seconds early to 0.15 late, which
  is taken off every tap before it is judged, and is shown in
  thousandths of a second with its sign.
- The top left shows the song, the score, the run of notes with its
  multiplier, and a bar for how far through the song it is.
- While the song's music plays, the time is where the music has got to
  as it is heard. Music plays only while the feel addon allows it, which
  in this repository it does not; then the time is the frames', and
  nothing is made or played. `debug_music` plays a song with its music
  whatever the switch says.
- A song's music is made on another thread: for every open song when the
  list of songs is opened, and otherwise when a song is started. A song
  whose music is not ready waits at its start until it is.
- At the end a sheet gives a title by the stars, the share in time, the
  score and the counts; then the held notes kept, for a song that has
  any, or else the longest run; and, when eight or more notes were
  struck 25 thousandths of a second or more out on average, how early or
  late the taps came, in place of the longest run. With no star there is no Next.
  The best stars are kept and saved.
- Pausing stops the song. With reduced motion nothing bursts and the
  sheet comes at once.
- `game_started` and `game_finished` are tracked, the latter with the
  stars, the accuracy, the score and the longest run.

## Verified by tests

- The shipped songs load, each busier than the one before.
- The pilot strikes every note of every shipped song perfectly, so every
  note can be struck; a song nobody plays wins nothing.
- Through the scene: a touch in line with each pad taps its lane, a
  near tap is good, a stray is heard, a note let go is missed, each star
  count has its title, the stars are kept, and a pause stops the song.
- The music made for a song is as long as the song and sounds where its
  notes are, and a held note rings for as long as it is held.
- A finger kept down keeps a held note and one lifted early drops it;
  taps that run late are told, and are perfect once the setting allows
  for them.
- The whole game is walked in English and Spanish, at the largest text
  and in a made-up language two fifths longer, with everything fitting.

## Not covered

- The music has never been heard with the game by a person. With the
  sound sent nowhere, a song played by where its music had got to struck
  every note perfectly (see readiness); whether the notes sit on the beat
  as heard through a phone's speaker is unknown until someone listens.
- Tap timing allows for taps that arrive late. Nothing allows separately
  for sound that is heard late, as over wireless headphones.
- There are no slides and no choice of difficulty for a song.
- Nobody has played it: whether the windows are fair to a thumb, and
  whether the charts are any fun, are unjudged.
