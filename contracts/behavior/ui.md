# UI

Status: implemented in `foundation/addons/ui`. Checked by headless tests under
Godot 4.7.2 on 2026-11-24; the safe-area result was observed once on an
Android emulator with a camera cutout.

The addon depends on nothing else. It holds what the HUD and the shell both
need: one look, and one way to stay clear of screen cutouts.

## UiTheme

- `build(font_size)` returns a theme with styled panels, buttons in every
  state, switches, sliders and progress bars, and a default font size. The
  default size suits a layout whose shorter side is 720 units: 1280 by 720
  for a wide screen. A size below 8 is raised to 8.
- The theme names its colours as constants: ink, accent, good, bad, panel,
  control and track.
- Text is set in Fredoka, a rounded variable typeface shipped with the addon
  under the SIL Open Font License, at weight 500. `font(weight)` returns it at
  a weight from 300 to 700, and `make_title(label)` gives a label the heading
  size and weight 600. If the font file is missing, the engine's own font is
  used.
- Fredoka has the letters of Western European languages and Hebrew, and
  not those of Polish, Czech, Turkish, Romanian, Vietnamese, Greek,
  Russian, Arabic or any East Asian language. A letter it lacks is looked
  for in `fallbacks()`: the fonts a game puts in `res://fonts`, in the
  order of their names. A letter none of them has is left to the device,
  which may draw it from a font of its own.
- A fallback also sets how tall a line of text is, so adding one can move
  a layout. The engine's own font is not used as one for that reason.
- `lacks(text)` is the characters of a text that neither the typeface nor
  its fallbacks can draw, each once. A test in the addon fails when a
  translation file in the project uses one, and each game's translation
  test fails when a screen it walks shows one.

## UiArrow

- `UiArrow.create(side)` is an arrow drawn in the ink colour in a square
  `side` units across. `degrees` is which way it points: 0 to the right,
  90 up. It is drawn, not written, because the typeface has no arrows.
- `button(text, min_width)` returns a button at least `TOUCH_HEIGHT` tall.
- `box(color, corner, padding)` returns a filled rounded style.

## SafeArea

- `insets(window_size, safe_rect, view_size)` returns how far content must
  stay from each edge, in viewport units: the gap between the window and the
  safe rectangle on each side, scaled from window pixels to the viewport.
- Every inset is zero or more. A safe rectangle larger than the window gives
  zeros, as does a zero or non-finite input.
- `current(viewport)` measures the running screen. Outside phones and tablets
  it returns zeros, because desktop platforms report the safe area in screen
  coordinates.
- `apply(container, extra)` sets a margin container's margins to the current
  insets plus `extra`. `follow` does that now and again whenever the window
  changes size, until the container leaves the tree.

## UiParts

Small controls every HUD ends up making.

- `outlined_label(font_size)` is white text with a dark outline, for words
  drawn straight over the game: a feed, a hint. Touches pass through it.
- `small_label(text)` is a label in the small size. `meter(height)` is a
  thin progress bar with no number on it.
- `floating_label(text, good, font_size)` is heavy white text outlined in
  the good or the bad colour, with its own theme so it can go on any layer,
  to float up from where something happened. It carries the metadata
  `fit_free`, so a test of what fits the screen leaves it be. `centre_on(control, point)`
  puts a control's middle on a point whatever its text makes its size.
- `clear(container)` takes every child out of a container at once and
  frees it afterwards. A list of buttons built again because one of them
  was pressed must be emptied this way: a button cannot be freed while
  its own press is being answered, and the engine refuses, leaving the
  old buttons beside the new.

## UiSheet

A panel in the middle of the screen over a dimmed game, for a choice, a list
or a message.

- `UiSheet.create(theme, width, title)` returns a closed sheet. Its panel is
  solid, so controls underneath do not show through. Controls go in
  `content`, a column under the title; an empty title hides the heading.
- `open()` shows it. While it is open nothing behind it can be touched.
  `close()` hides it and emits `closed`, once; closing a closed sheet does
  nothing.
- `add_list(height)` adds a column that scrolls inside a window of that
  height and returns it. `add_close_button(text)` adds a button that closes
  the sheet.
- `add_corner_button(text, tip)` puts a small button (84 by 72 units) at
  the right of the heading and returns it; the heading stays centred, and
  its row stays when the title is empty. `UiSheet.corner_button(text, tip)`
  makes the same button for a sheet that lays out its own heading. It is
  for what would otherwise sit over the sheet's corner, as a pause button
  does.
