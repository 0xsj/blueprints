class_name BuildingDefinition
extends RefCounted
## One kind of building, as read from the definitions file. Instances are
## created by PlacementDefinitions and are not changed afterwards.

var id: StringName
var display_name: String
## IslandMap.Terrain values this building may stand on.
var terrains: Array[int] = []
## Points scored for placing it, before neighbour bonuses.
var base: int = 0
## How far, in cells, it looks for neighbours.
var radius: int = 1
## Appearance hints for the presentation; rules ignore them.
var color := Color.WHITE
var shape: StringName = &"house"
## Each bonus is a dictionary with: kind (&"terrain" or &"building"), target
## (StringName), terrain (int, for terrain bonuses), points (int, may be
## negative) and limit (int, most matches counted; 0 means no limit).
var bonuses: Array[Dictionary] = []


func allows_terrain(terrain: int) -> bool:
	return terrains.has(terrain)
