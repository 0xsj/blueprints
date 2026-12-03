# Recorded automatic games

Each file here is what `make balance-record RUNS=50` printed for one
blueprint: fifty games played by that game's automatic player, seeds 1 to
50. They are evidence for whoever tunes the numbers, and a baseline to
compare against after a change. They are not a judgement of fun; nobody has
played these games on a phone.

To run one game's table without recording it:

```sh
make balance BLUEPRINT=crisis-map RUNS=20
```

Record again after changing a game's numbers or its automatic player, and
read the difference before keeping it.

## What the first recording showed (2026-11-26)

Nothing was changed because of these. They are for a person to decide.

- **Board heroes never ends by bankruptcy.** All fifty games ran to the
  round limit, and one player went out in one game of the fifty. The game
  is decided by who is worth most when time is called. Seats won 20% to 30%
  of games and heroes 24% to 28%, so neither turn order nor hero choice
  shows an advantage at this sample size.
- **A dungeon run does not depend on its seed.** At each key level the
  fifty runs took the same time to within a tenth of a percent of the
  limit: 65% at key 1, 86% at key 5, 132% at key 10. Every attempt at a
  level plays out alike, so a player who fails once will fail the same way
  again unless they buy an upgrade or lead differently.
- **Since 2026-11-30 it does, a little.** A run now has champions chosen
  by its seed (see the contract). Over the same fifty seeds the leader took
  60% to 65% of the limit at key 1, 78% to 86% at key 5 and 123% to 132% at
  key 10. Nine seeds at key 5 came in under the 80% that earns a second
  chest, where none did before. In this dungeon no run was slower than
  without champions: one is worth more forces than its extra health costs.
  The second dungeon, which is not recorded here, went both ways: at key 7
  the leader was in time on 25 seeds of 50, where it had been on all 50
  with two percent to spare.
- **The crisis map is nearly always survived by a plain player.** Sending
  crews to the hottest fire and dropping water when the aircraft is ready
  survived 96% of seasons, with no firebreaks and no upgrades. Left alone,
  no season was survived, so playing matters; whether it is hard enough is
  open. The middle season sent only two crews.
- **By road the same player survives half as often.** In a dispatch season,
  where crews drive out from a station at two ticks a region, the same
  plain player survived 50% of the same fifty seasons, losing a town in
  the middle one.
- **By road, care is worth a third of the seasons.** A careful player
  (fires at or beside a town first, then the nearest; a firebreak round a
  town the fire has reached; a crew called back from a fire that threatens
  no town when one that does has nobody) survived 84% of the same fifty
  seasons by road, against the plain player's 50%, and every season by
  air. So the dispatch season is harder and rewards thought, where by air
  there is little left to think about. It still buys no upgrades.
- **The length of the journey moves that by a tenth either way.** With
  crews taking one tick to cross a region the careful player survived 94%
  by road, with two (as shipped) 84%, with three 80%. Whether 84% for a
  player who makes no mistakes is the right difficulty is for a person to
  say after playing it.
- **Looking away from the aquarium costs coins and nothing else.** A keeper
  who looks in every five minutes earned a little under half of what one
  acting every second did (middle 18,889 against 38,875 in an hour), and no
  creature was rehomed under either. Neglect has no lasting cost at this
  pace.
- **The lane runner's pilot lasts about three quarters of a minute** (first recorded
  2026-12-01). Deciding nine times in ten, it ran 64 to 2,240 metres,
  middle 520, in 6 to 136 seconds, middle 45, and no run reached five
  minutes. Blocks ended 42% of the runs, beams 36% and hurdles 22%. A
  first recording had runs ending on the very first row, 32 metres in, so
  nothing but coins is now laid before 60 metres; the shortest run went
  from 32 metres to 64. Whether a person lasts longer or shorter than the
  pilot is unknown; it sees further and never hesitates, and a person
  does not skip one decision in ten.
- **The island builder's scores spread widely.** The same automatic player
  scored from 191 to 460, middle 320, depending on the island. A personal
  best is as much the island as the play.
- **Throwing at random clears a block topple level one time in twenty-five**
  (first recorded 2026-12-01, with `make balance BLUEPRINT=block-topple
  RUNS=120` so that each level is played ten times). Over those games, with
  every ball thrown at an aim picked at random, 4% were cleared and 2% won
  three stars; a blue block went over in 5%, and the middle game knocked
  off nothing at all. So the levels ask for aim. That says nothing about
  how hard they are for someone who is aiming, which nobody has tried.
