class_name BoardLayout
extends RefCounted
## Where the spaces of a loop sit on the table. An even number of spaces runs
## round the edge of a grid of square cells, as on a classic board; an odd
## number, which cannot close such a loop, sits on a circle. It holds no
## nodes, so it can be tested headlessly.


## The grid a loop of [param count] spaces runs round, in cells, or zero when
## the count is odd or too small.
static func grid_size(count: int) -> Vector2i:
	if count < 8 or count % 2 != 0:
		return Vector2i.ZERO
	var width := ceili((count + 4) / 4.0)
	return Vector2i(width, (count + 4) / 2 - width)


## The centre of each space on the ground (x and z), in play order, with the
## board centred on the origin. The first space is the corner nearest the
## camera's right, and play runs clockwise seen from above.
static func positions(count: int, cell: float) -> PackedVector2Array:
	var placed := PackedVector2Array()
	var grid := grid_size(count)
	if grid == Vector2i.ZERO:
		var radius := _circle_radius(count, cell)
		for index in maxi(count, 0):
			var angle := TAU * index / count
			# Start nearest the camera and run clockwise seen from above.
			placed.append(Vector2(sin(-angle), cos(angle)) * radius)
		return placed
	for spot in _cells(grid):
		placed.append(
			Vector2((spot.x - (grid.x - 1) * 0.5) * cell, (spot.y - (grid.y - 1) * 0.5) * cell)
		)
	return placed


## The direction from each space toward the outside of the board, snapped to
## one axis on a grid so that a corner faces one way, in play order.
static func outward(count: int) -> PackedVector2Array:
	var directions := PackedVector2Array()
	var grid := grid_size(count)
	if grid == Vector2i.ZERO:
		for point in positions(count, 1.0):
			directions.append(point.normalized() if point != Vector2.ZERO else Vector2.DOWN)
		return directions
	for spot in _cells(grid):
		if spot.y == grid.y - 1:
			directions.append(Vector2.DOWN)
		elif spot.y == 0:
			directions.append(Vector2.UP)
		elif spot.x == 0:
			directions.append(Vector2.LEFT)
		else:
			directions.append(Vector2.RIGHT)
	return directions


## The ground the whole board covers, centred on the origin.
static func extent(count: int, cell: float) -> Vector2:
	var grid := grid_size(count)
	if grid == Vector2i.ZERO:
		var across := (_circle_radius(count, cell) * 2.0 + cell) if count > 0 else 0.0
		return Vector2(across, across)
	return Vector2(grid) * cell


## The ground inside the loop, centred on the origin.
static func inside(count: int, cell: float) -> Vector2:
	var whole := extent(count, cell)
	return Vector2(maxf(whole.x - cell * 2.0, 0.0), maxf(whole.y - cell * 2.0, 0.0))


## The spaces a piece passes, in order, moving [param steps] from
## [param from]; negative steps go backwards. The starting space is not
## included and the last entry is where the piece stops.
static func path(count: int, from: int, steps: int) -> Array[int]:
	var passed: Array[int] = []
	if count <= 0:
		return passed
	var direction := 1 if steps >= 0 else -1
	for step in range(1, absi(steps) + 1):
		passed.append(posmod(from + direction * step, count))
	return passed


## The shorter way round from one space to another, as [method path] gives
## it. A tie goes forward.
static func shortest_path(count: int, from: int, to: int) -> Array[int]:
	if count <= 0:
		return []
	var ahead := posmod(to - from, count)
	return path(count, from, ahead if ahead * 2 <= count else ahead - count)


static func _circle_radius(count: int, cell: float) -> float:
	return maxf(count, 3) * cell / TAU


## The cells on the edge of a grid, from the near right corner, along the near
## row, up the left side, along the far row and back down the right side.
static func _cells(grid: Vector2i) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for x in range(grid.x - 1, -1, -1):
		cells.append(Vector2i(x, grid.y - 1))
	for y in range(grid.y - 2, -1, -1):
		cells.append(Vector2i(0, y))
	for x in range(1, grid.x):
		cells.append(Vector2i(x, 0))
	for y in range(1, grid.y - 1):
		cells.append(Vector2i(grid.x - 1, y))
	return cells
