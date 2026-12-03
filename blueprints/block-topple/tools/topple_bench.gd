class_name ToppleBench
extends RefCounted
## Plays levels with the real physics and no screen, for the tests, the
## automatic games and the search for solutions. Everything here waits for
## the physics, so it is called with await.

## How many times faster than play the physics is run.
const SPEED := 30
const _DATA_PATH := "res://data/topple.json"


static func content() -> ToppleDefinitions:
	return ToppleDefinitions.load_file(_DATA_PATH).value_or(null)


## A world in the tree with the content's table laid, to be closed with
## SceneHarness.close when done with.
static func open(definitions: ToppleDefinitions) -> ToppleWorld:
	var world := ToppleWorld.new()
	world.still = true
	SceneHarness.add(world)
	world.show_table(definitions)
	return world


## Plays a level from the start with these throws, each a Vector2 of turn
## and power, stopping when the level is over, and returns the round.
static func play(
	world: ToppleWorld, definitions: ToppleDefinitions, index: int, throws: Array
) -> ToppleRound:
	var round_played := ToppleRound.create(definitions, index)
	world.build(round_played.level)
	var fell := func(piece: int) -> void: round_played.piece_fell(piece)
	world.piece_fell.connect(fell)
	for aim: Vector2 in throws:
		var thrown := round_played.throw(aim.x, aim.y)
		if thrown.is_failure():
			break
		world.throw(thrown.value())
		while world.is_moving():
			await SceneHarness.simulate(0.25, SPEED)
		round_played.came_to_rest()
	world.piece_fell.disconnect(fell)
	return round_played
