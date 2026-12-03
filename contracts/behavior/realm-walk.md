# Realm walk

Status: implemented in `blueprints/realm-walk`. The rules and the scene are
checked by headless tests under Godot 4.7.2. See
[readiness](../../docs/READINESS.md) for what has been run on devices.

A hero seen from behind walks an island. People give quests; camps of
enemies wake as the hero comes near; some things can be gathered. The hero
keeps their level, gear, quests and place on the island between sessions.

## Rules and scene

`rules/` holds the game: `RealmDefinitions`, `RealmWorld`, `RealmJournal`,
`RealmHero`, `RealmRun` and `RealmPilot`. They use no nodes, input, clock
or files beyond the definitions file. A run is stepped 30 times a second
and takes its chances from its seed alone. Gear is [the gear
kit](gear.md) and the fighting is [the fight kit](fight.md), with a leash
of this game's own. `game/` holds the scene, the drawing, the camera and the
HUD, and asks the rules for every decision.

## The land

`RealmWorld` gives the height of the ground at any place from a seed by
arithmetic, the same every time. The land falls away towards the edge of
its square and the sea is its rim; there is no water inland. A body stands
only on dry ground, and walking slides along the shore.

## Definitions

Content is read from `data/realm.json` through the data addon and checked
on the way in; an invalid file lists every problem.

- `hero`, `skills`, `enemies` (melee or ranged), gear tables, `finds` and
  `scaling`, as in the relic crawl; and for the hero `regen` and
  `interact`.
- `world`: `size`, `seed`, `sea`, and `start`, which must be a place.
- `places`, `npcs`, `camps` and `nodes`, each `at` two numbers that must
  be on dry land. A camp's pack and boss must be enemies; a node's
  `what` must be a material.
- `quests`: a `giver` who is a person, an optional `needs` that is a
  quest written before it, `offer` and `thanks`, `steps` of kind `kill`,
  `gather`, `talk` or `visit` whose target exists, and a `reward` of xp,
  gold and optionally a thing by `slot` and `least` rarity.

## The journal

- A quest can be taken when it is not taken or done and what it needs is
  done. `offered_by(npc)` is the first such quest a person gives.
- `note(kind, target, amount)` counts a kill, a thing gathered, a person
  spoken to or a place come to towards every step in hand that asks for
  it, never past what is asked.
- A quest whose every step is complete is handed in to its giver, and
  only then is it done.
- It is saved and restored; a quest the game no longer has is dropped,
  and progress that does not fit its quest is a problem.

## The island as it is walked

- A camp's enemies come out, asleep, when the hero is within 46 metres,
  and are put away when the hero is 64 metres off and none of them is in
  a fight. A camp cleared stays empty for its `respawn`.
- An enemy wakes within 12 metres or when struck. Led more than 20
  metres beyond its camp's edge it gives up, walks home, is whole again
  and sleeps.
- Blows, skills, shots, potions, drops and levels are as in the relic
  crawl, with enemies scaled by their camp's danger.
- Out of a fight, life comes back by `regen` of its whole each second. A
  safe place fills the hero's potions.
- Coming within a place's radius for the first time finds it, for xp.
- `nearby()` is the nearest person or grown thing within reach.
  `interact()` gathers a thing, which then takes `regrow` seconds to
  come back; or speaks to a person, which hands in a quest of theirs
  that is complete, else counts for a step that asks for them and takes
  the next quest they have to give, else is small talk. A reward that
  will not fit in the bag is left at the hero's feet.
- `objective()` says where the quest in hand leads: the nearest enemy
  of the kind asked for that is out, else the nearest camp that has
  them, the nearest thing of the kind grown, the person or the place;
  the giver when it is ready to hand in; and with no quest in hand, the
  nearest person with one to give.
- A hero whose life reaches nothing lies where they fell until
  `revive()`, which wakes them at the start, whole, with everything they
  carry and the island's enemies back in their camps.
- `RealmHero` is saved with where they stand. Saved where there is now
  sea, they wake at the start.

## The pilot

`RealmPilot` walks straight to what its quest asks for, fights what wakes,
steps back from a heavy blow, drinks when low, backs off when it has
nothing to drink, goes home for potions before a fight, speaks and gathers
as its quest asks, and wears whatever is better.

## The scene

- The island lies behind the menu where the hero stands. New game makes
  a new hero in the village; Continue goes on where they stood.
- The camera sits behind the hero. A stick under a thumb on the left
  walks the way the camera looks. A drag anywhere else that is on no pad
  turns the camera and tips it. Left alone for two seconds while the
  hero walks, the camera comes round behind them; not with reduced
  motion. It never goes under the ground.
- Round pads strike, use each skill, drink, and open the bag and the
  journal; another appears, reading Talk or Gather, when someone or
  something is in reach. Stick, look and a pad work with three fingers
  at once.
- The ground is drawn in squares of 32 metres, two out from the hero's
  own in every direction, built as they are come to and let go behind,
  with trees that keep clear of places, camps and things to gather.
- A person with a quest to give has a `!` over them, and one to hand in
  to a `?`.
- Under the hero's life, xp, level and gold is the quest in hand, what
  it asks next with how far that has got, and how far off it is. A beam
  of light stands where it leads.
- Speaking opens a sheet with the person's name and what they say, and
  what was given or what quest is new. The journal lists each quest in
  hand with its steps, and how many quests are done and places found.
  The bag is the gear kit's sheet. Any sheet stops the game.
- A fallen hero is shown where they will wake, and Wake takes them
  there.
- The hero is saved every fifteen seconds of play, when a quest is
  taken or handed in, when the bag changes, and on going to the menu.
- The highest level reached is kept as a best.

## Verified by tests

- The shipped island loads, with everything on dry land.
- The land is the same for the same seed, smooth, dry inland and sea at
  its rim.
- Each rule above, on a small island made for the tests.
- The pilot walks the whole shipped story, every quest, in under half an
  hour of the island's time.
- Through the scene: the stick walks the way the camera looks; three
  fingers walk, look and strike at once; a quest is taken, carried
  through and handed in; something is gathered; the ground is laid
  ahead and let go behind; a fall and a waking; a hero saved where they
  stand and continued.
- The whole game is walked in English and Spanish, at the largest text
  and in a made-up language two fifths longer, with everything fitting.

## Not covered

- Nobody has played it. Whether walking and looking with two thumbs is
  comfortable, and whether there is any wish to wander, are unjudged.
- One island of about 250 metres with nine quests: a template for an
  open world, not the content of one. There is no map, no fast travel,
  no mounts, no day and night, no weather, no towns to trade in, and
  gold buys nothing.
- People stand where they are put and say one thing. Enemies walk
  straight and do not flank.
- Nothing is animated, and figures are capsules.
- What is out on the island is not saved: camps cleared and things
  gathered are back on Continue.
