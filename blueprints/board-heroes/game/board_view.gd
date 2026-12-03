class_name BoardView
extends Node3D
## Draws a BoardGame as a table-top board: the loop of spaces, the buildings
## on owned property, a piece for each player and the dice. It is told what
## to show, and what has just happened so it can be shown happening, and
## holds no rules.

const CELL := 1.0
const MODEL_PATH := "res://art/models/%s.glb"

## Models are drawn larger than life, so they read on a phone.
const _BUILDING_SCALE := 1.35
const _PIECE_SCALE := 1.45
const _GAP := 0.05
const _TILE_HEIGHT := 0.14
const _BAND_DEPTH := 0.3
const _HOP_HEIGHT := 0.28
const _HOP_SECONDS := 0.16
const _LONGEST_MOVE_SECONDS := 1.5
const _ROLL_SECONDS := 0.7
const _DIE_SIZE := 0.3
const _TABLE := Color("#6b4f36")
const _LAWN := Color("#8fbf6a")
const _PLAIN := Color("#f2e8d5")
const _INK := Color("#2f3a44")
const _SELECTED := Color(1.0, 1.0, 1.0, 0.45)
const _DUST := Color(0.93, 0.88, 0.74, 0.9)
const _ASH := Color(0.25, 0.23, 0.22, 0.85)
const _GOLD := Color("#f6c443")
const _SPARKLE := Color(1.0, 0.95, 0.6, 0.95)
const _SHIELD := Color(0.55, 0.8, 1.0, 0.4)
const _POWER := Color(1.0, 1.0, 1.0, 0.7)
const _CONFETTI: Array[Color] = [
	Color(0.95, 0.35, 0.4, 0.95), Color(0.35, 0.7, 0.95, 0.95), Color(1.0, 0.85, 0.3, 0.95)
]
const _COINS_IN_A_PAYMENT := 5
const _COIN_SECONDS := 0.45
const _COIN_GAP_SECONDS := 0.06
const _COIN_ARC := 1.3
const _SPACE_COLORS := {
	"start": Color("#f4cf6b"),
	"event": Color("#d6c6ea"),
	"rest": Color("#cfe6c4"),
	"tax": Color("#cdd3da"),
}
## Where each seat stands on a space, so pieces that share one do not overlap.
const _SLOTS: Array[Vector2] = [
	Vector2(-0.17, -0.17), Vector2(0.17, -0.17), Vector2(-0.17, 0.17), Vector2(0.17, 0.17)
]

var _count := 0
var _centres := PackedVector2Array()
var _outward := PackedVector2Array()
var _holders: Array[Node3D] = []
var _held: PackedStringArray = PackedStringArray()
var _pieces: Array[Node3D] = []
var _markers: Array[MeshInstance3D] = []
var _shown := PackedInt32Array()
var _moves: Dictionary = {}
var _dice: Array[Node3D] = []
var _dice_tween: Tween
var _selection: MeshInstance3D
var _still := false
## How many times each kind of moment has been shown since the board was
## built: land, claim, raise, charge, coins, event, shield, power, sale, out,
## win.
var _shown_moments := Tally.new()


## Builds the board, the pieces and the dice for a game, as it stands.
func show_game(game: BoardGame) -> void:
	for child in get_children():
		child.queue_free()
	_moves.clear()
	_holders.clear()
	_pieces.clear()
	_markers.clear()
	_dice.clear()
	_dice_tween = null
	_shown_moments.clear()
	_count = game.definitions.spaces.size()
	_centres = BoardLayout.positions(_count, CELL)
	_outward = BoardLayout.outward(_count)
	_held.resize(_count)
	_held.fill("")

	_add_table()
	for index in _count:
		_add_space(game, index)
	_add_pieces(game)
	_add_dice(game)

	_selection = MeshInstance3D.new()
	var plate := BoxMesh.new()
	plate.size = Vector3(CELL, 0.02, CELL)
	_selection.mesh = plate
	_selection.material_override = LookMaterials.translucent(_SELECTED)
	_selection.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_selection.visible = false
	add_child(_selection)

	refresh(game, false)
	show_dice(game.last_roll)


