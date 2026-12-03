# Crisis map

Status: implemented in `blueprints/crisis-map`. The rules are checked by
headless tests under Godot 4.7.2 on 2026-11-24. The scene was exercised on
macOS with synthesised touches. See [readiness](../../docs/READINESS.md) for
what has been run on devices.

A fire season on a map of hexagonal regions. Fires start, grow, spread and
burn out. The player sends crews, cuts firebreaks, drops water and buys
upgrades to keep the towns standing until the season ends.

## Map

- `HexMap` is a set of regions with axial coordinates and, for each of six
  directions, the neighbouring region or none.
- `disc(radius)` makes a filled hexagon: 1 region at radius 0, 7 at 1, 19 at
  2, 37 at 3. The radius is clamped to 0…6.
- `from_cells` makes a map of given coordinates and refuses an empty list,
  more than 200 regions, or a repeated coordinate.
- A generated season places the scenario's number of towns on regions chosen
  with the season's random stream and fills the rest by terrain weight. The
  same seed gives the same map and the same season.

## Content

Read from `data/crisis.json` through the data addon; every problem is
reported together.

- A terrain has fuel, flammability (0 never burns), value, a weight for map
  generation, and whether it is a town. A scenario needs a town terrain and at
  least one other terrain with a weight above zero.
- The scenario sets the map radius, the number of towns, the season length,
  the ticks on which fires start, the starting budget, crews, costs,
  cooldowns, how often random events happen and how many lost towns lose the
  season, which cannot exceed the number of towns.
- `stats` gives the base of each simulation number. All eight are required,
  each inside its range, and unknown names are refused.
- An upgrade has a cost, the upgrades it requires and a list of modifiers.
- An event has a weight, modifiers, and optionally a wind shift. Every
  modifier of an event must be timed.
- A modifier must be usable and must name a known stat.

## One tick

`step()` does these in order:

1. Each fire scheduled for this tick or earlier starts in a random region
   that can burn, at a heat of 0.3.
2. On every multiple of the event interval, one random event is chosen by
   weight. Its modifiers are applied and, if it shifts the wind, a new wind
   direction is drawn.
3. Each burning region:
   - may ignite each neighbour that can burn, with chance `spread × heat ×
     neighbour's flammability × wind factor`, multiplied by the firebreak
     number when the neighbour has a firebreak;
   - loses `heat × burn_rate` fuel, and burns out if none is left;
   - otherwise changes heat by `growth × flammability − crews × crew_power`,
     capped at 1, and is out if that reaches zero.
4. Regions ignited in step 3 start burning at a heat of 0.2.
5. Income is added to the budget, and timed modifiers move on one tick.

