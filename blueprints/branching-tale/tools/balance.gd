extends RefCounted
## How an automatic reading of this project is made, for `make balance`:
## the story is read from its start with every choice picked by chance.
## See addons/testing/run_balance.gd.

const TITLE := "Branching tale, read by chance"
const NOTES := (
	"Each game is one reading with every choice picked by chance from those open. Nobody "
	+ "reads like that; how often chance comes to each ending says how wide the way to it "
	+ "is, and so which endings a reader is likely to meet first and which they will have "
	+ "to look for."
)
const DATA_PATH := "res://data/story.json"


static func play(seed_value: int) -> Dictionary:
	var loaded := StoryDefinitions.load_file(DATA_PATH)
	if loaded.is_failure():
		return {}
	var story: StoryDefinitions = loaded.value()
	var run := StoryRun.create(story)
	var rng := SeededRng.new(seed_value)
	for step in 500:
		var open := run.choices()
		if run.is_over() or open.is_empty():
			break
		run.choose(open[rng.range_int(0, open.size() - 1)]["index"])
	var measured := {"choices made": run.steps}
	for id in story.ending_ids:
		measured["ended at: %s" % story.passage(id)["ending"]] = run.at == id
	return measured
