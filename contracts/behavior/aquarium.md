# Aquarium

Status: implemented in `blueprints/aquarium`. The rules, the tank layout, the
agreement between the content and the models, and the sums for time away are
checked by headless tests under Godot 4.7.2. The scene was exercised on macOS
with synthesised touches on 2026-11-25: starting an aquarium, buying
creatures, opening a tank and its residents, and continuing a saved aquarium
after two hours away. Device evidence is in
[readiness](../../docs/READINESS.md).

The player keeps tanks of sea creatures. Creatures get hungry and dirty their
water; looked after, they grow and draw paying visitors. There is no way to
lose and no end: the player works through goals that pay rewards and unlock
species. The species, tanks, upgrades, goals and events are content in
`data/aquarium.json`; the rules below are the same for any content.

## Content

- A kind of tank has a price and a capacity. The first kind listed is the
  tank a new aquarium starts with, empty and free.
- A species has a price, a size (the room it takes), an appeal (coins a tick
  when grown and content), an appetite (hunger gained a tick), a food cost,
  a school (how many of its kind it wants in its tank, itself included), a
  growing time and, optionally, the goal that unlocks it.
- An upgrade has a cost, the upgrades it needs first, and modifiers that
  last. An event has a weight, coins to give and modifiers that wear off.
- A goal has a kind, a target and a reward.
- At least one species must be available, affordable and small enough for
  the first tank at the start.
- Content with a mistake is refused, with every problem listed by location.

## Time

The scene decides how long a tick is. Each `step()`, in order:

1. Every creature gets hungrier by its appetite times the hunger rate, up to
   1, and a tick older.
2. Every tank gets dirtier by `dirt_per_size` for each unit of size living
   in it, times the dirt rate, up to 1. An empty tank stays clean.
3. Health is updated (below).
4. Visitors pay: the sum of every creature's income is added up, and whole
   coins go to the player. The part of a coin left over is kept exactly, in
   millionths, for the next tick.
5. Every `event_every` ticks, with a chance of `event_chance`, one event is
   drawn by weight.
6. Timed modifiers move on a tick, and goals are checked.

## Mood, health and income

- A creature's mood starts at 1 and loses up to 0.7 as its hunger goes from
  0.5 to 1, up to 0.4 as its tank's dirt goes from 0.5 to 1, and 0.25 while
  fewer of its kind share its tank than its school wants. It never goes below 0.
- A creature with a mood below 0.4 is miserable. Each miserable tick adds one
  to its misery; each other tick takes two away.
- At `sick_after` misery it falls sick. It is well again when its misery is
  back to zero.
- At `leave_after` misery it leaves for good, and this is reported. Nothing
  is paid for it.
- A creature's income is its appeal, times `young_share` until it has lived
  its growing time, times its mood, times the income number. A sick creature
  earns nothing.

## Actions

Each returns an outcome; a refusal changes nothing and says why.

| Action | Effect | Refused when |
| --- | --- | --- |
| `buy_creature(species, tank)` | Pays the price and adds a creature, fed and newborn, named from the content's names | unknown species or tank, the species is still locked (the message names the goal), no room, not enough coins |
| `sell_creature(id)` | Removes it and pays `sell_rate` of its price | unknown creature |
| `move_creature(id, tank)` | Moves it | unknown creature or tank, already there, no room |
| `feed_tank(tank)` | Sets hunger to 0 for every creature there with hunger of 0.1 or more, for the sum of their food costs times the feed cost number, rounded up | unknown tank, nobody is hungry, not enough coins |
| `clean_tank(tank)` | Sets its dirt to 0 for `clean_cost` times the clean cost number | unknown tank, dirt below 0.05, not enough coins |
| `buy_tank(kind)` | Adds an empty tank | unknown kind, `max_tanks` reached, not enough coins |
| `replace_tank(tank, kind)` | Rebuilds a tank as another kind, keeping its creatures and water, for the new price less `sell_rate` of the old one | unknown tank or kind, already that kind, its creatures would not fit, not enough coins |
| `buy_upgrade(id)` | Applies its modifiers from now on | unknown, already owned, needs another first, not enough coins |

## Numbers that change

Upgrades and events change these through the modifiers addon: income, hunger
rate, dirt rate, feed cost and clean cost, which all start at 1, and
capacity, which is added to every tank and starts at 0.

## Goals

- A goal's kind is what it counts: creatures, species kept at once, grown
  creatures, content creatures (mood of 0.8 or more and not sick), tanks, or
  coins ever earned from visitors.
