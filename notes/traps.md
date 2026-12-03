# GDScript and engine traps

Each of these cost time here.

- **A new `class_name` needs an import.** A project that has not been
  imported since a class was added does not know its name, and every script
  that mentions it fails to compile. Run `make import` for each project.
- **A failed script leaves a headless run hanging.** Started with `-s` on a
  script that does not compile, the engine sits there. Run one-off scripts
  under a watchdog.
- **A typed array does not survive a ternary.** `a if c else [] as
  Array[Dictionary]` hands an untyped array to a typed parameter and fails at
  run time, only on the branch that is rarely taken. Use an `if`.
- **Dividing two untyped values cannot be inferred.** `var x :=
  float(d["a"]) / d["b"]` does not compile; give the variable its type.
- **Setting a basis wipes the scale.** A node turned each frame with
  `basis = …orthonormalized()` loses any scale set on it. Put the scale on a
  child.
- **`Motion.pop` resets scale to one.** It is for things whose rest scale is
  one. Do not pop a model drawn at another size.
- **A label that wraps asks for a great height before it has a width.** A
  container sized from its children's minimum size, measured before layout,
  is sized for that. One wrapped label made the settings list 200 units too
  tall. Do not wrap a one-line caption.
- **A minimum size is stale until the next layout.** After changing a grid's
  columns, measure it deferred.
- **Queued-for-deletion children still count.** `queue_free` leaves a child
  in its parent until the frame ends. Remove it first when the parent's size
  or child count is about to be read.
- **Numbers do not survive JSON exactly.** Money kept as a fraction drifted
  across a save. Keep what must be exact as whole numbers: the aquarium keeps
  owed income in millionths of a coin.
- **A lambda bound to an erase is not a callable you can connect.** Give the
  tween's `finished` a method.
- **Loading a path that is not there logs an engine error**, and the test run
  counts any engine error as a failure. Ask `ResourceLoader.exists` first.
- **The formatter can explode a dictionary of lambdas** past the lint's file
  length. A small helper function reads better anyway.
- **Scaling a particle node spreads the particles without enlarging them.**
  A burst sized for a close camera was a scatter of dots from far off. Set
  `scale_amount_min` and `scale_amount_max` as well. `LookEffects.burst`
  now does both.
- **A regular expression that removes a function can remove the rest of
  the file.** With dot-matches-newline on, `.*\n` runs to the end. Three
  scene files lost their last functions this way on 2026-11-26 and were put
  back from the session's record, because nothing since the first commit
  is committed. Remove code by exact text, and commit before a sweep across
  files.
