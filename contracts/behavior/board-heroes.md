# Board heroes

Status: implemented in `blueprints/board-heroes`. The rules, the board layout
and the agreement between the models and the code that shows them are checked
by headless tests under Godot 4.7.2. The scene was exercised on macOS with
synthesised touches on 2026-11-24: starting a game from the hero picker,
rolling, buying, computer players taking their turns, a game ending, and
continuing a saved game after a restart. Device evidence is in
[readiness](../../docs/READINESS.md).

Two to four players take turns around a loop of spaces, buying property,
upgrading it and paying each other rent. Each plays a hero with a standing
bonus and a power. The names, prices, heroes and events are content in
`data/board.json`; the rules below are the same for any content.

## Content

- The board is 8 to 48 spaces in order. The first, and only the first, is the
  start. A space is the start, a property, an event, a rest or a tax.
- A property belongs to a district and has a price and a base rent. Every
  district has at least one property, and the board at least two.
- A hero has modifiers that are always on, and a power with a kind, a
  cooldown and whatever its kind needs.
- An event has a weight and any of: cash to gain or lose, spaces to move, and
  modifiers.
- A hero's standing modifiers must not be timed. A power's and an event's
  must be, so that they wear off. All must name a number a player has (see
  below).
- Content with a mistake is refused, with every problem listed by location.

## Turns

- Seats play in order. The game starts in round 1; the round goes up each
  time play returns to the first seat.
- A turn is: optionally use the power, then roll. The dice, plus the player's
  move bonus, are how far they move; never less than one space.
- Passing or landing on the start while moving forward pays the lap bonus.
- Then the space is dealt with:
  - A property nobody owns: the player is offered it at their buying cost,
    if they can afford it.
  - A property another player owns: the player pays rent to the owner.
  - The player's own property below the top level: they are offered an
    upgrade at their upgrade cost, if they can afford it.
  - A tax space: the player pays its amount to the bank.
  - An event space: one event is drawn by weight and applied.
  - The start or a rest: nothing.
- An offer is accepted or declined, and either ends the turn. Without an
  offer the turn ends by itself.
- An event that moves the player deals with the space they reach, except that
  a second event space does nothing. Moving backwards pays no lap bonus.

## Money

- Rent is the base rent, plus `upgrade_rent_step` of it for each level,
  multiplied by `district_bonus` when the owner holds every property in the
  district, by the owner's rent income and by the payer's rent paid, rounded
  to a whole number.
- An upgrade costs `upgrade_cost_rate` of the property's price, times the
  player's upgrade cost.
- A property is worth its price plus what its levels cost at the standard
  rate. A player's worth is their cash plus their property.
- A player who owes more than they have sells property to the bank, cheapest
  first, for `sell_rate` of its worth, until they can pay. The property goes
  back on sale at level 0.
- A player who still cannot pay hands over what they have and is out of the
  game. Players who are out are skipped.
- Cash never goes below zero.

## Heroes

A player's numbers, which heroes, powers and events change through the
modifiers addon: lap bonus, rent income, rent paid, buying cost, upgrade cost
and move bonus. One player's changes never affect another's numbers.

A power is used at the start of the player's turn, before rolling, and at
most once. Its cooldown is the number of the player's own turns before it is
ready again, counting the turn it was used in. A power that is refused is not
spent. The kinds:

| Kind | Effect |
| --- | --- |
| modifiers | Changes the player's numbers for a number of their own turns, counting this one |
| shield | The next rent the player owes is waived. Refused while one is already held |
| collect | Takes up to an amount from each other player's cash. Nobody sells or goes out for it |
| jump | Instead of rolling, moves to the next property ahead that nobody owns, and deals with it. Refused when every property is owned |

## Ending

- The game ends when one player is left, or when the last round has been
  played.
- The winner is the player still in with the highest worth. The earlier seat
  wins a tie. `standings()` lists everyone in order.

## Computer players

- A seat can be marked as a bot. The rules keep the mark and never act on it;
  the scene asks `suggest()` what a simple player would do and does it.
- The suggestion uses a power when it would have an effect, buys while that
  leaves enough for the board's dearest base rent, and upgrades while that
  leaves twice as much.
- With the shipped content, 400 simulated games at each table size all ended
  at the round limit or before, and each hero won within eight points of an
  even share: 40% to 56% with two players, 27% to 40% with three, 22% to 30%
  with four. That is the computer player against itself, not people.

## Saving

- `to_dictionary()` returns the whole game as JSON values, including the
  random stream, so a restored game continues exactly as the original would.
- `restore()` refuses anything that does not fit the content with
  `save_incompatible` and lists every problem. Nothing is repaired.

## Reading the game

- `turn` is how many turns have ended.
- `feed()` keeps the 60 most recent happenings. `reported` counts every one
  since the game object was made, and `feed_since(reported_before)` returns
  those added since it was that number. None of this is saved.

## Scene

- Landscape. Everything on screen keeps to a column down the left, with the
  board to its right: the players at the top, then the tapped space or the
  last happenings, and the turn's buttons at the bottom.
