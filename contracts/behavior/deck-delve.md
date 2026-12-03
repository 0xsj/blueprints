# Deck delve

Status: implemented in `blueprints/deck-delve`. The rules and the scene are
checked by headless tests under Godot 4.7.2. See
[readiness](../../docs/READINESS.md) for what has been run on devices.

A run is a row of stages: fights, harder fights, rests and a last fight.
In a fight the player spends energy on cards from a hand drawn from their
deck, against enemies that show what they will do next. A fight won adds a
card to the deck. Health is carried from one fight to the next, and at no
health the run is lost.

## Rules and scene

`rules/` holds the game: `DeckDefinitions`, `DeckBattle`, `DeckRun` and
`DeckPilot`. They use no nodes, input, clock or files beyond the
definitions file, and take their chances from the run's seed alone.
`game/` holds the scene, the drawing, the HUD and `CardFace`, and asks the
rules for every decision.

## Definitions

Content is read from `data/deck.json` through the data addon and checked on
the way in. An invalid file yields a `definitions_invalid` failure listing
every problem; a missing file yields `definitions_missing`. Nothing is
silently repaired.

- `player`: `health`, `energy` a turn, `hand` (cards drawn a turn) and
  `most_in_hand`, which must not be less than `hand`.
- `run`: `rest_heal` (a share of the most health), `reward_offers` (1 to
  4), `rare_chance`, `grow_a_stage`, `weak_factor` and `exposed_factor`.
- `cards`: each has an `id` (no two alike), a `name`, a `description`, a
  `cost` (0 to 9), optionally a `rarity` (`starter`, `common` or `rare`;
  common unless said) and `exhaust`, and `effects`, each with `do`
  (`damage`, `block`, `draw`, `energy`, `weak` or `expose`), an `amount`
  and optionally `times` and `all`. At least one card must be common.
- `enemies`: each has an `id`, a `name`, a `health`, optionally a `size`
  and `color`, and `moves`, each with `do` (`attack`, `block`, `weaken` or
  `expose`), an `amount` and optionally `times`.
- `encounters`: each has an `id`, optionally a `tier` (`fight`, `elite` or
  `boss`; fight unless said) and 1 to 3 `enemies`, which must exist.
- `starter_deck`: up to 60 card ids, which must exist.
- `stages`: up to 40, each `fight`, `elite`, `rest` or `boss`. Every kind
  but rest must have an encounter of its tier.

## A fight

`DeckBattle.create(...)` shuffles the deck into a draw pile, stands the
enemies, and begins the first turn.

- A turn begins with no block, the full energy, and `hand` cards drawn.
  When the draw pile runs out the discards are shuffled into it. A card
  drawn with `most_in_hand` already held goes to the discards.
- `play(hand_index)` plays a card for its cost and does its effects in
  order. It fails with `over`, `no_card` or `cannot_afford`. A played
  card goes to the discards, or out of the fight if it exhausts.
- `aim(index)` picks the enemy that aimed effects go at. It fails with
  `bad_target` for an enemy that has fallen or is not there. When the
  enemy aimed at falls, aim moves to the first still standing.
- Damage lands as `amount`, times `weak_factor` if the attacker is weak,
  times `exposed_factor` if the target is exposed, rounded down. Block
  takes it first. An attack of several hits is blocked hit by hit.
- `end_turn()` drops the hand, then each standing enemy in turn loses the
  block it had and does the move it showed: an attack on the player, block
  for itself, or turns of weak or exposed for the player. Then every
  count of weak and exposed, the player's and the enemies', goes down by
  one, and a new turn begins.
- `intent(index)` is what an enemy will do next: for an attack, what each
  hit would take as things stand. `incoming()` is what the attacks shown
  would take off the player's health this turn, block counted.
- An enemy's moves go round in order. Its health and its hits are
  multiplied by 1 and `grow_a_stage` for every stage behind it.
- The fight is won when the last enemy falls and lost at no health.
- `events` reports `turn_started`, `played`, `blocked`, `enemy_hurt`,
  `enemy_fell`, `enemy_acted`, `hurt`, `won` and `lost`.

## A run

