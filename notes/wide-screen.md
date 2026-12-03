# Laying out for a wide screen

The first four games were built for a phone held upright and turned on their
side afterwards. What that taught:

- **The short side is what sizes text.** The theme is sized for a layout
  whose shorter side is 720 units. Turned sideways the layout is 1280 by 720
  and every size still reads the same in the hand.
- **Full-width panels do not survive.** Upright, a status panel across the
  top and an action panel across the bottom leave the middle free. Sideways
  they leave a slot. Every game ended with the same shape: status down the
  left edge, at a fixed width, and whatever is selected as one bar along the
  bottom or as part of the left column.
- **The camera is set off-centre to match.** With a column covering the left
  of the screen, the subject is framed a little to the right of the middle:
  the rectangle given to `frame` is shifted, not the bounds.
- **Lists go two across.** Six upgrades or four heroes in a column are
  taller than the screen; in a grid of two they fit.
- **Settings fill the height sooner than you think.** Six fit; the seventh
  did not, and the list now scrolls.
- **The shell lays itself out for either shape**, from the window's size, so
  the catalog can stay upright while the games are wide.

Not yet looked at: a phone with its cutout on a side, held both ways round.
