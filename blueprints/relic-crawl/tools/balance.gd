extends RefCounted
## How an automatic game of this project is played, for `make balance`:
## one hero from nothing down all the floors of the dungeon, played by the
## pilot, which tries a floor again when it dies on it. See
## addons/testing/run_balance.gd.

const TITLE := "Relic crawl, played by the pilot"
const NOTES := (
	"Each game is a new hero taken down every floor of the dungeon once by the pilot, "
	+ "which goes for the nearest enemy, steps back from a heavy blow it can see coming, "
	+ "never sidesteps a shot, and between floors wears whatever scores higher and sells "
	+ "the rest. It tries a floor again when it dies there, up to twenty-five floors begun "
	+ "in all. Where it dies says where the dungeon is steep for a player who does not "
	+ "dodge; a person who does should die less."
)
const DATA_PATH := "res://data/crawl.json"
const MOST_FLOORS_BEGUN := 25


static func play(seed_value: int) -> Dictionary:
	var loaded := CrawlDefinitions.load_file(DATA_PATH)
	if loaded.is_failure():
		return {}
	var content: CrawlDefinitions = loaded.value()
	var hero := CrawlHero.create(content)
	var pilot := CrawlPilot.new()
	var seconds := 0.0
	var begun := 0
	var deaths_by_floor := {}
	while hero.depth == 0 and begun < MOST_FLOORS_BEGUN:
		var run := CrawlRun.create(content, hero, seed_value * 1000 + begun)
		begun += 1
		pilot.play(run)
		seconds += run.seconds()
		pilot.manage(hero)
		if run.is_done:
			hero.descend()
		elif run.is_dead:
			deaths_by_floor[hero.floor_index] = int(deaths_by_floor.get(hero.floor_index, 0)) + 1
		else:
			break
	var measured := {
		"cleared the dungeon": hero.depth > 0,
		"minutes": int(round(seconds / 60.0)),
		"deaths": hero.deaths,
		"level at the end": hero.level,
		"gold at the end": hero.gold,
		"felled": hero.kills,
	}
	for index in content.floors.size():
		measured["deaths on floor %d" % (index + 1)] = int(deaths_by_floor.get(index, 0))
	return measured
