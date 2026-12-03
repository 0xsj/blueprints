extends TestCase
## The dispatch season: crews drive out from a station and back, and are no
## use while they are on the road.

const DATA_PATH := "res://data/crisis.json"
# The station's town, a lake, and the one region that can burn, two away.
const LINE: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0)]
const KINDS: Array[StringName] = [&"town", &"lake", &"grass"]
const FAR := 2
## Two regions at two ticks each.
const TRIP := 4


func _content(scenario: Dictionary = {}) -> CrisisDefinitions:
	return _outcome(scenario).value()


func _outcome(scenario: Dictionary = {}) -> Outcome:
	var data := {
		"scenario":
		{
			"radius": 1,
			"towns": 1,
			"season_ticks": 100,
			"ignition_ticks": [0],
			"start_budget": 10,
			"crews": 2,
			"crew_travel": 2,
			"event_interval": 0,
			"lose_towns": 1,
			"firebreak_cost": 4,
			"drop_cost": 3,
			"drop_cooldown": 5,
		},
		"stats":
		{
			"growth": 0.01,
			"crew_power": 0.2,
			"spread": 0.0,
			"burn_rate": 0.1,
			"income": 1.0,
			"firebreak": 0.0,
			"drop_power": 0.9,
			"wind_bonus": 0.0,
		},
		"terrains":
		[
			{
				"id": "town",
				"name": "Town",
				"town": true,
				"fuel": 10,
				"flammability": 0,
				"value": 10
			},
			{
				"id": "grass",
				"name": "Grass",
				"fuel": 10,
				"flammability": 1,
				"value": 2,
				"weight": 1
			},
			{"id": "lake", "name": "Lake", "fuel": 0, "flammability": 0, "value": 1},
		],
		"upgrades": [],
	}
	data["scenario"].merge(scenario, true)
	return CrisisDefinitions.from_dictionary(data)


## A dispatch season with a fire burning two regions from the station.
func _season(scenario: Dictionary = {}, as_dispatch: bool = true) -> CrisisGame:
	var map: HexMap = HexMap.from_cells(LINE).value()
	var game := CrisisGame.create_on(_content(scenario), map, KINDS, 1, as_dispatch)
	game.step()
	return game


func _steps(game: CrisisGame, count: int) -> void:
	for step in count:
		game.step()


func test_the_fixture_burns_where_it_should() -> void:
	var game := _season()
	check(game.region(FAR)["burning"], "the far region is on fire")
	check(game.dispatch, "it is a dispatch season")
	check_eq(game.station, 0, "the station is in the town")
	check(game.region(0)["station"] and not game.region(FAR)["station"])


func test_a_crew_takes_time_to_arrive_and_fights_only_then() -> void:
	var game := _season()
	check_eq(game.travel_ticks(FAR), TRIP)
	check_eq(game.region(FAR)["travel"], TRIP)
	check(game.assign_crew(FAR).is_ok())
	check_eq(game.free_crews(), 1, "a crew on the road is not free")
	check_eq(game.crews_on_the_road(), 1)
	var region := game.region(FAR)
	check_eq(region["crews"], 0, "nobody is there yet")
	check_eq(region["coming"], 1)
	check_eq(region["arrives_in"], TRIP)
	var heat: float = region["heat"]
	_steps(game, TRIP - 1)
	check_eq(game.region(FAR)["crews"], 0, "one tick short, still nobody")
	check_eq(game.region(FAR)["arrives_in"], 1)
	check(game.region(FAR)["heat"] > heat, "and the fire has grown meanwhile")
	heat = game.region(FAR)["heat"]
	game.step()
	region = game.region(FAR)
	check_eq(region["crews"], 1, "the crew has arrived")
	check_eq(region["coming"], 0)
	check_eq(region["arrives_in"], 0)
	check(region["heat"] < heat, "and fights from the tick it arrives")
	check_eq(game.crews_on_the_road(), 0)
	check_eq(game.free_crews(), 1)
	var kinds := game.feed().map(func(entry: Dictionary) -> StringName: return entry["kind"])
	check(kinds.has(&"crew_arrived"), "the arrival is reported: %s" % [kinds])


