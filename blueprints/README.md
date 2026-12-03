# Blueprints

One complete Godot project per game archetype, each played with the phone
held sideways. The planned list and order are
in [readiness](../docs/READINESS.md).

| Blueprint | Archetype |
| --- | --- |
| [placement-builder](placement-builder/README.md) | Place buildings on an island for adjacency score |
| [crisis-map](crisis-map/README.md) | Hold back a fire season across a board of regions |
| [board-heroes](board-heroes/README.md) | Property board game with hero powers, against computer players |
| [aquarium](aquarium/README.md) | Care and management of tanks of sea creatures, with goals, upgrades and time away |
| [dungeon-run](dungeon-run/README.md) | Timed party dungeon with pulls, casts to stop, key levels and upgrades |
| [lane-runner](lane-runner/README.md) | Endless runner: three lanes, swipes to change lane, jump and slide |
| [block-topple](block-topple/README.md) | Physics puzzle: throw balls to knock the gold blocks off a table, level by level |
| [crate-push](crate-push/README.md) | Grid puzzle: push crates onto their marks, over ice and across holes, level by level |
| [tower-defence](tower-defence/README.md) | Tower defence: build and upgrade towers beside a path to stop waves of enemies |
| [arena-survivor](arena-survivor/README.md) | Auto-shooter survivor: move through a swarm, weapons fire by themselves, pick an upgrade each level |
| [deck-delve](deck-delve/README.md) | Deck-builder roguelike: card fights against enemies that show their next move, a card added after each win |
| [circuit-racer](circuit-racer/README.md) | Arcade racing: three rivals round a circuit, steered by holding either side of the screen |
| [merge-board](merge-board/README.md) | Merge game: drag like onto like, spend energy on new things, fill orders |
| [branching-tale](branching-tale/README.md) | Narrative choice game: a short story in passages, with conditions, consequences and endings to find |
| [relic-crawl](relic-crawl/README.md) | Hack and slash action role-playing game: a dungeon from above, skills on cooldowns, gear with random stats |
| [realm-walk](realm-walk/README.md) | Open-world role-playing game seen from behind the hero: an island to walk, quests, camps, gathering and gear |
| [beat-lanes](beat-lanes/README.md) | Rhythm game: tap each of four lanes as its note reaches the line, for timing, runs and stars |

Each blueprint is registered in `blueprints.starters.json` with the
addons it uses, and reaches them through links created by `make link`.