## Brings buildings, owners and the turn marker up to date. Pieces that are
## not being moved are put where their players are. With [param animate], a
## building that has just appeared drops in.
func refresh(game: BoardGame, animate: bool = true) -> void:
	if _count == 0:
		return
	for index in _count:
		var space := game.space(index)
		if space["kind"] != "property":
			continue
		var owner_index: int = space["owner"]
		var state := (
			"" if owner_index == BoardGame.NO_ONE else "%d|%d" % [owner_index, space["level"]]
		)
		if _held[index] == state:
			continue
		_held[index] = state
		var holder := _holders[index]
		for child in holder.get_children():
			child.queue_free()
		if owner_index == BoardGame.NO_ONE:
			continue
		var level: int = space["level"]
		var model := _model("stake" if level == 0 else "building_%d" % mini(level, 3))
		if model == null:
			continue
		LookModels.repaint(model, _player_color(game, owner_index))
		holder.add_child(model)
		if animate:
			Motion.drop_in(model, _still, 0.8)
	for index in _pieces.size():
		var player := game.player(index)
		_pieces[index].visible = not player["out"]
		_markers[index].visible = index == game.current and game.phase != BoardGame.Phase.OVER
		if not _moves.has(index):
			place_piece(index, player["position"])


## Puts a piece on a space at once.
func place_piece(player_index: int, space_index: int) -> void:
	if player_index < 0 or player_index >= _pieces.size():
		return
	_stop_move(player_index)
	_shown[player_index] = space_index
	_pieces[player_index].position = _standing(space_index, player_index)


## The space a piece is shown on, or is on its way to.
func shown_space(player_index: int) -> int:
	if player_index < 0 or player_index >= _shown.size():
		return BoardGame.NO_ONE
	return _shown[player_index]


## Hops a piece through [param stops], space indexes in order, and returns
## how long that takes in seconds. With reduced motion it is put on the last
## one at once.
func move_piece(player_index: int, stops: Array[int]) -> float:
	if player_index < 0 or player_index >= _pieces.size() or stops.is_empty():
		return 0.0
	if _still or not is_inside_tree():
		place_piece(player_index, stops[-1])
		return 0.0
	_stop_move(player_index)
	_shown[player_index] = stops[-1]
	var piece := _pieces[player_index]
	var each := minf(_HOP_SECONDS, _LONGEST_MOVE_SECONDS / stops.size())
	var tween := create_tween()
	var from := piece.position
	for stop in stops:
		var to := _standing(stop, player_index)
		tween.tween_method(_hop.bind(piece, from, to), 0.0, 1.0, each)
		from = to
	tween.finished.connect(_move_done.bind(player_index, tween))
	_moves[player_index] = tween
	return each * stops.size()


