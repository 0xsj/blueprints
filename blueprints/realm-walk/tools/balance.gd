extends RefCounted
## How an automatic game of this project is played, for `make balance`:
## a new hero walked through every quest by the pilot. See
## addons/testing/run_balance.gd.

const TITLE := "Realm walk, walked by the pilot"
const NOTES := (
	"Each game is a new hero taken through every quest by the pilot, which walks straight "
	+ "to whatever its quest asks for, fights what wakes, backs off and waits for its life "
	+ "to come back when it is low, and goes home for potions before a fight when it has "
	+ "none. It never explores and never sidesteps a shot. The minutes are the island's "
	+ "time for someone who always knows the way; a person wandering takes longer."
)
const DATA_PATH := "res://data/realm.json"
const MOST_SECONDS := 3600.0


static func play(seed_value: int) -> Dictionary:
	var loaded := RealmDefinitions.load_file(DATA_PATH)
	if loaded.is_failure():
		return {}
	var content: RealmDefinitions = loaded.value()
	var hero := RealmHero.create(content)
	var run := RealmRun.create(content, hero, seed_value)
	var finished := RealmPilot.new().play(run, MOST_SECONDS)
	return {
		"finished the story": finished,
		"minutes": int(round(run.seconds() / 60.0)),
		"quests done": hero.journal.done.size(),
		"falls": hero.deaths,
		"level at the end": hero.level,
		"gold at the end": hero.gold,
		"felled": hero.kills,
		"places found": hero.found.size(),
	}
