# Testing a scene

For a long time only the rules and the 3D views had tests, and the scene
scripts and HUDs were checked by screenshot. `SceneHarness` changed that. The
first scene test written with it found a real error in a scene that every
screenshot had missed.

## Tests run on the first frame

A node added to the tree while the tree is still being made, in the runner's
`_init` or `_initialize`, does not become ready until the first frame. A test
there finds every `@onready` member null. So the runner does all its work in
its first `_process`, where a scene added is ready at once.

## Time is moved by hand

`SceneHarness.play` calls `_process` on the nodes it is given. Three things
follow:

- `SimClock` discards frame time above a tenth of a second, so time is fed in
  tenths. Ten of them can come to a hair under a second, and a tick expected
  at exactly five seconds arrives at 5.1. Ask for a little more time than the
  ticks you expect, or check with a tolerance.
- Tweens and timers do not run. A scene that waits on a tween will wait for
  ever; the board game keeps its own `_wait`, which is why it can be tested.
  Turn reduced motion on to take animated waits out altogether.
- A node the tree has paused must be skipped, as the engine would skip it, or
  a paused game plays on.

## A signal is not a button

Emitting a HUD's signal skips whatever the HUD does before it emits. The
board game's hero picker hides itself and then emits `setup_done`; a test
that only emitted the signal left the picker open, and the game, rightly,
did nothing while it was. Do what the control does, in the order it does it.

## Keep the player's saves out

A scene opened without `--no-save` reads and rewrites whatever the person at
this machine last played. The harness passes `--no-save` to the App node
before the scene is ready, through `launch_arguments`, because by the time a
test could ask, the save has already been read.

## Sounds outlive the test

A cue played during a test is still playing when the engine exits, and is
reported as leaked. Turn the Feel node off in a scene test.