## Shows one thing the rules have reported, where it happened: [param entry]
## is an entry of the game's feed. Call it after [method refresh], so the
## board already stands as the entry left it. Reduced motion shows nothing.
func show_event(game: BoardGame, entry: Dictionary) -> void:
	if _count == 0 or _still or not is_inside_tree():
		return
	var who: int = entry.get("player", BoardGame.NO_ONE)
	var at: int = entry.get("space", BoardGame.NO_ONE)
	var has_piece := who >= 0 and who < _pieces.size()
	var has_space := at >= 0 and at < _count
	match entry.get("kind", &""):
		&"buy":
			if has_space and has_piece:
				_burst(&"claim", _space_top(at), _player_color(game, who), 3.2)
		&"upgrade":
			if has_space:
				_burst(&"raise", _space_top(at) + Vector3(0.0, 0.5, 0.0), _SPARKLE, 3.4)
		&"rent":
			if not has_space or not has_piece:
				return
			_note(&"charge")
			for child in _holders[at].get_children():
				Motion.pop(child, false, 0.3)
			var holder: int = game.space(at)["owner"]
			var to := _bank() if holder < 0 or holder >= _pieces.size() else _chest(holder)
			_pay(_chest(who), to)
		&"tax":
			if has_piece:
				_pay(_chest(who), _bank())
		&"lap":
			if has_piece:
				_pay(_bank(), _chest(who))
		&"event":
			if has_space:
				for child in _holders[at].get_children():
					Motion.pop(child, false, 0.4)
				_burst(&"event", _space_top(at) + Vector3(0.0, 0.4, 0.0), _SPARKLE, 3.0)
		&"shield":
			if has_piece:
				_swell(&"shield", _dome(), _pieces[who].position, 1.5, _SHIELD)
		&"power":
			if has_piece:
				_swell(&"power", _hoop(), _pieces[who].position + Vector3(0, 0.04, 0), 3.0, _POWER)
		&"sale":
			if has_space:
				_burst(&"sale", _space_top(at), _DUST, 3.4)
		&"out":
			if has_piece:
				_burst(&"out", _pieces[who].position, _ASH, 4.2)
		&"over":
			if has_piece and not game.player(who)["out"]:
				_note(&"win")
				Motion.pop(_pieces[who], false, 0.5)
				for index in _CONFETTI.size():
					var above := _chest(who) + Vector3(0.45 * (index - 1), 0.9, 0.0)
					_burst(&"confetti", above, _CONFETTI[index], 3.6)


## Raises dust under a piece that has just come down at the end of its move.
func show_landing(player_index: int) -> void:
	if _still or not is_inside_tree() or player_index < 0 or player_index >= _pieces.size():
		return
	_burst(&"land", _pieces[player_index].position, _DUST, 2.0)


## How many times a kind of moment has been shown since the board was built.
func shown(kind: StringName) -> int:
	return _shown_moments.count(kind)


## Shows the dice with these faces up, at rest.
func show_dice(faces: Array[int]) -> void:
	if _dice_tween != null:
		_dice_tween.kill()
		_dice_tween = null
	for index in _dice.size():
		var die := _dice[index]
		die.visible = index < faces.size() and faces[index] >= 1 and faces[index] <= 6
		if die.visible:
			die.position = _die_rest(index)
			die.basis = die_basis(faces[index], index)


## Tumbles the dice so they come to rest with these faces up, and returns how
## long that takes in seconds. Dice the models cannot show are left out.
func roll_dice(faces: Array[int]) -> float:
	show_dice(faces)
	if _still or not is_inside_tree() or _dice.is_empty() or faces.is_empty():
		return 0.0
	_dice_tween = create_tween()
	_dice_tween.set_parallel(true)
	for index in mini(_dice.size(), faces.size()):
		if not _dice[index].visible:
			continue
		var landed := die_basis(faces[index], index)
		# Each die spins about its own slanted axis, so they do not move alike.
		var axis := Vector3(1.0, 0.35 + 0.4 * index, 0.6 - 0.5 * index).normalized()
		_dice_tween.tween_method(
			_tumble.bind(_dice[index], landed, axis, _die_rest(index)), 0.0, 1.0, _ROLL_SECONDS
		)
	return _ROLL_SECONDS


## The space under a point on the ground, or BoardGame.NO_ONE.
func space_at(ground: Vector3) -> int:
	var best := BoardGame.NO_ONE
	var nearest := CELL * 0.75
	for index in _count:
		var distance := _centres[index].distance_to(Vector2(ground.x, ground.z))
		if distance < nearest:
			nearest = distance
			best = index
	return best


## Marks one space as selected, or none with BoardGame.NO_ONE.
func select(index: int) -> void:
	if _selection == null:
		return
	_selection.visible = index >= 0 and index < _count
	if _selection.visible:
		_selection.position = Vector3(_centres[index].x, _TILE_HEIGHT + 0.02, _centres[index].y)


