# Gear

Status: implemented in `kits/addons/gear`, extracted from the relic crawl
on 2026-12-03 when the realm walk became the second game to need it.
Checked by headless tests under Godot 4.7.2.

Things to find, wear and sell: what they are made from, how one is made by
chance, a bag that holds them, and a sheet that shows it.

## GearTable

`GearTable.read(data, reader)` reads `bases`, `affixes` and `rarities` from
a game's own definitions, noting problems with the reader it is handed.

- The slots are `weapon`, `armour` and `charm`; every one needs a base.
- The stats are damage, life, armour, crit, haste, leech, speed and
  cooldown. What each does to a hero is the game's to decide.
- A base has an id, a slot, a name, one stat with its value and what a
  level adds. An affix has a stat, a low and a high and what a level
  adds. A rarity has a name, how many affixes, a weight, a worth and a
  colour. Ids are not repeated; up to 60 of each.
- `base`, `affix`, `rarity` and `rarity_rank` look them up.

## GearItems

A thing is a dictionary with base, slot, rarity, level and stats.

- `roll(table, rng, level, slot, least)` makes one: the base's stat grown
  by level, and as many different affixes as its rarity has. Slot and
  rarity are left to chance when empty; rarity is drawn by weight from
  `least` upward. Chance comes only from the generator handed in.
- `score(item)` is a rule of thumb for comparing two things.
  `worth(table, item)` is what one sells for, at least 1.
- `to_saved` and `from_saved` turn a thing to JSON values and back. A
  base, rarity or stat the table does not have is a problem.

## GearBag

`GearBag.create(table, capacity)` holds what somebody wears, one thing to a
slot, and what they carry.

- `take(item)` fails when the bag is full. `equip(index)` wears a thing
  and puts what was worn there in its place. `sell(index)` removes one
  and returns its worth; the owner keeps the gold.
- `compare(index)` is how much better or worse a thing carried scores
  than what is worn in its slot. `total(stat)` is what everything worn
  adds.
- `to_dictionary()` gives `worn` and `bag`; `restore(data, reader)` takes
  them back, noting a thing worn in the wrong slot and a bag fuller than
  it can be.

## GearSheet

`GearSheet.new(theme)` is the bag as a sheet; add its `sheet` to a HUD.

- `open(bag, gold)` shows the gold, what is worn in each slot, and a row
  for each thing carried: its name tinted by rarity, what it adds,
  whether it is Better, Worse or The same as what is worn in its slot,
  and Wear and Sell with its price. Called again it shows the bag as it
  now is, from inside a press too.
- It reports `equip_pressed(index)` and `sell_pressed(index)` and changes
  nothing itself.
- A thing's name is its rarity's and its base's put together by a
  translated pattern with named parts, so a language can put either
  first. The addon translates its own words; a game translates its
  bases and rarities.

## Not provided

- Sets, uniques, sockets, durability, crafting, or a shop.
- More or other slots and stats without editing the kit.
- Agreement between a rarity and a base in languages that need it.