- A goal is done the first time its count reaches its target, after any
  action or tick. Its reward is paid once, and it stays done.
- A species that names a goal can be bought once that goal is done.

## Time away

`catch_up(ticks)` runs up to `catch_up_limit` ticks at once and returns how
many were asked for, how many were run and what was earned. Somebody minds
the place while the player is away, but only just. While catching up:

- a creature's hunger rises no further than 0.5 and a tank's dirt no further
  than 0.5, where each would begin to be minded; one already past that
  stays where it was;
- visitors pay `away_share` of what they would have;
- no event is drawn, and nobody leaves.

So the player comes back to creatures that want feeding and water that
wants cleaning, and to some takings, not to a disaster. A creature that was
already miserable when the player left may come back sick; afterwards none
has more misery than `sick_after`, so there is time to put it right.

## Reading the aquarium

- `tank(index)`, `creature(id)` and `goals()` return plain values.
- `income_rate()` is what the aquarium earns a tick as things stand.
- `feed()` keeps the 40 most recent happenings. `reported` counts every one
  since the game object was made, and `feed_since(reported_before)` returns
  those added since it was that number. None of this is saved.

## The suggested keeper

`suggest()` says what a simple keeper would do and `play_suggested()` does
it, for tests, captures and checking balance. It feeds and cleans first, and
keeps back enough coins to feed and clean everything. Then it completes a
school, or buys the species with the most appeal for its size, waiting up to
120 ticks' income for a better one. Then it buys upgrades, then another
tank once nothing it would buy fits in the ones it has, then rebuilds its
smallest tank as a roomier kind. It never sells.

With the shipped content and one tick taken as a second, this keeper, acting
every tick, met every goal and filled every spot within an hour on four
seeds, and lost no creature. After that it had nothing left to buy. That is
a perfect keeper, not a person.

Pace was set by simulation on 2026-11-25, with the same keeper looking in
only now and then. A fed creature starts to mind its hunger after about
four minutes and a full first tank its water after about eight. Looking in
every two minutes lost nothing against looking every second: every goal was
still met within the hour. Every five minutes left the last goal unmet
after two hours. Every ten minutes made creatures sick each time but lost none in two
hours. Twenty minutes in, an hour away paid about 2,100 coins against
about 6,500 for an hour at play, and coming back cost 54 to feed everyone.
Two hours is the most that counts. Nobody has played it by hand.

## Saving

- `to_dictionary()` returns the whole aquarium as JSON values, including the
  random stream, so a restored aquarium continues exactly as the original.
- `restore()` refuses anything that does not fit the content with
  `save_incompatible` and lists every problem. Nothing is repaired.

## Scene

- Landscape. Coins, income, the next goal, the Goals and Upgrades buttons
  and the last happenings run down the left; the tapped tank and what can be
  done to it are a bar along the bottom: what it is across the top of the
  bar, its buttons in a row below. At the largest text size the feed shows
  only the latest happening.
- A tick is one second of play. The aquarium runs only while it is being
  played: not on the menu, the pause screen or in the background.
- Whenever the player returns to play, from the pause screen, the menu or
  after closing the app, the seconds since they left are made up at once
  with `catch_up`. After 60 seconds or more a panel says how long they were
  away, how much of it counted when it was more than the limit, and what
  visitors paid. A device clock that has gone backwards counts as no time,
  and no more than 30 days is ever asked for.
- There is a spot for every tank the content allows, two to a row, each row
  on a taller plinth than the one in front. A spot without a tank shows a
  plus sign.
- A tank is drawn at a size and with furniture that depend on its kind. Its
  base carries its name and how full it is. Its water takes the kind's
  colour and turns green and cloudy as it gets dirty.
- Every creature is a model in its species' colour that swims about inside
  its tank. It is drawn small when newborn and reaches full size when grown.
  A hungry creature waits near the surface; a sick one turns pale, slows
  and sinks to the sand. Where a creature swims is for show only and is not
  saved.
- A tank says Sick, Hungry or Dirty across its top when it needs something,
  the worst of them first.
- Tapping a tank selects it and opens the bar with its room, its water, how
  many are hungry or unwell, and buttons to feed, clean, add a creature, see
  its residents and rebuild it. Feed and Clean show their price and are
  disabled when they would be refused, as is every entry in the lists.
- Tapping an empty spot offers the kinds of tank. A new tank takes the next
  free spot, whichever was tapped.