## The point just above a player's piece, for floating text.
func piece_top(player_index: int) -> Vector3:
	if player_index < 0 or player_index >= _pieces.size():
		return Vector3.ZERO
	return _pieces[player_index].position + Vector3(0.0, 0.8, 0.0)


## The rectangle on the ground that the board covers.
func bounds() -> Rect2:
	var size := BoardLayout.extent(_count, CELL)
	return Rect2(-size * 0.5, size)


## The ground height of the top of the spaces.
func surface_height() -> float:
	return _TILE_HEIGHT


## Stops pieces hopping, dice tumbling and buildings dropping in, for reduced
## motion.
func set_still(still: bool) -> void:
	_still = still


## The colour a player is shown in: their hero's.
static func player_color(game: BoardGame, player_index: int) -> Color:
	var player := game.player(player_index)
	if player.is_empty():
		return Color.WHITE
	return game.definitions.hero(player["hero"]).get("color", Color.WHITE)


func _player_color(game: BoardGame, player_index: int) -> Color:
	return BoardView.player_color(game, player_index)


func _add_table() -> void:
	var size := BoardLayout.extent(_count, CELL)
	_add_box(
		Vector3(size.x + 0.5, 0.3, size.y + 0.5),
		Vector3(0.0, -0.15, 0.0),
		LookMaterials.flat(_TABLE)
	)
	var inner := BoardLayout.inside(_count, CELL)
	if inner.x <= 0.0 or inner.y <= 0.0:
		return
	var lawn := Vector3(inner.x - _GAP, _TILE_HEIGHT * 0.6, inner.y - _GAP)
	_add_box(lawn, Vector3(0.0, lawn.y * 0.5, 0.0), LookMaterials.flat(_LAWN))
	# A tree toward each corner of the lawn, leaving the middle for the dice.
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var tree := _model("tree")
		if tree == null:
			break
		var spot := corner * (inner * 0.5 - Vector2(0.7, 0.7))
		tree.position = Vector3(spot.x, lawn.y, spot.y)
		tree.rotation.y = TAU * TerrainMesh.jitter(roundi(corner.x) + 3, roundi(corner.y) + 7)
		tree.scale = Vector3.ONE * 1.5
		add_child(tree)


func _add_space(game: BoardGame, index: int) -> void:
	var space := game.space(index)
	var centre := _centres[index]
	var out := _outward[index]
	var kind: String = space["kind"]
	var top := _TILE_HEIGHT
	var turn := atan2(out.x, out.y)
	var tile := _add_box(
		Vector3(CELL - _GAP, top, CELL - _GAP),
		Vector3(centre.x, top * 0.5, centre.y),
		LookMaterials.flat(_SPACE_COLORS.get(kind, _PLAIN))
	)
	tile.rotation.y = turn
	var inner := centre - out * (CELL * 0.5 - _GAP * 0.5 - _BAND_DEPTH * 0.5)

	var holder := Node3D.new()
	holder.position = Vector3(inner.x, top, inner.y)
	holder.rotation.y = turn
	holder.scale = Vector3.ONE * _BUILDING_SCALE
	add_child(holder)
	_holders.append(holder)

	if kind != "property":
		var marker := _model("space_%s" % kind)
		if marker != null:
			holder.add_child(marker)
		if kind == "tax":
			_add_label("-%d" % space["amount"], centre + out * 0.34, top)
		return
	# The district's colour runs along the inner edge, under the building.
	var district := game.definitions.district(space["district"])
	var band := _add_box(
		Vector3(CELL - _GAP, 0.03, _BAND_DEPTH),
		Vector3(inner.x, top + 0.015, inner.y),
		LookMaterials.flat(district.get("color", Color.WHITE))
	)
	band.rotation.y = turn
	_add_label(str(space["price"]), centre + out * 0.34, top)


