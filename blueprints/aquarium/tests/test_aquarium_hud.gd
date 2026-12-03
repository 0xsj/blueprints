extends TestCase
## The words the HUD uses for how creatures and water are doing.


func test_a_creature_is_described_by_its_worst_trouble() -> void:
	var well := {"sick": false, "hunger": 0.1, "lonely": false, "mood": 1.0, "adult": true}
	check_eq(AquariumHud.mood_word(well), "content")
	var young := well.duplicate()
	young["adult"] = false
	check_eq(AquariumHud.mood_word(young), "growing")
	var lonely := young.duplicate()
	lonely["lonely"] = true
	lonely["mood"] = 0.75
	check_eq(AquariumHud.mood_word(lonely), "lonely")
	var hungry := lonely.duplicate()
	hungry["hunger"] = AquariumGame.HUNGRY_FROM
	check_eq(AquariumHud.mood_word(hungry), "hungry")
	var sick := hungry.duplicate()
	sick["sick"] = true
	check_eq(AquariumHud.mood_word(sick), "unwell")
	var murky := well.duplicate()
	murky["mood"] = 0.6
	check_eq(AquariumHud.mood_word(murky), "unhappy", "dirty water with nothing else wrong")


func test_water_is_described_by_how_dirty_it_is() -> void:
	check_eq(AquariumHud.water_word(0.0), "clean")
	check_eq(AquariumHud.water_word(AquariumGame.DIRTY_FROM * 0.5), "cloudy")
	check_eq(AquariumHud.water_word(AquariumGame.DIRTY_FROM), "dirty")
	check_eq(AquariumHud.water_word(1.0), "dirty")
