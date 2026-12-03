extends RefCounted
## How an automatic game of this project is played, for `make balance`: every
## free crew goes to the hottest fire with the fewest crews, and the aircraft
## drops on the hottest fire whenever it is ready. The same season is also
## left alone, to show how much playing matters. See
## addons/testing/run_balance.gd.

const TITLE := "Crisis map"
const NOTES := (
	"Played by sending every free crew to the hottest fire and dropping water whenever "
	+ "the aircraft is ready; no firebreaks and no upgrades. 'By road' is the same season "
	+ "as a dispatch season, where crews drive out from a station. 'Careful' is a player "
	+ "who deals first with fires at or beside a town, then with the nearest, cuts a "
	+ "firebreak round a town a fire has reached, and calls a crew back from a fire that "
	+ "threatens no town when one that does has nobody. 'N a region' is the careful "
	+ "season by road with crews taking N ticks to cross a region; the game ships with 2. "
	+ "'Untended' is the same season with nobody playing. If the two are close, playing "
	+ "does not matter enough."
)
const DATA_PATH := "res://data/crisis.json"
const _MOST_TICKS := 20000
## Ticks a crew takes to cross a region in the seasons that try other roads.
const TRAVELS: Array[int] = [1, 3]


static func play(seed_value: int) -> Dictionary:
	var loaded := CrisisDefinitions.load_file(DATA_PATH)
	if loaded.is_failure():
		return {}
	var measured := {}
	_tend(CrisisGame.create(loaded.value(), seed_value), "", measured)
	_tend(CrisisGame.create(loaded.value(), seed_value, true), " by road", measured)
	_tend(CrisisGame.create(loaded.value(), seed_value), ", careful", measured, true)
	_tend(CrisisGame.create(loaded.value(), seed_value, true), " by road, careful", measured, true)
	# The same careful season with nearer and farther roads, to show how
	# much the one number that sets the journey decides.
	for travel: int in TRAVELS:
		var content := _with_travel(travel)
		if content == null:
			return {}
		var label := " by road, careful, %d a region" % travel
		var kept := {}
		_tend(CrisisGame.create(content, seed_value, true), label, kept, true)
		measured["survived" + label] = kept["survived" + label]
		measured["towns lost" + label] = kept["towns lost" + label]
	var untended := CrisisGame.create(loaded.value(), seed_value)
	for tick in _MOST_TICKS:
		if untended.phase != CrisisGame.Phase.PLAYING:
			break
		untended.step()
	measured["survived untended"] = untended.phase == CrisisGame.Phase.WON
	measured["value saved untended"] = untended.score()
	measured["towns lost untended"] = untended.towns_lost()
	return measured


## The game's content with a crew taking [param travel] ticks to cross a
## region, or null when it cannot be read.
static func _with_travel(travel: int) -> CrisisDefinitions:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	if not data is Dictionary or not data.get("scenario") is Dictionary:
		return null
	data["scenario"]["crew_travel"] = travel
	var read := CrisisDefinitions.from_dictionary(data)
	return read.value() if read.is_ok() else null


static func _tend(
	tended: CrisisGame, label: String, measured: Dictionary, careful: bool = false
) -> void:
	var crews_sent := 0
	var drops := 0
	for tick in _MOST_TICKS:
		if tended.phase != CrisisGame.Phase.PLAYING:
			break
		if careful:
			_guard_towns(tended)
			_free_a_crew(tended)
		var hottest := _worst(tended, false) if careful else _hottest(tended)
		if hottest != HexMap.NONE and tended.water_drop(hottest).is_ok():
			drops += 1
		while tended.free_crews() > 0:
			var target := _worst(tended, true) if careful else _hottest(tended)
			if target == HexMap.NONE or tended.assign_crew(target).is_failure():
				break
			crews_sent += 1
		tended.step()
	measured["survived" + label] = tended.phase == CrisisGame.Phase.WON
	measured["value saved" + label] = tended.score()
	measured["towns lost" + label] = tended.towns_lost()
	measured["crews sent" + label] = crews_sent
	measured["water drops" + label] = drops
	measured["ticks" + label] = tended.tick


## How much a fire matters to the towns: 3 when a town is burning, 2 when
## it is beside one still standing, 1 anywhere else.
static func _threat(game: CrisisGame, index: int) -> int:
	if game.region(index)["town"]:
		return 3
	for beside in game.map.neighbours(index):
		var region := game.region(beside)
		if region["town"] and not region["burned"]:
			return 2
	return 1


## The fire a careful player deals with next: the greatest threat to a
## town, then the one with fewest crews, then the nearest, then the
## hottest. With [param for_crew], a fire that already has two crews at it
## or on the way is passed over.
static func _worst(game: CrisisGame, for_crew: bool) -> int:
	var best := HexMap.NONE
	var best_key: Array = []
	for index in game.map.size():
		var region := game.region(index)
		if not region["burning"]:
			continue
		var crews: int = region["crews"] + region["coming"]
		if for_crew and crews >= 2:
			continue
		var key := [-_threat(game, index), crews, region["travel"], -float(region["heat"])]
		if best == HexMap.NONE or key < best_key:
			best = index
			best_key = key
	return best


## Cuts a firebreak round any standing town a fire has reached the edge of,
## while the budget still covers a water drop afterwards.
static func _guard_towns(game: CrisisGame) -> void:
	var reserve := game.stat(&"firebreak_cost") + game.stat(&"drop_cost")
	for index in game.map.size():
		if not game.region(index)["burning"]:
			continue
		for beside in game.map.neighbours(index):
			var region := game.region(beside)
			var open: bool = not region["burning"] and not region["burned"]
			if region["town"] and open and not region["firebreak"] and game.budget >= reserve:
				game.build_firebreak(beside)


## When every crew is out and a fire that threatens a town has nobody at it
## or coming, calls one back from a fire that threatens none.
static func _free_a_crew(game: CrisisGame) -> void:
	if game.free_crews() > 0 or game.crews_on_the_road() > 0:
		return
	var needed := _worst(game, true)
	if needed == HexMap.NONE or _threat(game, needed) < 2:
		return
	var there := game.region(needed)
	if there["crews"] + there["coming"] > 0:
		return
	for index in game.map.size():
		if game.region(index)["crews"] > 0 and _threat(game, index) == 1:
			game.recall_crew(index)
			return


## The burning region most in need: fewest crews first, then hottest.
static func _hottest(game: CrisisGame) -> int:
	var best := HexMap.NONE
	var best_crews := 0
	var best_heat := 0.0
	for index in game.map.size():
		var region := game.region(index)
		if not region["burning"]:
			continue
		var crews: int = region["crews"] + region["coming"]
		var heat: float = region["heat"]
		if best == HexMap.NONE or crews < best_crews or (crews == best_crews and heat > best_heat):
			best = index
			best_crews = crews
			best_heat = heat
	return best