func test_a_recalled_crew_is_no_use_until_it_is_home() -> void:
	var game := _season()
	game.assign_crew(FAR)
	_steps(game, TRIP)
	check(game.recall_crew(FAR).is_ok())
	check_eq(game.region(FAR)["crews"], 0)
	check_eq(game.free_crews(), 1, "it is on the road home")
	var trips := game.crew_trips()
	check_eq(trips.size(), 1)
	check_eq(trips[0]["to"], HexMap.NONE, "bound for the station")
	check_eq(trips[0]["from"], FAR)
	check_eq(trips[0]["left"], TRIP)
	_steps(game, TRIP - 1)
	check_eq(game.free_crews(), 1)
	game.step()
	check_eq(game.free_crews(), 2, "home, and free again")
	check_eq(game.recall_crew(FAR).code(), &"no_crew_there")


func test_crews_that_put_a_fire_out_drive_home() -> void:
	var game := _season()
	game.assign_crew(FAR)
	game.assign_crew(FAR)
	check_eq(game.free_crews(), 0)
	check_eq(game.assign_crew(FAR).code(), &"no_free_crew")
	var steps := 0
	while game.region(FAR)["burning"] and steps < 50:
		game.step()
		steps += 1
	check(not game.region(FAR)["burning"] and not game.region(FAR)["burned"], "the fire is out")
	check_eq(game.region(FAR)["crews"], 0)
	check_eq(game.crews_on_the_road(), 2, "both are driving back")
	check_eq(game.free_crews(), 0)
	_steps(game, TRIP)
	check_eq(game.free_crews(), 2)


func test_a_crew_that_finds_the_fire_gone_turns_for_home() -> void:
	var game := _season()
	game.assign_crew(FAR)
	check(game.water_drop(FAR).is_ok(), "the aircraft gets there first")
	check(not game.region(FAR)["burning"])
	_steps(game, TRIP)
	check_eq(game.region(FAR)["crews"], 0, "it does not stay where nothing burns")
	check_eq(game.crews_on_the_road(), 1, "it has turned round")
	check_eq(game.crew_trips()[0]["to"], HexMap.NONE)
	_steps(game, TRIP)
	check_eq(game.free_crews(), 2)


func test_a_fire_at_the_station_needs_no_journey() -> void:
	var game := _season()
	check_eq(game.travel_ticks(0), 0)
	check_eq(game.travel_ticks(1), 2)
	check_eq(game.travel_ticks(99), 0, "an unknown region is no journey")


func test_without_dispatch_crews_arrive_at_once_as_before() -> void:
	var game := _season({}, false)
	check(not game.dispatch)
	check_eq(game.station, HexMap.NONE)
	check_eq(game.travel_ticks(FAR), 0)
	game.assign_crew(FAR)
	check_eq(game.region(FAR)["crews"], 1)
	check_eq(game.crews_on_the_road(), 0)
	game.recall_crew(FAR)
	check_eq(game.free_crews(), 2)


func test_a_slower_road_is_a_longer_journey() -> void:
	check_eq(_season({"crew_travel": 5}).travel_ticks(FAR), 10)
	check(_outcome({"crew_travel": 1}).is_ok(), "the quickest road allowed")
	var refused := _outcome({"crew_travel": 0})
	check(refused.is_failure(), "a road that takes no time is not a dispatch setting")
	check(str(refused.details()).contains("crew_travel"), str(refused.details()))


func test_a_season_saved_with_crews_on_the_road_continues_exactly() -> void:
	var game := _season()
	game.assign_crew(FAR)
	_steps(game, 2)
	game.assign_crew(FAR)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(game.to_dictionary()))
	var restored := CrisisGame.restore(_content(), saved)
	check(restored.is_ok(), str(restored.details()))
	var copy: CrisisGame = restored.value()
	check(copy.dispatch)
	check_eq(copy.station, 0)
	check_eq(copy.crews_on_the_road(), 2)
	check_eq(copy.region(FAR)["arrives_in"], 2)
	_steps(game, 12)
	_steps(copy, 12)
	check_eq(JSON.stringify(copy.to_dictionary()), JSON.stringify(game.to_dictionary()))


