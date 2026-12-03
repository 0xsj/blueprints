# Merge board

Status: implemented in `blueprints/merge-board`. The rules and the scene
are checked by headless tests under Godot 4.7.2. See
[readiness](../../docs/READINESS.md) for what has been run on devices.

A board holds things in chains. Crates hand out new things for energy;
two alike dragged together become the next of their chain; orders ask for
particular things and pay coins and experience. Energy comes back with
time. The game does not end.

## Rules and scene

`rules/` holds the game: `MergeDefinitions`, `MergeGame` and `MergePilot`.
They use no nodes, input, clock or files beyond the definitions file: the
game is told how much time has gone by, and takes its chances from its
seed. `game/` holds the scene, the drawing and the HUD, reads the clock,
and asks the rules for every decision.

## Definitions

Content is read from `data/merge.json` through the data addon and checked
on the way in. An invalid file yields a `definitions_invalid` failure
listing every problem; a missing file yields `definitions_missing`. Nothing
is silently repaired. Every number has a default; only `chains` is
required.

- `board`: `columns` (2 to 12) and `rows` (2 to 10), at most 80 squares.
- `energy`: `most`, `seconds` for one point to come back, `spawn_cost`,
  `refill_cost` in coins and the `refill_energy` it buys, and
  `level_energy` given for a level gained.
- `spawning`: `second_tier_chance` and `third_tier_chance`, which must
  not add up to more than 1.
- `orders`: `slots` (1 to 5), `two_item_chance`, `least_tier`,
  `tiers_above_level`, `most_tier` (not less than the least), and `coins`
  and `xp` paid for each first-tier thing asked for.
- `levels`: `xp_first`, `xp_step` and `most`.
- `chains`: up to 8. Each has an `id` (no two alike), a `name`, 2 to 12
  `items` and optionally a `color` and a `level` (default 1). A chain
  needs more items than the least tier orders ask for, and at least one
  chain must be open at level 1.
- `worth(tier)` is 1 at the first tier and double at each one up.

## A game

`MergeGame.create(definitions, seed)` begins with an empty board, full
energy and every order slot filled. The same seed played the same way goes
the same way.

- `spawn(chain)` puts a new thing on the free square nearest the middle
  of the board, for `spawn_cost` energy: the chain's first, or by the
  chances the second or third. It fails with `unknown_chain`, `locked`
  below the chain's level, `no_energy` or `board_full`, and then costs
  nothing.
- `move(from, to)`: onto an empty square the thing moves; onto another of
  the same chain and tier, not the chain's last, the two become the next
  tier on the square moved to; onto anything else the two change places.
  It fails with `off_board`, `same_square` or `nothing_there`.
- `sell(square)` removes a thing for half its worth in coins, at least 1.
- An order wants one thing or two, of chains that are open, each of a
  tier from `least_tier` to the player's level plus `tiers_above_level`,
  never above `most_tier` or the chain's last. It pays coins and
  experience by the worth of what it asks for.
- `deliver(index)` hands over what an order wants from the board, pays
  it, and opens a new order in its place. It fails with `no_order` or
  `not_ready`. One thing on the board does not count for two wanted.
- Experience gains levels, each taking more than the last, up to `most`.
  A level gained gives `level_energy`, and opens any chain of that level.
- `pass_time(seconds)` brings energy back, a point every `seconds`, up to
  `most`; the part of a point is kept. Time that is not a number or is
  less than none is none, and more than a week is a week.
- `buy_energy()` spends `refill_cost` coins for `refill_energy`, never
  past the most. It fails with `full` or `cannot_afford`.
- `to_dictionary()` and `restore(definitions, data)` save and load the
  whole game: the board, the orders, the energy and the chances. Anything
  that does not fit is refused with `save_incompatible` and every problem
  listed.
- `events` reports `spawned`, `merged`, `moved`, `sold`, `delivered`,
  `level_up` and `energy_bought`.

## The pilot

`MergePilot` plays by a plain plan: it hands over any order it can;
merges two things alike, lowest first, but not past the highest tier an
order wants of their chain, and keeps back one that an order wants as it
is; takes a new thing of a chain an order still lacks while there is
energy and room; sells what no order can use from a full board; buys
energy when it has the coins; and otherwise waits half a minute.

## The scene

- The saved board, or a new one, lies behind the menu.
- New game begins an empty board, after asking when one is saved.
  Continue goes on with the saved one.
- A strip along the top shows the level with a bar, the energy with the
  time to the next point, the coins, and a button that buys energy,
  greyed without the coins or with full energy.
- The orders are down the right: what each wants, by name and tier, and a
  button that hands it over for the coins shown, greyed until the board
  has it.
- A button for each crate is at the bottom left, greyed without energy or
  room, or saying the level it opens at.
- Dragging a thing more than 14 units lifts it; letting go over a square
  moves it there by the rules. Let go off the board, it goes back.
- A tap on a thing chooses it: its square is marked, and a panel names it
  with its tier and offers Sell for what it pays.
- Time goes by only while playing: not on the menu or while paused.
- The game is saved after everything the player does, on pausing and on
  going to the menu, with the time it was saved at. When it is read back
  the time since then is made up, as `pass_time` allows.
- Tips teach the crate, merging and orders.
- The highest level reached is kept between games.
- `game_started` is tracked when a new board begins, `order_delivered`
  with its coins and `level_up` with the level.

## Verified by tests

- The shipped content loads, with a chain that opens later.
- The pilot reaches level 3 to 8 in ten minutes of the game's time and
  level 8 or more in two hours more, with every chain open; after an hour
  the board is not choked and the energy is spent.
- A game saved and restored is the same and goes on the same way.
- The scene is played by touches: a crate, a drag that merges, a drag
  that moves and one put back, a tap and a sale, an order handed over,
  energy coming back and bought, and a board saved and continued with
  five minutes away made up; in English and Spanish, at the largest text
  and in a made-up language two fifths longer, with everything fitting.

## Not covered

- Nothing has been played by a person: whether dragging feels right,
  whether tokens with numbers on are enough to tell things apart, and
  whether the pace of energy is a pleasure or a wall are unjudged.
- Things are discs with their tier written on them; there are no
  pictures of a seed or a loaf.
- The crates are buttons, not things on the board, and there is nothing
  that makes things by itself over time.
- Nothing is said when the player comes back about what the time away
  gave them.
- The time away trusts the device's clock: setting it forward gives
  energy, up to a week's worth.
- The last level is the end of levels, not of the game; nothing marks it.
