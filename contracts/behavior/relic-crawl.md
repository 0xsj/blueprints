# Relic crawl

Status: implemented in `blueprints/relic-crawl`. The rules and the scene
are checked by headless tests under Godot 4.7.2. See
[readiness](../../docs/READINESS.md) for what has been run on devices.

A hero seen from above fights through a dungeon floor by floor. Enemies
sleep in their rooms until the hero comes; a floor's boss opens the way
down. What enemies leave is gold and gear with random stats, and the hero
keeps what they carry from floor to floor and between sessions.

## Rules and scene

`rules/` holds the game: `CrawlDefinitions`, `CrawlHero`, `CrawlFloor`,
`CrawlRun` and `CrawlPilot`. Gear, the bag and the sheet that shows it
are [the gear kit](gear.md), and blows, skills, potions and what enemies
do are [the fight kit](fight.md); both began here. They use no nodes, input, clock
or files beyond the definitions file. A run is stepped 30 times a second
and takes its chances from its seed alone. `game/` holds the scene, the
drawing, the HUD and its pads, and asks the rules for every decision.

## Definitions

Content is read from `data/crawl.json` through the data addon and checked
on the way in. An invalid file yields a `definitions_invalid` failure
listing every problem; a missing file yields `definitions_missing`. Nothing
is silently repaired.

- `hero`: life, damage, speed, reach, arc, the seconds between blows, what
  a level adds, the xp for the first level and how it grows, the most
  level, potions to a floor and what one heals, the bag's size.
- `skills`: each `around` (a reach) or `dash` (a distance), with damage as
  a multiple of the hero's and a cooldown.
- `enemies`: each `melee`, `ranged` or `boss`, with life, damage, speed,
  reach, `windup`, `rest`, xp and gold, and for one that shoots a shot
  speed and a `volley`.
- `floors`: each with `rooms` (3 to 12), `packs`, a `boss` and optionally
  a `guard` and a `danger`. A boss or pack member that is not an enemy is
  a problem.
- `bases`, `affixes` and `rarities` for gear. Every slot, `weapon`,
  `armour` and `charm`, needs a base. A stat is one of damage, life,
  armour, crit, haste, leech, speed and cooldown.
- `finds` and `scaling`: the chance of a drop, how many a boss leaves,
  what each step of danger adds, and how much more dangerous the dungeon
  is each time round.

## Gear and the hero

- Things are made, compared, worn and sold as [the gear kit](gear.md)
  says.
- `CrawlHero` holds level, xp, gold, what is worn by slot, the bag, the
  floor and how many times the dungeon has been cleared.
- `stat(id)` is the hero's own plus everything worn. A hundred armour
  halves a blow taken. Crit is a chance of double damage; haste shortens
  the wait between blows; cooldown shortens skills' waits by up to three
  fifths; leech heals for each blow that lands.
- `equip(index)` wears a thing from the bag and puts what was worn there
  in its place. `sell(index)` turns one into gold. `take(item)` fails
  when the bag is full.
- `descend()` goes to the next floor; after the last the dungeon begins
  again with every floor more dangerous.
- `to_dictionary()` and `restore(definitions, data)` save and load the
  hero. A level, floor, base, rarity or stat the game does not have, a
  thing worn in the wrong slot, or a bag fuller than it can be is
  refused with `save_incompatible` and every problem listed.

## A floor

- `CrawlFloor.build(rooms, rng)` lays a chain of rooms, each east, north
  or south of the last, joined by passages. A body can stand wherever a
  room or passage has room for its radius. Walking slides along walls
  and is eased through a doorway it has only just missed.
- `CrawlRun.create(definitions, hero, seed)` begins the hero's floor: the
  first room empty, a pack in each room between, the boss and its guard
  in the last, all asleep.
- `steer(direction)` walks; `attack()` strikes once and
  `hold_attack(true)` goes on striking. A blow turns to the nearest
  enemy near enough and lands on every enemy within reach and arc.