func _add_pieces(game: BoardGame) -> void:
	_shown.resize(game.player_count())
	for index in game.player_count():
		var player := game.player(index)
		var piece := _model("piece_%s" % player["hero"])
		if piece == null:
			piece = _model("piece")
		if piece == null:
			piece = Node3D.new()
		piece.scale = Vector3.ONE * _PIECE_SCALE
		LookModels.repaint(piece, _player_color(game, index))
		add_child(piece)
		_pieces.append(piece)

		# A bright disc under the piece whose turn it is.
		var marker := MeshInstance3D.new()
		var disc := CylinderMesh.new()
		disc.top_radius = 0.19
		disc.bottom_radius = 0.19
		disc.height = 0.02
		disc.radial_segments = 20
		disc.rings = 1
		marker.mesh = disc
		marker.material_override = LookMaterials.unshaded(Color.WHITE)
		marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		marker.position.y = 0.012
		marker.visible = false
		piece.add_child(marker)
		_markers.append(marker)
		place_piece(index, player["position"])


func _add_dice(game: BoardGame) -> void:
	if game.definitions.die_sides != 6:
		return
	for index in mini(game.definitions.dice, 3):
		var die := _model("die")
		if die == null:
			return
		die.visible = false
		add_child(die)
		_dice.append(die)


func _add_box(size: Vector3, at: Vector3, material: Material) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = size
	var instance := MeshInstance3D.new()
	instance.mesh = box
	instance.material_override = material
	instance.position = at
	add_child(instance)
	return instance


## Text lying on a space, read from the camera's starting side.
func _add_label(text: String, at: Vector2, height: float) -> void:
	var label := Label3D.new()
	label.text = text
	label.font = UiTheme.font(UiTheme.TITLE_WEIGHT)
	label.font_size = 64
	label.pixel_size = 0.0032
	label.modulate = _INK
	label.outline_size = 0
	label.shaded = false
	label.rotation.x = -PI * 0.5
	label.position = Vector3(at.x, height + 0.012, at.y)
	add_child(label)


func _model(model_name: String) -> Node3D:
	return LookModels.instantiate(MODEL_PATH % model_name)


## Where a seat's piece stands on a space.
func _standing(space_index: int, player_index: int) -> Vector3:
	var index := clampi(space_index, 0, _count - 1)
	var slot := _SLOTS[player_index % _SLOTS.size()]
	var spot := _centres[index] + _outward[index] * 0.05 + slot
	return Vector3(spot.x, _TILE_HEIGHT, spot.y)


func _stop_move(player_index: int) -> void:
	var tween: Tween = _moves.get(player_index)
	if tween != null:
		tween.kill()
	_moves.erase(player_index)


func _move_done(player_index: int, tween: Tween) -> void:
	if _moves.get(player_index) == tween:
		_moves.erase(player_index)


func _note(kind: StringName) -> void:
	_shown_moments.note(kind)


## One burst of particles, which removes itself.
func _burst(kind: StringName, at: Vector3, color: Color, size: float) -> void:
	_note(kind)
	var puff := LookEffects.burst(color, size / LookEffects.BURST_SPREAD, 2.3)
	puff.position = at + Vector3(0.0, 0.08, 0.0)
	add_child(puff)
	puff.emitting = true


## Coins that fly one after another from one point to another in an arc.
func _pay(from: Vector3, to: Vector3) -> void:
	_note(&"coins")
	var disc := CylinderMesh.new()
	disc.top_radius = 0.13
	disc.bottom_radius = 0.13
	disc.height = 0.05
	disc.radial_segments = 10
	disc.rings = 1
	var flight := create_tween()
	flight.set_parallel(true)
	for index in _COINS_IN_A_PAYMENT:
		var coin := MeshInstance3D.new()
		coin.mesh = disc
		coin.material_override = LookMaterials.unshaded(_GOLD)
		coin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		coin.position = from
		coin.visible = false
		add_child(coin)
		var wait := _COIN_GAP_SECONDS * index
		flight.tween_method(_fly.bind(coin, from, to), 0.0, 1.0, _COIN_SECONDS).set_delay(wait)
		flight.tween_callback(coin.queue_free).set_delay(wait + _COIN_SECONDS)


