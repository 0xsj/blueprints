extends RefCounted
## How an automatic game of this project is played, for `make balance`: the
## leader runs the first dungeon with the standard party and no upgrades at
## a low, a middle and a high key. See addons/testing/run_balance.gd.

const TITLE := "Dungeon run"
const NOTES := (
	"The first dungeon, the standard party, no upgrades, led by the rules' own leader "
	+ "pulling one pack at a time. 'In time' should fall as the key rises; where it "
	+ "reaches nothing is the wall a player without upgrades hits."
)
const DATA_PATH := "res://data/dungeon.json"
const LEVELS: Array[int] = [1, 5, 10]
const _MOST_TICKS := 6000


static func play(seed_value: int) -> Dictionary:
	var loaded := DungeonDefinitions.load_file(DATA_PATH)
	if loaded.is_failure():
		return {}
	var content: DungeonDefinitions = loaded.value()
	if content.dungeon_ids.is_empty():
		return {}
	var measured := {}
	for level in LEVELS:
		if level > content.max_level:
			continue
		var created := DungeonRun.create(
			content, content.dungeon_ids[0], level, content.party, seed_value
		)
		if created.is_failure():
			return {}
		var result := DungeonLeader.finish(created.value(), 1, _MOST_TICKS)
		measured["key %d: cleared" % level] = result["completed"]
		measured["key %d: in time" % level] = result["timed"]
		measured["key %d: deaths" % level] = result["deaths"]
		measured["key %d: seconds used of limit, %%" % level] = (
			100.0 * result["elapsed"] / maxi(result["limit"], 1)
		)
	return measured