- `use_skill(index)` fails with `cooling` until its wait is over. A dash
  goes the way the hero faces as far as the floor allows, strikes what it
  passes, and nothing hurts the hero for a moment after.
- `drink()` heals a share of full life; it fails with `no_potion` or
  `not_hurt`. Potions are refilled each floor.
- An enemy wakes when the hero is near and in sight, when the hero walks
  into its room, or when struck. Awake, it comes for the hero by way of
  the rooms between. Every blow is wound up before it lands, and lands
  only if the hero is still within reach; a shot is aimed where the hero
  stood when it was wound up, and ends at a wall. One that shoots backs
  away from a hero too near.
- A kill gives xp and may leave gold or a thing, always where the hero
  can walk. A level heals fully. Gold is picked up by walking over it and
  a thing when the bag has room.
- The boss dead, the way down opens where it stood, and it leaves things
  that are never of the commonest rarity. Standing on the way down ends
  the floor; so does the hero's life reaching nothing.
- `events` reports what happened, for the scene to show and sound.

## The pilot

`CrawlPilot` goes for the nearest enemy, strikes, uses a skill when it is
worth it, steps back from a heavy blow it can see coming, drinks when low,
picks up what falls and takes the way down. `manage(hero)` wears what
scores higher and sells the rest. It has no chance in it.

## The scene

- The floor the hero is on lies behind the menu. New game makes a new
  hero, after asking when there is one; Continue goes on with the one
  saved, at the start of their floor.
- A stick appears under a thumb on the left half of the screen. Round
  pads on the right strike, use each skill, drink and open the bag. Every
  touch is read by the scene, so a thumb on the stick and another on a
  pad work together; a pad is held by the finger that went down on it.
  Arrow keys, Space, J, K, L, Q and B do the same on a keyboard.
- A skill's pad shows its wait as a shade that sweeps away. A skill or
  potion that cannot be used sounds an error.
- The top left shows the floor, life, xp, level and gold. The boss's
  name and life show along the bottom while it is awake.
- A ring on the ground shows where a blow being wound up will land.
- The bag stops the game. It lists what is worn and each thing in the
  bag with its stats, whether it is better or worse than what is worn in
  its slot, and Wear and Sell.
- A floor cleared shows its time, the kills, the gold and the things
  found, and Go down; the last floor says the dungeon begins again. A
  fall says what is kept, which is everything, and offers Try again on
  the floor laid afresh. Either sheet opens the bag.
- The hero is saved when a floor ends, when the bag changes, on going to
  the menu, and every fifteen seconds of play. A floor half fought is
  not saved.
- The deepest floor cleared is kept as a best.
- `game_started` is tracked for each floor begun and `game_finished`
  with whether it was cleared.

## Verified by tests

- The shipped dungeon loads, each floor more dangerous than the last.
- Every floor laid from thirty seeds is a chain of rooms that stand
  apart with a clear way between neighbours.
- Each rule above, on a small dungeon made for the tests.
- The pilot clears the first floor from nothing, and every floor with a
  hero strong enough, so every room can be reached and every way down
  taken.
- Through the scene: one thumb walks while another strikes; the pads,
  the mouse and the keys; the bag's Wear and Sell pressed as buttons; a
  floor cleared, a fall, the last floor; a hero saved, closed and
  continued.
- The whole game is walked in English and Spanish, at the largest text
  and in a made-up language two fifths longer, with everything fitting.

## Not covered

- Nobody has played it. Whether the stick and pads sit under two thumbs,
  whether fights read at this size, and whether the gear is worth
  stopping for are unjudged. The numbers were set by the pilot.
- One hero, with no classes, no skill tree and two skills.
- Gear has no sets, no uniques and no crafting, and there is no town or
  shop: gold is counted and buys nothing.
- Floors are rooms in a chain: no side rooms, doors, traps, chests or
  secrets. Enemies walk straight and do not flank.
- Figures are capsules and nothing is animated.
- In Spanish a thing's rarity is not made to agree with its kind.
