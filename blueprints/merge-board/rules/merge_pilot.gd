class_name MergePilot
extends RefCounted
## Plays a game by a plain plan, for tests, captures and `make balance`:
## it hands over any order it can, merges any two things alike, takes a
## new thing from a crate while there is energy and room, and sells the
## least thing on a board that is stuck. It waits when there is nothing
## to do. It is no expert; it shows a game goes on, and how fast.

## Seconds it lets go by each time it has nothing to do.
const WAIT := 30.0


## Plays [param game] for this many seconds of its time.
func play(game: MergeGame, seconds: float) -> void:
	var gone := 0.0
	for action in 200000:
		if gone >= seconds:
			return
		if not act(game):
			game.pass_time(WAIT)
			gone += WAIT


## Does one thing, if there is one to do. Returns false when there is
## nothing to do but wait.
func act(game: MergeGame) -> bool:
	for index in game.orders.size():
		if game.can_deliver(index):
			return game.deliver(index).is_ok()
	var pair := find_merge(game)
	if not pair.is_empty():
		return game.move(pair[0], pair[1]).is_ok()
	if game.free_cells() > 0 and game.energy >= game.content.spawn_cost:
		return game.spawn(_wanted_chain(game)).is_ok()
	if game.free_cells() == 0:
		return game.sell(_least(game)).is_ok()
	if game.buy_energy().is_ok():
		return true
	return false


## Two squares whose things would merge, lowest tier first; empty when
## there are none worth merging. Things are not merged past the highest
## tier any order wants of their chain, and one of a kind an order wants
## is kept back.
func find_merge(game: MergeGame) -> Array[Vector2i]:
	var by_kind := {}
	for row in game.content.rows:
		for column in game.content.columns:
			var at := Vector2i(column, row)
			var item := game.item_at(at)
			if item.is_empty() or int(item["tier"]) >= _highest_wanted(game, item["chain"]):
				continue
			var key := "%s:%d" % [item["chain"], item["tier"]]
			if not by_kind.has(key):
				by_kind[key] = []
			(by_kind[key] as Array).append(at)
	var best: Array[Vector2i] = []
	var best_tier := 1 << 20
	for key: String in by_kind:
		var squares: Array = by_kind[key]
		var item := game.item_at(squares[0])
		var spare := squares.size() - (1 if _is_wanted(game, item) else 0)
		if spare >= 2 and int(item["tier"]) < best_tier:
			best_tier = item["tier"]
			best = [squares[0], squares[1]]
	return best


func _is_wanted(game: MergeGame, item: Dictionary) -> bool:
	for order in game.orders:
		for wanted: Dictionary in order["wants"]:
			if wanted["chain"] == item["chain"] and wanted["tier"] == item["tier"]:
				return true
	return false


## The highest tier of a chain that any open order wants, 0 for none.
func _highest_wanted(game: MergeGame, chain_id: StringName) -> int:
	var highest := 0
	for order in game.orders:
		for wanted: Dictionary in order["wants"]:
			if wanted["chain"] == chain_id:
				highest = maxi(highest, wanted["tier"])
	return highest


## The chain to take from: that of the first thing an order wants and
## the board has not got, else the first open.
func _wanted_chain(game: MergeGame) -> StringName:
	for order in game.orders:
		for wanted: Dictionary in order["wants"]:
			if not _on_board(game, wanted):
				return wanted["chain"]
	for id in game.content.chain_ids:
		if game.is_open(id):
			return id
	return game.content.chain_ids[0]


func _on_board(game: MergeGame, wanted: Dictionary) -> bool:
	for cell in game.cells:
		if (
			not cell.is_empty()
			and cell["chain"] == wanted["chain"]
			and cell["tier"] == wanted["tier"]
		):
			return true
	return false


## The square to clear on a board that is stuck: something no order
## wants and that is past merging towards one, else the thing worth
## least.
func _least(game: MergeGame) -> Vector2i:
	var best := Vector2i.ZERO
	var least := 1 << 30
	for row in game.content.rows:
		for column in game.content.columns:
			var at := Vector2i(column, row)
			var item := game.item_at(at)
			if item.is_empty():
				continue
			var value: int = item["tier"]
			if (
				int(item["tier"]) >= _highest_wanted(game, item["chain"])
				and not _is_wanted(game, item)
			):
				value -= 100
			if value < least:
				least = value
				best = at
	return best