func _fly(progress: float, coin: Node3D, from: Vector3, to: Vector3) -> void:
	if not is_instance_valid(coin):
		return
	coin.visible = true
	coin.position = from.lerp(to, progress) + Vector3(0.0, sin(progress * PI) * _COIN_ARC, 0.0)
	coin.rotation.x = progress * TAU * 2.0


## A shape that swells from nothing round a point and is gone.
func _swell(kind: StringName, shape: Mesh, at: Vector3, size: float, color: Color) -> void:
	_note(kind)
	var instance := MeshInstance3D.new()
	instance.mesh = shape
	instance.material_override = LookMaterials.translucent(color)
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.position = at
	instance.scale = Vector3.ONE * 0.2
	add_child(instance)
	var tween := instance.create_tween()
	tween.tween_property(instance, "scale", Vector3.ONE * size, 0.3).set_ease(Tween.EASE_OUT)
	tween.tween_interval(0.25)
	tween.tween_property(instance, "scale", Vector3.ONE * 0.01, 0.15)
	tween.tween_callback(instance.queue_free)


func _dome() -> Mesh:
	var dome := SphereMesh.new()
	dome.radius = 0.4
	dome.height = 0.4
	dome.is_hemisphere = true
	dome.radial_segments = 12
	dome.rings = 5
	return dome


func _hoop() -> Mesh:
	var hoop := TorusMesh.new()
	hoop.inner_radius = 0.2
	hoop.outer_radius = 0.26
	hoop.rings = 20
	hoop.ring_segments = 6
	return hoop


## The middle of a space, on its surface.
func _space_top(index: int) -> Vector3:
	return Vector3(_centres[index].x, _TILE_HEIGHT, _centres[index].y)


## Where money comes from and goes to on a piece.
func _chest(player_index: int) -> Vector3:
	return _pieces[player_index].position + Vector3(0.0, 0.45, 0.0)


## Where the bank's money is: above the middle of the board.
func _bank() -> Vector3:
	return Vector3(0.0, 0.6, -0.6)


func _hop(progress: float, piece: Node3D, from: Vector3, to: Vector3) -> void:
	if not is_instance_valid(piece):
		return
	piece.position = from.lerp(to, progress) + Vector3(0.0, sin(progress * PI) * _HOP_HEIGHT, 0.0)


func _tumble(progress: float, die: Node3D, landed: Basis, axis: Vector3, rest: Vector3) -> void:
	if not is_instance_valid(die):
		return
	var eased := 1.0 - pow(1.0 - progress, 2.0)
	die.basis = Basis(axis, (1.0 - eased) * TAU * 2.0) * landed
	# Two bounces, the second lower.
	var bounce := absf(sin(progress * TAU)) * (1.0 - progress) * 1.1
	die.position = rest + Vector3(0.0, bounce, 0.0)


func _die_rest(index: int) -> Vector3:
	var spread := 0.5
	var first := -spread * (_dice.size() - 1) * 0.5
	return Vector3(first + spread * index, _TILE_HEIGHT * 0.6 + _DIE_SIZE * 0.5, 0.1 * index)


## The turn that brings a face of the die model upward, with a little twist so
## the dice do not sit square to each other. The model has 1 up, 6 down, 2
## and 5 along x, 3 away from the camera and 4 toward it.
static func die_basis(face: int, index: int) -> Basis:
	var up := Basis.IDENTITY
	match face:
		2:
			up = Basis(Vector3.BACK, PI * 0.5)
		3:
			up = Basis(Vector3.RIGHT, PI * 0.5)
		4:
			up = Basis(Vector3.RIGHT, -PI * 0.5)
		5:
			up = Basis(Vector3.BACK, -PI * 0.5)
		6:
			up = Basis(Vector3.RIGHT, PI)
	return Basis(Vector3.UP, 0.35 - 0.6 * index) * up
