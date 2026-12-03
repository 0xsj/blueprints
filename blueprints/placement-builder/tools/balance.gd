extends RefCounted
## How an automatic game of this project is played, for `make balance`: the
## best-scoring placement every time, and the first pack of every offer.
## See addons/testing/run_balance.gd.

const TITLE := "Island builder"
const NOTES := (
	"Played by taking the best-scoring placement each time and the first pack offered. "
	+ "A person who plans ahead should beat the middle score; one who cannot is a sign "
	+ "the best move is too obvious."
)
const DATA_PATH := "res://data/placement.json"
const _MOST_MOVES := 2000


static func play(seed_value: int) -> Dictionary:
	var loaded := PlacementDefinitions.load_file(DATA_PATH)
	if loaded.is_failure():
		return {}
	var game := PlacementGame.create(loaded.value(), seed_value)
	var packs := 0
	for move in _MOST_MOVES:
		if game.phase == PlacementGame.Phase.OVER:
			break
		if game.phase == PlacementGame.Phase.CHOOSING:
			if game.choose_pack(0).is_failure():
				break
			packs += 1
			continue
		var best := game.best_placement()
		if best.is_empty() or game.place(best["id"], best["cell"]).is_failure():
			break
	return {
		"score": game.score,
		"buildings placed": game.placed().size(),
		"packs chosen": packs,
		"finished": game.phase == PlacementGame.Phase.OVER,
	}
