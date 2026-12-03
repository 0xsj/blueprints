extends RefCounted
## How an automatic game of this project is played, for `make balance`:
## one level, with every ball thrown at an aim picked at random, by the
## real physics. See addons/testing/run_balance.gd.

const TITLE := "Block topple, thrown at random"
const NOTES := (
	"Each game is one level, the levels taken in turn, with every ball thrown at an aim "
	+ "picked at random. Nobody plays like that; how often it clears a level says how much "
	+ "the level asks for more than luck. The engine's physics does not repeat itself to "
	+ "the last digit, so a throw that only just works may go the other way another time."
)


static func play(seed_value: int) -> Dictionary:
	var content := ToppleBench.content()
	if content == null or content.levels.is_empty():
		return {}
	var rng := SeededRng.new(seed_value)
	var index := posmod(seed_value - 1, content.levels.size())
	var throws: Array = []
	for ball in int(content.levels[index]["balls"]):
		throws.append(Vector2(lerpf(-1.0, 1.0, rng.next_float()), rng.next_float()))
	var world := ToppleBench.open(content)
	var played := await ToppleBench.play(world, content, index, throws)
	SceneHarness.close(world)
	var gold := content.count(played.level, ToppleDefinitions.Role.GOLD)
	return {
		"cleared": played.state == ToppleRound.State.WON,
		"three stars": played.stars() == 3,
		"a blue block fell": played.keeps_lost > 0,
		"balls thrown": played.balls_thrown(),
		"gold knocked off, of 100": int(round(100.0 * (gold - played.gold_left) / gold)),
		"blocks knocked off": played.fallen_count(),
	}
