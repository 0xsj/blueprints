extends RefCounted
## How an automatic run of this project is played, for `make balance`: the
## pilot plays a run to its end. See addons/testing/run_balance.gd.

const TITLE := "Deck delve, played by the pilot"
const NOTES := (
	"Played by the pilot, which finishes an enemy when it can, blocks what is coming when "
	+ "it cannot, takes the rarest card on offer and rests when hurt. It does not plan a "
	+ "turn ahead or build a deck to a purpose, as a person would. How often it wins says "
	+ "how much a run has to spare for plain play."
)
const DATA_PATH := "res://data/deck.json"


static func play(seed_value: int) -> Dictionary:
	var loaded := DeckDefinitions.load_file(DATA_PATH)
	if loaded.is_failure():
		return {}
	var run := DeckRun.create(loaded.value(), seed_value)
	DeckPilot.new().play(run)
	var won := run.state == DeckRun.State.WON
	return {
		"won": won,
		"fell at the last fight": not won and run.stage == run.stage_count() - 1,
		"stage reached": run.stage + 1,
		"fights won": run.fights_won,
		"health left": run.health,
		"cards in the deck": run.deck.size(),
	}