`DeckRun.create(definitions, seed)` begins at the first stage with the
starter deck and full health. The same seed played the same way goes the
same way.

- A fight stage picks one of its tier's encounters by chance. `settle()`
  takes in a fight that has ended: lost, the run is `LOST`; won, the
  health left is kept and the run is `REWARD`, or `WON` after the last
  stage.
- In `REWARD`, `reward_offers` different cards are on offer, each rare
  with `rare_chance` and otherwise common, never a starter. `take(index)`
  adds one to the deck, or none for -1, and goes to the next stage. It
  fails with `no_offer` or `bad_choice`.
- A rest stage is `REST`. `rest()` gives back `rest_heal` of the most
  health, never past it. `forget(deck_index)` takes a card out of the
  deck for good; it fails with `deck_too_small` at five cards and
  `no_card`. Either goes to the next stage, and both fail with
  `not_resting` anywhere else.
- `to_dictionary()` is the run as it stood on coming to the stage it is
  at. `restore(definitions, data)` takes it up there: a fight begins
  afresh, with the hand and the enemies it began with. Anything that does
  not fit is refused with `save_incompatible` and every problem listed.

## The pilot

`DeckPilot` plays by a plain plan. In a fight it aims at whoever has least
health and block left, and plays the card worth most to it: finishing an
enemy first, block up to what is coming, then damage, with something for
drawing, energy, weakening and exposing; it ends the turn when nothing it
can pay for is worth playing. It takes a rare card on offer, else the
first, and none past 22 cards. At a rest it rests below 65% health and
otherwise forgets a starter card from a deck of more than eight.

## The scene

- A fight stands behind the menu.
- New game begins a run, after asking when one is saved. Continue takes
  the saved run up at the start of the stage it had reached.
- The top left shows the stage and its kind, the health, and the player's
  block and what ails them. Each enemy has a panel along the top with its
  name, health, block, what it will do next and what ails it; pressing
  one aims at it, and the one aimed at is marked.
- The hand is a row of cards along the bottom, each with its cost, name
  and what it does; pressing one plays it, and one that cannot be paid
  for is greyed. The cards narrow as the hand grows. Above the hand are
  the energy, the sizes of the draw and discard piles, Deck and End turn.
- Deck shows every card in the deck. Closing it goes back to whatever it
  was opened over.
- When a fight ends the floor is looked at for 0.7 seconds, or not at all
  with reduced motion. Then, won, a sheet offers the cards with Take none;
  lost, the results come.
- At a rest a sheet offers Rest, with the health it gives, and Forget a
  card, greyed when the deck is at its smallest, which opens the deck to
  pick one from.
- The run is saved on coming to each stage and forgotten when it ends.
- The results say The delve is done or You fell, the stage reached or the
  health left, the fights won and the size of the deck, how the stage
  compares with the best, and the seed. The furthest stage and the most
  health left on winning are kept between runs.
- Tips teach playing a card, the enemies' intents and aiming, and ending
  the turn.
- `game_started` is tracked when a run begins and `game_finished` with
  whether it was won, the stage, the health and the size of the deck when
  it ends.

## Verified by tests

- The shipped content loads: a run that ends on a boss, with a rest and a
  harder fight on the way.
- Over thirty seeds the pilot ends every run, gets past half way in each,
  and wins between one in five and nine in ten. Ending every turn at once
  loses the first fight.
- A run saved and restored begins its stage with the same hand against
  the same enemies. The same seed goes the same way.
- The scene is played by its buttons from the menu through a fight, a
  card taken, a rest, the deck, a run lost and a run won, in English and
  Spanish, at the largest text and in a made-up language two fifths
  longer, with everything fitting.

## Not covered

- Nothing has been played by a person: whether a turn has real choices in
  it, whether the cards offered matter, and whether a run is the right
  length are unjudged. The pilot does not plan a turn ahead.
- Enemies act all at once when the turn ends; the screen does not show
  them one by one.
- One row of stages, with no choice of path, no shops, relics or potions,
  and nothing kept between runs but the bests.
- A card's description is written by hand and can disagree with what the
  card does.
- A run left in the middle of a fight begins that fight again, which
  lets a player take a bad fight twice.