- The wind factor is `1 + wind_bonus` in the wind's direction, `1 + half the
  bonus` one step to either side, 0.5 straight into the wind, and 1 otherwise.
- Spread uses each region's heat from the start of the tick, so the order
  regions are processed in does not change the result.
- A region that burns out is burned for the rest of the season; if it was a
  town, a town is lost. A region whose fire is put out keeps its remaining
  fuel and can burn again.
- Crews in a region return when its fire is out or it burns out.

## Dispatch

A season is played one of two ways, chosen when it starts. By air, crews
reach any fire at once and are free the moment they leave it; that is
everything above. By road it is a dispatch season:

- The station is the first town of the map. It stays the station whatever
  happens to the town.
- A crew sent to a region takes `crew_travel` ticks (a scenario number, 1
  to 20, 2 unless set) for each step across the grid between the station
  and the region. `HexMap.distance` counts the steps. A fire at the station
  itself needs no journey.
- A crew on the road fights nothing and is not free. It starts fighting on
  the tick it arrives, before that tick's burning, and its arrival is
  reported as `crew_arrived`.
- A crew that arrives where nothing burns any more turns for the station at
  once. A crew recalled, or left where a fire has gone out or burned out,
  drives back, and is free only when it is home. Each way takes the same
  time.
- A crew on its way cannot be recalled or sent elsewhere.
- `region(index)` also gives `coming` (crews on their way there),
  `arrives_in` (ticks until the first, 0 for none), `travel` (what a crew
  sent now would take) and `station`. `crew_trips()` lists every crew on
  the road with where it is going or has left, the ticks left and the
  ticks the whole trip takes.
- The same seed gives the same map, wind and fires either way.

## Ending

- The season is lost as soon as the number of lost towns reaches the limit.
- It is won when the season length has passed, every scheduled fire has
  started, and nothing is burning. A fire still burning at the end of the
  season keeps the season running.
- After the end, `step` does nothing and every action is refused.
- The score is the total value of unburned regions.

## Actions

Each returns a failure and changes nothing when refused.

| Action | Refused when |
| --- | --- |
| Assign a crew | Region not burning (`not_burning`); none free (`no_free_crew`) |
| Recall a crew | No crew there (`no_crew_there`) |
| Cut a firebreak | Already there (`already_built`); burning, burned or cannot burn (`cannot_build`); too costly (`not_enough_budget`) |
| Drop water | Region not burning; still refilling (`not_ready`, with ticks left); too costly |
| Buy an upgrade | Unknown (`unknown_upgrade`); owned (`already_owned`); a requirement not owned (`requirement_missing`); too costly |

Any action on a region that does not exist fails with `unknown_region`, and
any action after the end with `game_over`. Costs are rounded up to whole units.

## Modifiers

Upgrades and events change numbers through the modifiers addon. The eight
`stats`, the number of crews, the firebreak cost and the water-drop cost can
be modified. Each is held inside its range whatever is applied.

## Feed

The game keeps the last 60 happenings, each with its tick, a kind, a sentence
and the region concerned: fires starting, spreading, going out and burning
out, towns lost, events and upgrades. `reported` counts every
one since the game object was made, and `feed_since(reported_before)` returns
those added since it was that number.

## Saving

`to_dictionary` returns the whole season as JSON values except the feed.
`restore` rebuilds it and continues exactly as the original would have. A save
that does not fit the content is refused with `save_incompatible` and every
problem listed.

A save also holds whether the season is by road, its station and every
crew on the road. A save made before there were dispatch seasons has none
of these and continues by air. Trips that name a region the map has not,
have more time left than they take, or outnumber the crews are refused.

## Scene

- Starting a season first asks how its crews travel, By air or By road.
  Nothing burns and the map cannot be tapped until one is chosen; going
  back to the menu takes the question away. An untouched season of the
  kind chosen is played as it is, and anything else is replaced.
- By road, the station has a yellow ring; each crew on the road is drawn
  between the station and its fire, where it has got to; the status bar
  counts crews on the road; and a selected region says how long a crew
  would take, or how many are coming and when the first arrives.
- The selected region's name and state run the width of the bar along the
  bottom, with its actions in a row beneath.

- Landscape. The status bar, the speed buttons, Upgrades and the last
  happenings run down the left; the selected region and its actions are a
  bar along the bottom.
- The map is a board of hexagonal tiles, coloured by terrain and decorated
  with a model for each: towns, forest, farmland, grassland, ridges and lakes.
  North is at the top, so the wind arrow in the status bar matches the board.
  The arrow is drawn, not a character: the typeface has none.
- A burning region shows flames that grow with its heat, and dark smoke. A
  burned region turns to charred ground and stumps. A firebreak is a ring on
  the tile, and each crew is a vehicle parked on it, up to three shown.
- Time runs at two ticks a second. The speed buttons pause it or run it at
  one, two or four times that. Time also stops whenever the shell's menu,
  pause or results screen is showing.
- The value saved in a season that was survived is kept as the most saved.
  From the second such season on, the results screen says whether it is a
  new best or what the best still is. A season that was lost is compared
  with nothing.
- Tapping a region selects it, marks it with a ring and opens the bar with
  its state and four actions: send a crew, recall a crew, cut a firebreak and
  drop water. An action that cannot be taken now is greyed out, and the costs
  and the water drop's remaining refill time are shown on the buttons.
- The status bar shows the budget, free and total crews, how far through the
  season it is, and the wind. The last three happenings are listed below it, or only the
  latest at the largest text size.
- Upgrades opens a list with each upgrade's cost and what it does; ones
  already owned, not yet unlocked or too costly cannot be bought.
- New fires and spreads, fires going out, lost towns and events each have a
  sound, and the serious ones a vibration.
- The season is saved every ten ticks and when the game is paused, and removed
  when it ends. On start, a season in progress can be continued from the menu.
- The settings are sound volume, music volume, vibration, Reduce motion,
  Graphics and Text size. The music is MusicKit's `tense` tune.
  Reduce motion stills flames and smoke, and shows none of the moments
  below.

What happens is shown happening, where it happens:

- A fire starting or spreading throws sparks, its flames leap up from
  nothing, and a red ring beats three times round the region.
- A fire put out goes up in steam, and Out! floats over it.
- A region burning out goes up in ash. A lost town does so in a larger
  cloud, with Town lost floating over it and a jolt of the picture.
- A water drop is seen falling and bursts into spray and steam where it
  lands. A firebreak's ring swells into place in dust. A crew sent drops
  into the region. An action that is refused shows nothing.
- A burning region's ground darkens as it heats.
- At most three words float up at once, however fast time is running.
- A season that is continued or first laid out shows its fires and crews
  already there, without any of this.
- `-- --no-save` neither loads nor writes a save; `-- --seed=N` makes every
  new season in the session season N.
- A new player is shown four tips, each pointing at what it is about and
  done once the player has done it or pressed OK: tap the burning region
  when the first fire starts, send a crew, the speed buttons, and, after
  that first crew, Upgrades once one can be afforded. Show tips in Settings turns them off, or back on
  from the start.

## Languages

- The game is in English and Spanish. Its Spanish is `locale/es.po`, which
  is also what makes the settings offer a language; another language is
  another file beside it.
- Everything a player reads is translated: the budget, crews and wind, the
  happenings, a region's name and state, its four actions, the upgrades,
  the words that float over the map, the tips, the results, and the names
  of terrain, upgrades and events.
- The rules word each happening in English. The HUD words it again in the
  player's language from its kind and the region it names; an upgrade's
  happening carries the upgrade's name as its `subject` for that.
- An action's button wraps a longer word onto a second line; it is never
  cut off.
- Text built in code is built again when the language changes.

## Not provided yet

- Roads: a crew's journey is counted straight across the grid, over lakes
  and burning ground alike. More than one station, and vehicles of
  different kinds.
- More than one scenario, difficulty levels and a campaign.
- Tuned balance. As a first check, a season left alone was lost on all of 20
  seeds and a simple automatic player won 16 of them. `tools/balance.gd`
  now also plays a careful player, by air and by road, and the careful
  season by road with shorter and longer journeys; what fifty seasons of
  each showed is in `docs/balance`.
