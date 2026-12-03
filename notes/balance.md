# Balance by simulation

Each game's rules carry a suggested player: `suggest()` in the board game and
the aquarium, `DungeonLeader` in the dungeon run, `best_placement()` in the
placement builder. They exist for tests and captures, and they turned out to
be the only way to learn anything about balance without a person.

`make balance` runs them by the dozen and prints a table; the first
recording and what it showed is in [docs/balance](../docs/balance/README.md).

What they are good for:

- **Finding where a curve breaks.** Playing every key level of the dungeon
  showed runs in time to level 7 and unfinishable past 11.
- **Finding dominated choices.** A fifth hero was strictly better, so party
  size became a rule.
- **Finding faults in themselves.** The aquarium's keeper sat on 2,967 coins
  with a free spot because nothing it wanted fitted the gap left. A test that
  only checked "some goals within an hour" passed on the seeds it used. Check
  the end state, on more than one seed, and include any seed that ever
  failed.

What they hide:

- **A player that acts every tick hides the pace.** The aquarium's keeper met
  every goal while creatures went hungry a minute after each feed; no person
  would have enjoyed that. Making the same keeper look in only every two,
  five or ten minutes showed it at once. Simulate neglect as well as care.
- **A change to a price can strand the simulated player.** Raising the
  cleaning price left the keeper one coin short of its first purchase, and it
  waited for a random gift. Rerun the simulation after every change to
  numbers, from the first tick.
- **One seed is an anecdote.** The dungeon looked balanced on the seed its
  tests use. Fifty seeds showed that the seed makes no difference at all,
  which is a finding about the game and not about the seed.
- **Play the game with nobody playing it too.** The crisis map's table is
  only readable because the same seasons were also left alone: 96% against
  0% says playing matters, and neither number says that alone.
- **They cannot tell you whether it is fun.** Every number in these games
  was set this way and none has been confirmed by anyone playing.