func test_a_save_with_impossible_journeys_is_refused() -> void:
	var game := _season()
	game.assign_crew(FAR)
	var good: Dictionary = JSON.parse_string(JSON.stringify(game.to_dictionary()))
	var damaged: Array = [
		["trips", [[9, -1, 2, 4]], "a region the map has not"],
		["trips", [[2, -1, 5, 4]], "more left than the whole trip"],
		["trips", [[2, 1, 2, 4]], "neither out nor home"],
		["trips", [[2, -1, 2, 4], [2, -1, 2, 4], [2, -1, 2, 4]], "more crews than exist"],
		["trips", ["soon"], "not a trip"],
		["station", -1, "a dispatch season with no station"],
		["travel", 0, "crews on the road where there are no roads"],
	]
	for entry: Array in damaged:
		var save := good.duplicate(true)
		save[entry[0]] = entry[1]
		check_eq(CrisisGame.restore(_content(), save).code(), &"save_incompatible", entry[2])


func test_a_save_from_before_dispatch_still_loads() -> void:
	var game := _season({}, false)
	var old: Dictionary = JSON.parse_string(JSON.stringify(game.to_dictionary()))
	for key: String in ["travel", "station", "trips"]:
		old.erase(key)
	var restored := CrisisGame.restore(_content(), old)
	check(restored.is_ok(), str(restored.details()))
	check(not (restored.value() as CrisisGame).dispatch)


func test_the_shipped_season_can_be_played_either_way_on_the_same_map() -> void:
	var content: CrisisDefinitions = CrisisDefinitions.load_file(DATA_PATH).value()
	var plain := CrisisGame.create(content, 7)
	var roads := CrisisGame.create(content, 7, true)
	check(not plain.dispatch and roads.dispatch)
	check_eq(roads.to_dictionary()["terrain"], plain.to_dictionary()["terrain"], "the same map")
	check_eq(roads.wind, plain.wind)
	check(roads.region(roads.station)["town"], "the station is in a town")
	var farthest := 0
	for index in roads.map.size():
		farthest = maxi(farthest, roads.travel_ticks(index))
	check(farthest >= content.crew_travel * content.radius, "somewhere is a real drive away")


func test_crews_on_the_road_are_counted_and_arrive_in_turn() -> void:
	var roads := CrewRoads.new()
	roads.send(3, 2)
	roads.send(3, 1)
	roads.send_home(5, 1)
	check_eq(roads.away(), 3)
	check_eq(roads.coming_to(3), 2)
	check_eq(roads.coming_to(5), 0, "a crew leaving a region is not coming to it")
	check_eq(roads.next_arrival(3), 1)
	check_eq(roads.next_arrival(4), 0)
	check_eq(Array(roads.advance()), [3], "one crew arrives; the one home is simply free")
	check_eq(roads.away(), 1)
	check_eq(Array(roads.advance()), [3])
	check_eq(roads.away(), 0)
	roads.send(1, 0)
	check_eq(roads.next_arrival(1), 1, "no journey takes less than a tick")
	var copy := CrewRoads.new()
	check(copy.restore(roads.to_array(), 4))
	check_eq(copy.trips(), roads.trips())
	check(not copy.restore([[1, -1, 1]], 4), "a trip with a part missing")
	check_eq(copy.away(), 1, "a refused restore changes nothing")


func test_distance_counts_steps_across_the_grid() -> void:
	var map := HexMap.disc(2)
	var centre := map.index_of(Vector2i(0, 0))
	check_eq(map.distance(centre, centre), 0)
	for neighbour in map.neighbours(centre):
		check_eq(map.distance(centre, neighbour), 1)
	check_eq(map.distance(map.index_of(Vector2i(-2, 0)), map.index_of(Vector2i(2, 0))), 4)
	check_eq(map.distance(map.index_of(Vector2i(0, -2)), map.index_of(Vector2i(0, 2))), 4)
	check_eq(map.distance(map.index_of(Vector2i(2, -2)), map.index_of(Vector2i(-2, 2))), 4)
	check_eq(map.distance(map.index_of(Vector2i(1, -2)), map.index_of(Vector2i(0, 1))), 3)
	check_eq(map.distance(centre, 999), 0)