- **A crate push level takes 2 to 25 moves at best, middle 16** (first
  recorded 2026-12-01, with `RUNS=12`, one game a level; nothing is left
  to chance, so more games say no more). The search looked at 13 to
  53,601 boards a level. Length is not difficulty: the level that took
  most searching, three crates in an open room, is not the one with most
  moves.
- **The tower defence pilot holds every level, the last only just** (first
  recorded 2026-12-01, with `RUNS=5`, one game a level; nothing is left
  to chance). It kept 20, 18, 20 and 18 of 20 lives on the first four
  levels and 5 of 15 on the last, a straight path with little room. It
  ended each level with 48 to 178 gold unspent, and a level took 79 to
  335 seconds with every wave sent the moment the last was done. The
  pilot places by reach alone, so a player who thinks should do better;
  whether that makes the early levels too easy is for a person to say.
- **The arena survivor's pilot lasts the time out in four runs of five**
  (first recorded 2026-12-01). Over fifty runs it saw 78% out; the rest
  fell between 62 seconds and the end, and the middle run finished at
  level 11 with 231 stopped and 51 health left. It always ended holding
  two or three of the three weapons. The pilot only backs away and
  collects, so a person who plans a way through should do better, which
  may make three minutes too easy; nobody has tried.
- **The deck delve's pilot wins two runs in five, and loses the rest at
  the last fight** (first recorded 2026-12-01, with `RUNS=200`). It won
  43%; in all but a handful of the others it reached the ninth stage and
  fell there, and the middle run that was won ended with little health.
  So the eight stages before the last hardly ever stop a plain plan, and
  the last decides everything. A run with its difficulty spread out would
  be a better game; nothing was changed, since nobody has played it.
- **A car that drives itself wins every circuit racer track from the back
  of the grid** (first recorded 2026-12-01, with `RUNS=4`, one race a
  track; nothing is left to chance). It took 41, 49, 94 and 80 seconds
  and was never off the track for more than a moment. It is the rivals'
  own driver at full pace, where they drive at 85%, 90% and 95%, and it
  never misjudges a bend. A person will; whether the rivals are then too
  quick is for a person to say.
- **The merge board's pilot reaches level 7 or 8 in an hour without a
  break** (first recorded 2026-12-01). Over fifty games it handed over 31
  to 50 orders, never made anything above the sixth tier, which is the
  highest an order asks for, and ended with 28 or more of 35 squares
  free: energy holds it up, not room. Before the numbers were changed it
  reached the last level in ten minutes, because coins bought back more
  energy than earning them had cost. What an hour without a break says
  about a game meant for short visits is little; nobody has played it
  that way or any other.
- **Read by chance, the branching tale ends badly three times in five**
  (first recorded 2026-12-02, with `RUNS=500`). The dark coast took 33%
  of readings and the wrong light 29%; safe harbour 24%, keeper 9%, the
  skiff 4%, and hand over hand well under 1%. So a first reading is
  likelier to end badly than well, which suits the story, and one ending
  is all but hidden. Whether a reader who is thinking finds the good
  endings too easily is for a reader to say.
- **Beat lanes asks for timing inside about 60 thousandths of a second
  for three stars** (first recorded 2026-12-02, with `RUNS=300`). A
  player whose taps wander up to 80 thousandths either way, and who lets
  three notes in a hundred go, is in time 64% to 88%: two stars in nine
  songs of ten, one in the rest, never three and never none. Whether
  that is fair to a thumb on glass is for a thumb to say.
- **Relic crawl's last floor is where its player dies** (first recorded
  2026-12-03, with `RUNS=200`). The pilot always cleared the dungeon: ten
  minutes and two deaths in the middle case, twenty-two minutes and
  twelve deaths in the worst. Of 2.4 deaths a game, 1.9 were on floor
  five, 0.4 on four and almost none before. It ends at level 8 with
  about 1,500 gold and nothing to spend it on. The pilot never sidesteps
  a shot; whether floor five is a wall for a person is for one to say.
- **Realm walk's story can always be walked, and its player almost never
  falls** (first recorded 2026-12-03, with `RUNS=100`). Every quest done
  in every game: eight minutes in the middle case, seventeen at most,
  one fall in the hundred, level 9 at the end having felled about 46.
  The pilot walks straight to everything, backs off when low and waits
  for its life to come back, which the game lets anyone do. So nothing
  here is steep; whether that is restful or dull is for a person to say.