- `add_snug_list(most, parent)` adds a column that is as tall as what is
  in it, up to `most` units, and scrolls beyond that. It goes in `parent`
  when one is given, which must be inside the sheet, and otherwise in
  `content`. It is for rows that are usually all on show but may not be in
  a longer language or at a larger text.
- A sheet keeps to the screen it is on. It is never wider than the screen
  less a margin, whatever width was asked for, and each list, snug or not, is shorter by
  as much as the screen is shorter than the game was designed for, down to
  a least height. `fit()` does this; it runs when the sheet enters the
  tree, when it is opened and when the screen changes. What is put in a
  sheet must itself be able to narrow.

## TextSize

A setting for players who want larger words.

- `TextSize.SETTING` is a choice of `standard`, `large` and `largest`,
  ready to define on a settings store; the app addon defines it for every
  game. `factor(choice)` is how many times larger the interface is drawn:
  1, 1.1 and 1.2. Anything that is not a choice gives 1.
- `apply(choice, node)` sets that on the window the node is in and returns
  the factor, or 0 for a node in no window. The whole interface is
  enlarged, buttons as well as words, so what is easier to read is easier
  to press. The 3D picture is not changed.
- An enlarged interface has less room, in its own units: at the largest
  size a screen designed 1280 by 720 has about 1067 by 600. Every screen
  must still fit there. `lost(node)` is how much less room there is than
  the game was designed for, never negative, so a wider phone at the
  standard size has lost nothing.
- `feed_lines(node, usual)` is how many lines a feed shows: the usual
  number, or one when the screen is more than 60 units short.

## UiCoach

Points something out to a new player.

- `show_tip(id, text, target)` shows a callout with the text and an OK
  button beside a point on the screen, and a ring pulsing round that point.
  Called again with the same id it only moves, so it can follow something
  that does. A different id replaces what was showing.
- The callout sits centred above its target, or below when there is no room
  above, and always wholly on the screen: `place(target, size, screen)` is
  where.
- Only the callout takes touches. The ring and the rest of the screen do
  not, so the thing pointed at can be pressed through it.
- OK hides the tip and emits `dismissed` with its id. `hide_tip()` hides it
  without that. `showing()` is the id on show, or empty.
- `still` stops the ring pulsing.

## ThumbStick

A stick that appears under the thumb, for a game steered by one. It reads
no input itself; a scene hands it what happened, and it draws itself.

- `pressed(at)` centres it there; `moved(at)` says where the thumb is now;
  `released()` puts it away.
- `direction()` is from where the thumb went down to where it is, as a
  share of `reach`: nothing while it is not held or pushed less than
  `dead` of the way, and never longer than 1.
- It is drawn only while held. It moved here from the arena survivor when
  the relic crawl became the second game to use one.

## ThumbPad

A round button under a thumb, for a game that also has a stick. Buttons of
the usual kind answer only the first finger on the screen, so a scene with
a stick reads every touch itself and asks its pads what they cover.

- `ThumbPad.new(id, text, radius)`; `centre_at(point)` places it and
  `centre()` says where it is on the screen.
- `covers(point)` is true on the pad and a little past its edge, and
  never while it is hidden.
- `held` draws it pressed; `share`, from 1 to 0, shades it as a wait that
  sweeps away. Its words are a label, so they are translated and checked
  for fit like any other.
- It moved here from the relic crawl when the realm walk became the
  second game to use one.

## SwipeReader

Turns one finger's press, movement and release into a swipe. It reads no
input itself; a scene hands it what happened.

- `pressed(at)`, `moved(at)` and `released(at)` are told where the finger
  is. `moved` and `released` return `LEFT`, `RIGHT`, `UP`, `DOWN` or
  `NONE`.
- A swipe is said once for each touch, the moment the finger has gone
  `distance` units (36 unless changed) from where it went down, in
  whichever of the four ways it has gone furthest. A flick that ends
  before it was seen moving is said on release. A tap is not a swipe.
- Used by the lane runner and the crate pusher.

## Not provided

- A text size larger than a fifth above the standard, or one that follows
  the device's own setting.
- Tables and toasts, and sheets that slide or stack.
- Dark mode, text scaling from the system, and right-to-left layout.
- Landscape and tablet layouts beyond what the insets give.
- Icons, and typefaces for scripts Fredoka does not cover.