- The list of creatures to buy shows each species' picture, price,
  description, room and what it earns a minute when grown, or the goal that
  unlocks it. It stays open, so several can be bought in a row.
- The residents list gives each creature's name, species, how it is doing
  (unwell, hungry, lonely, unhappy, growing or content) and what it earns a
  minute, with buttons to move it to another tank or sell it.
- The panel in the top left shows coins, income a minute, and the first goal not yet met
  with its progress and reward. Goals and upgrades each have a list. The
  last two happenings are shown below.
- Feeding drops food and brings the tank's creatures up to it; cleaning
  sends a rush of bubbles through the tank. Buying, feeding, cleaning,
  selling, a goal met, a creature falling sick, recovering or leaving, and
  an event each have a sound.
- What changes is also shown where it happens:
  - an arrival splashes in at the surface, and a creature that is sold or
    rehomed leaves bubbles where it was;
  - a creature that grows up sparkles;
  - a creature taken ill clouds the water round it, and one that recovers
    brightens it;
  - a tank's badge swells when what it asks for changes;
  - a new tank drops onto its plinth in dust, and a rebuilt one swells;
  - an upgrade makes every tank swell, and a goal met sends bubbles through
    every tank;
  - while visitors' takings come in, a coin rises from the top of a tank
    that has creatures, a different tank each time and no more often than
    every four ticks.
- Time made up after being away, and an aquarium that is continued, show how
  things stand without any of this.
- A new aquarium opens with its first tank selected.
- The aquarium is saved after every action, every ten ticks, and when play
  stops, together with the time. On start, a saved aquarium can be continued
  from the menu. Until the player starts one, the menu is shown over an
  aquarium a keeper has already stocked, which is never saved.
- Reduced motion holds the creatures, bubbles and food still, and shows
  none of what is listed above as happening.
- A new player is shown five tips, each pointing at what it is about and
  done once the player has done it or pressed OK: tap a tank, add a first
  creature, feed when someone is getting hungry, clean when water is getting
  dirty, and the Goals button once three creatures are kept. Show tips in
  Settings turns them off, or back on from the start.

## Offers

The aquarium defines three offers through the app's `offers`. It has no store
of its own: unless it was generated with a module that can make good on
them, none is ever shown.

- Coming back after a minute or more, when visitors paid anything, the
  Welcome back sheet has a button to double it for an advert. The coins are
  given only if the advert was watched to the end, once for each time away.
- The upgrades list starts with a sack of 500 coins to buy, as often as
  wanted. The coins are given only when it is paid for.
- Below the sack is a gold sign, bought once and kept: visitors pay a
  quarter more. Once it is the player's its button says Yours. The sign
  belongs to the player and not to one aquarium: whenever the store says it
  is owned, by a payment now, from before, or found by Restore purchases in
  the settings, the aquarium in play has it, a new one included. When the
  store does not say so, it comes down, so a saved aquarium opened by a
  build with no store earns as if it had never had one.
- `AquariumGame.set_perk(id, modifiers, held, text)` gives or takes away
  such an advantage and succeeds with whether anything changed; asking for
  what is already so changes and reports nothing. It is saved with the
  aquarium. `has_perk(id)` is whether it is held.
- Coins given either way are not takings: `AquariumGame.receive` adds them
  to the purse, up to its limit, and they count towards no goal.

## Languages

- The game is in English and Spanish. Its Spanish is `locale/es.po`, which
  is also what makes the settings offer a language; another language is
  another file beside it.
- Everything a player reads is translated: coins and income, the goal, the
  happenings, the tank bar and its buttons, every list (creatures to add,
  residents, where to move, tanks, upgrades, goals), the welcome-back
  sheet, the signs and badges on the tanks, the tips, the offers, and the
  names of tanks, species, upgrades, goals and events.
- A creature's own name is not translated.
- The rules word each happening in English. The HUD words it again in the
  player's language; an entry carries a `subject`, a `detail` and an
  `amount` where its text has them, for that purpose.
- The tank bar's buttons wrap a longer word onto a second line; they are
  never cut off.
- Text built in code is built again when the language changes, the signs
  on the tanks included.

## Not provided yet

- Breeding, illness that needs treatment, and creatures that do not get on.
- Decorations, staff and ticket prices.
- More to do once everything is bought.
- Tapping a creature itself, and dragging one between tanks.
- Notifications when the aquarium needs the player.
