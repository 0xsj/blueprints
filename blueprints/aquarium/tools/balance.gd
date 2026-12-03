extends RefCounted
## How an automatic game of this project is played, for `make balance`: an
## hour of the suggested keeper, once looking in every tick and once only
## every five minutes, which is nearer to how a person plays. See
## addons/testing/run_balance.gd.

const TITLE := "Aquarium, one hour"
const NOTES := (
	"The suggested keeper for an hour of play. 'Attentive' acts every second, which no "
	+ "person does; 'casual' looks in every five minutes and does what it can then. "
	+ "Creatures rehomed under the casual keeper are the cost of looking away."
)
const DATA_PATH := "res://data/aquarium.json"
const _HOUR := 3600
const _CASUAL_EVERY := 300


static func play(seed_value: int) -> Dictionary:
	var loaded := AquariumDefinitions.load_file(DATA_PATH)
	if loaded.is_failure():
		return {}
	var measured := {}
	_keep(loaded.value(), seed_value, 1, "attentive", measured)
	_keep(loaded.value(), seed_value, _CASUAL_EVERY, "casual", measured)
	return measured


static func _keep(
	content: AquariumDefinitions, seed_value: int, every: int, label: String, measured: Dictionary
) -> void:
	var game := AquariumGame.create(content, seed_value)
	for tick in _HOUR:
		if tick % every == 0:
			for action in 40:
				if game.play_suggested().is_failure():
					break
		game.step()
	var done := 0
	for goal in game.goals():
		if goal["done"]:
			done += 1
	var rehomed := 0
	for entry in game.feed():
		if entry["kind"] == &"left":
			rehomed += 1
	measured["%s: coins from visitors" % label] = game.earned
	measured["%s: creatures" % label] = game.creature_count()
	measured["%s: tanks" % label] = game.tank_count()
	measured["%s: goals met" % label] = done
	measured["%s: rehomed lately" % label] = rehomed
