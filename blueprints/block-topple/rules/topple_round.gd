class_name ToppleRound
extends RefCounted
## One go at one level: how many balls are left, which blocks have fallen,
## and whether it is won or lost. It does not move anything. The scene
## moves the blocks with the engine's physics and tells the round what
## happened: a block fell, everything came to rest. The contract is
## contracts/behavior/block-topple.md.

## The round is waiting for a throw, waiting for the blocks to come to
## rest, or over.
enum State { AIMING, MOVING, WON, LOST }

var content: ToppleDefinitions
var level: Dictionary
var level_index := 0
var state := State.AIMING
var balls_left := 0
var gold_left := 0
## Blue blocks that have fallen.
var keeps_lost := 0
var events := EventLog.new()

## Piece index to true, for those that have fallen.
var _fallen: Dictionary = {}


## A round of the level at [param index] of the content's levels.
static func create(definitions: ToppleDefinitions, index: int) -> ToppleRound:
	var made := ToppleRound.new()
	made.content = definitions
	made.level_index = clampi(index, 0, maxi(definitions.levels.size() - 1, 0))
	made.level = definitions.levels[made.level_index]
	made.balls_left = made.level["balls"]
	made.gold_left = definitions.count(made.level, ToppleDefinitions.Role.GOLD)
	return made


func is_over() -> bool:
	return state == State.WON or state == State.LOST


func balls_thrown() -> int:
	return int(level["balls"]) - balls_left


func has_fallen(piece: int) -> bool:
	return _fallen.has(piece)


## How many blocks of any kind have fallen.
func fallen_count() -> int:
	return _fallen.size()


## Throws a ball with this aim. On success the value is the ball's
## velocity, for the scene to give it. Fails with [code]over[/code],
## [code]moving[/code] while the last throw is still being played out,
## [code]no_balls[/code], or [code]bad_aim[/code] for an aim that is not
## a turn from -1 to 1 and a power from 0 to 1.
func throw(turn: float, power: float) -> Outcome:
	if is_over():
		return Outcome.failure(&"over", "The level is over.")
	if state == State.MOVING:
		return Outcome.failure(&"moving", "Wait for the blocks to come to rest.")
	if balls_left <= 0:
		return Outcome.failure(&"no_balls", "There are no balls left.")
	if (
		not is_finite(turn)
		or not is_finite(power)
		or absf(turn) > 1.0
		or power < 0.0
		or power > 1.0
	):
		return Outcome.failure(&"bad_aim", "That is not an aim.")
	balls_left -= 1
	state = State.MOVING
	events.add({"kind": &"thrown", "ball": balls_thrown(), "turn": turn, "power": power})
	return Outcome.success(ToppleAim.velocity(content, turn, power))


## The scene saw the block at [param piece] of the level's pieces go over
## the edge. A block falls once; a block that is not in the level, and
## anything after the round is over, is ignored.
func piece_fell(piece: int) -> void:
	var pieces: Array = level["pieces"]
	if is_over() or piece < 0 or piece >= pieces.size() or _fallen.has(piece):
		return
	_fallen[piece] = true
	var role: int = pieces[piece]["role"]
	if role == ToppleDefinitions.Role.GOLD:
		gold_left -= 1
	elif role == ToppleDefinitions.Role.KEEP:
		keeps_lost += 1
	events.add({"kind": &"fell", "piece": piece, "role": role})


## The scene saw everything come to rest after a throw. This is when a
## round is decided, so that a blue block that goes over with the last
## gold one still counts: lost if a blue block fell, won if no gold is
## left, lost if gold is left and no ball is, and otherwise there is
## another throw.
func came_to_rest() -> void:
	if state != State.MOVING:
		return
	if keeps_lost > 0:
		_end(State.LOST, &"keep_fell")
	elif gold_left == 0:
		_end(State.WON, &"")
	elif balls_left == 0:
		_end(State.LOST, &"no_balls")
	else:
		state = State.AIMING


## Stars for the round as it stands: none unless it is won, three for
## clearing it within the level's par of balls, two for one ball more, and
## otherwise one.
func stars() -> int:
	if state != State.WON:
		return 0
	var over_par := balls_thrown() - int(level["par"])
	return 3 if over_par <= 0 else (2 if over_par == 1 else 1)


func _end(new_state: State, reason: StringName) -> void:
	state = new_state
	if new_state == State.WON:
		events.add({"kind": &"won", "stars": stars(), "balls": balls_thrown()})
	else:
		events.add({"kind": &"lost", "reason": reason})
