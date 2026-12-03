class_name PlacementDefinitions
extends RefCounted
## The game's content: buildings, packs and progression numbers, checked on
## the way in. The contract is contracts/behavior/placement-builder.md.

const MAX_RADIUS := 6
const MAX_POINTS := 1000
const MAX_COUNT := 99
const _BONUS_KINDS: Array[String] = ["terrain", "building"]

var map_width: int = 24
var map_height: int = 24
## Score needed for the first level, and how much more each later level needs.
var threshold_first: int = 12
var threshold_growth: int = 6
var starting_pack: StringName
## Building ids in file order.
var building_ids: Array[StringName] = []
## Each pack is a dictionary with: id (StringName), name (String), min_level
## (int), offered (bool) and contents (building id to count).
var packs: Array[Dictionary] = []

var _buildings: Dictionary = {}


static func load_file(path: String) -> Outcome:
	var loaded := DefinitionReader.load_json(path)
	if loaded.is_failure():
		return loaded
	return from_dictionary(loaded.value())


## Returns the definitions, or a failure whose details list every problem found.
static func from_dictionary(data: Variant) -> Outcome:
	if not (data is Dictionary):
		return Outcome.failure(DefinitionReader.INVALID, "Definitions must be an object.")
	var definitions := PlacementDefinitions.new()
	var reader := DefinitionReader.new()
	definitions._read(data, reader)
	return reader.outcome(definitions)


func has_building(id: StringName) -> bool:
	return _buildings.has(id)


func building(id: StringName) -> BuildingDefinition:
	return _buildings.get(id)


## The pack with this id, or an empty dictionary.
func pack(id: StringName) -> Dictionary:
	for candidate in packs:
		if candidate["id"] == id:
			return candidate
	return {}


## Total score needed to reach [param level]; level 0 needs nothing.
func threshold_for(level: int) -> int:
	if level <= 0:
		return 0
	return level * threshold_first + threshold_growth * level * (level - 1) / 2


func _read(data: Dictionary, reader: DefinitionReader) -> void:
	var map := reader.object(data, "map", "definitions", false)
	var smallest := IslandMap.MIN_SIZE
	var largest := IslandMap.MAX_SIZE
	map_width = reader.whole(map, "width", "map", smallest, largest, map_width, false)
	map_height = reader.whole(map, "height", "map", smallest, largest, map_height, false)

	var thresholds := reader.object(data, "thresholds", "definitions", false)
	threshold_first = reader.whole(
		thresholds, "first", "thresholds", 1, MAX_POINTS, threshold_first, false
	)
	threshold_growth = reader.whole(
		thresholds, "growth", "thresholds", 0, MAX_POINTS, threshold_growth, false
	)

	var listed := reader.list(data, "buildings", "definitions")
	for index in listed.size():
		var where := "buildings[%d]" % index
		_read_building(reader.entry(listed[index], where), where, reader)
	# A bonus may name a building that appears later in the file, so targets
	# are checked once every building is known.
	for id in building_ids:
		for bonus in building(id).bonuses:
			if bonus["kind"] == &"building" and not _buildings.has(bonus["target"]):
				reader.problem(String(id), "bonus names unknown building '%s'" % bonus["target"])

	var listed_packs := reader.list(data, "packs", "definitions")
	for index in listed_packs.size():
		var where := "packs[%d]" % index
		_read_pack(reader.entry(listed_packs[index], where), where, reader)

	starting_pack = StringName(reader.text(data, "starting_pack", "definitions"))
	if starting_pack != &"" and pack(starting_pack).is_empty():
		reader.problem("definitions", "starting_pack '%s' is not a listed pack" % starting_pack)


func _read_building(source: Dictionary, where: String, reader: DefinitionReader) -> void:
	if source.is_empty():
		return
	var definition := BuildingDefinition.new()
	definition.id = StringName(reader.text(source, "id", where))
	if _buildings.has(definition.id):
		reader.problem(where, "duplicate id '%s'" % definition.id)
		return
	definition.display_name = reader.text(source, "name", where)
	definition.base = reader.whole(source, "base", where, -MAX_POINTS, MAX_POINTS, 0)
	definition.radius = reader.whole(source, "radius", where, 1, MAX_RADIUS, 1)
	definition.shape = StringName(reader.text(source, "shape", where, "house", false))
	definition.color = reader.color(source, "color", where, Color.WHITE)

	for terrain_name: Variant in reader.list(source, "terrains", where):
		var terrain := IslandMap.terrain_from_name(StringName(str(terrain_name)))
		if terrain < 0 or terrain == IslandMap.Terrain.WATER:
			reader.problem(where, "cannot build on terrain '%s'" % terrain_name)
		elif not definition.terrains.has(terrain):
			definition.terrains.append(terrain)

	var bonuses := reader.list(source, "bonuses", where, false, true)
	for index in bonuses.size():
		var bonus_where := "%s.bonuses[%d]" % [where, index]
		var bonus := reader.entry(bonuses[index], bonus_where)
		if not bonus.is_empty():
			definition.bonuses.append(_read_bonus(bonus, bonus_where, reader))

	_buildings[definition.id] = definition
	building_ids.append(definition.id)


func _read_bonus(source: Dictionary, where: String, reader: DefinitionReader) -> Dictionary:
	var kind := StringName(reader.choice(source, "kind", where, _BONUS_KINDS, "building"))
	var target := StringName(reader.text(source, "target", where))
	var bonus := {
		"kind": kind,
		"target": target,
		"terrain": -1,
		"points": reader.whole(source, "points", where, -MAX_POINTS, MAX_POINTS, 0),
		"limit": reader.whole(source, "limit", where, 0, MAX_COUNT, 0, false),
	}
	if kind == &"terrain":
		bonus["terrain"] = IslandMap.terrain_from_name(target)
		if bonus["terrain"] < 0:
			reader.problem(where, "unknown terrain '%s'" % target)
	return bonus


func _read_pack(source: Dictionary, where: String, reader: DefinitionReader) -> void:
	if source.is_empty():
		return
	var id := StringName(reader.text(source, "id", where))
	if not pack(id).is_empty():
		reader.problem(where, "duplicate id '%s'" % id)
		return
	var contents := {}
	var listed := reader.object(source, "contents", where)
	if source.get("contents") is Dictionary and listed.is_empty():
		reader.problem(where, "contents must not be empty")
	for key: Variant in listed:
		var building_id := StringName(str(key))
		if not _buildings.has(building_id):
			reader.problem(where, "unknown building '%s'" % building_id)
			continue
		contents[building_id] = reader.whole(listed, str(key), where, 1, MAX_COUNT, 1)
	var pack_entry := {
		"id": id,
		"name": reader.text(source, "name", where),
		"min_level": reader.whole(source, "min_level", where, 0, MAX_COUNT, 0, false),
		"offered": reader.flag(source, "offered", where, true),
		"contents": contents,
	}
	packs.append(pack_entry)