- One player plays against one to three computer players. Before each game
  the player picks a hero and the number of opponents; the opponents get the
  other heroes, in an order set by the game's seed. The choices are
  remembered until the app closes.
  The heroes are all on show unless long words at a large text leave no
  room, when they scroll.
- The board is laid out from the number of spaces. An even number runs round
  the edge of a grid of squares, starting at the corner nearest the player's
  right and going clockwise; an odd number sits on a circle.
- A property shows its district's colour along its inner edge and its price
  on its outer edge. An owned property carries a flag in its owner's colour,
  replaced by a larger building at each level. Start, event, rest and tax
  spaces each have their own colour and model, and a tax space shows its
  amount.
- Each player has a piece in their hero's colour, with the hero's own model
  when there is one. The piece whose turn it is stands on a white disc. A
  player who is out has no piece.
- A roll tumbles the dice in the middle of the board, then the piece hops
  space by space, then what happened is shown: buildings appear, gains and
  losses float above the pieces, and the HUD catches up. A piece moved by an
  event goes the shorter way round to where it ended. Nothing can be pressed
  until this has played out.
- The dice are shown for six-sided dice, up to three. Other dice are rolled
  without being drawn.
- On the player's turn the panel at the bottom of the column offers the hero's power and Roll; the
  power's button says how many turns remain when it is not ready. An offer
  replaces them with its price and Pass.
- A computer player waits 0.8 seconds before each thing it does, and does
  what `suggest()` says.
- The panel at the top lists the round and, for each player, their colour,
  name, number of properties held, whether they are safe from the next rent
  or out, and cash. The last three happenings are listed below it, or only the
  latest at the largest text size.
- Tapping a space marks it and shows its name, district, price, owner, level
  and current rent, or what its kind does.
- Buying and upgrading, rent and tax, laps and events, forced sales and the
  end of the game each have a sound, and the player's own a vibration.
- What a turn reports is also shown on the board where it happened, once the
  piece has arrived:
  - a piece raises dust where it lands;
  - a purchase raises dust in the buyer's colour, and an upgrade sparkles
    above the building;
  - rent flies as coins from the payer's piece to the owner's while the
    building that charged it swells; tax flies to the middle of the board
    and a lap's money flies from there to the piece;
  - an event's space swells and sparkles;
  - a shield that turns rent away shows as a dome over the piece, and a
    hero's power as a ring spreading from it;
  - a forced sale raises dust where the building stood;
  - a player going out leaves a cloud of ash, the word "Out!" and a jolt of
    the picture;
  - the winner's piece swells under three colours of confetti.
- Reduced motion shows none of these. A game that is continued, or a board
  that is laid out again, shows what stands on it without replaying any.
- The player's worth at the end of a game they won is kept as their richest
  win. From the second win on, the results screen says whether it is a new
  best or what the best still is. A game the player lost is compared with
  nothing.
- At the end the results screen names the winner and lists everyone's worth
  in order.
- The game is saved after every action and when it is paused, and removed
  when it ends. On start, a game in progress can be continued from the menu.
  A new game replaces the saved one only once Start is pressed in the hero
  picker.
- The hero picker covers the corner where the pause button is, so that
  button is put away while the picker is open and the picker has a small
  one of its own beside its heading.
- Behind the menu, before any game has been chosen, the board shows a game
  that is never played, saved or continued.
- The settings are sound volume, music volume, vibration, Reduce motion,
  Graphics and Text size. The music is MusicKit's `playful` tune.
  Reduce motion puts pieces, dice and buildings in place at once.
- `-- --no-save` neither loads nor writes a save; `-- --seed=N` makes every
  new game in the session game N.
- Two seats with the same hero would share a colour. The hero picker never
  produces that, and the rules allow it.
- A new player is shown three tips, each pointing at the button it is
  about and done once the player has pressed it or pressed OK: Roll, the
  first offer to buy, and the hero's power when it is ready. Show tips in
  Settings turns them off, or back on from the start.

## Languages

- The game is in English and Spanish. Its Spanish is `locale/es.po`, which
  is also what makes the settings offer a language; another language is
  another file beside it.
- Everything a player reads is translated: the round, the players' rows,
  the happenings, a tapped space, the turn's prompt and buttons, the hero
  picker, the tips, the results, and the names of spaces, districts, heroes,
  powers and events. A player is known by their hero's name, translated.
- The rules word each happening in English. The HUD words it again in the
  player's language from its kind, its player and its space; an entry also
  carries an `amount`, the `other` player and a `subject` where its text
  has them, for that purpose.
- The turn's two buttons wrap a longer word onto a second line; they are
  never cut off.
- Text built in code is built again when the language changes.
- The prices printed on the board are numbers and need no translation.

## Not provided yet

- More than one human player, by passing the phone or online. The rules
  support any mix of seats; the scene offers one.
- Trading between players, auctions, mortgages and selling by choice.
- Choosing which property to sell when short of money.
- Names on the board's spaces; a space's name is shown when it is tapped.
- Difficulty levels for the computer player.
