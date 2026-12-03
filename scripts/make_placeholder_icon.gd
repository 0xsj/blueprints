extends SceneTree
# Draws a placeholder app icon for a blueprint.

const SIZE := 1024


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or not (args[0] in ["island", "fire", "board", "fish", "sword"]):
		printerr(
			"usage: godot --headless -s scripts/make_placeholder_icon.gd -- island|fire|board|fish|sword OUT.png"
		)
		quit(2)
		return
	var image := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	match args[0]:
		"island":
			_island(image)
		"fire":
			_fire(image)
		"fish":
			_fish(image)
		"sword":
			_sword(image)
		_:
			_board(image)
	image.save_png(args[1])
	quit()


## An island with one cottage on a blue sea.
func _island(image: Image) -> void:
	image.fill(Color("#5fb4dc"))
	var centre := Vector2(512, 560)
	for y in SIZE:
		for x in SIZE:
			var offset := Vector2(x, y) - centre
			# A squashed ellipse reads as a disc seen from above at an angle.
			var reach := Vector2(offset.x / 400.0, offset.y / 250.0).length()
			if reach < 1.0:
				image.set_pixel(x, y, Color("#e8d6a0"))
			if reach < 0.86:
				image.set_pixel(x, y, Color("#86c06c"))
	image.fill_rect(Rect2i(412, 430, 200, 130), Color("#f2e8d5"))
	_triangle(image, Vector2i(512, 310), 130, 120, Color("#c8553d"))
	image.fill_rect(Rect2i(488, 480, 48, 80), Color("#8a6a4a"))
	for tree: Vector2i in [Vector2i(250, 370), Vector2i(760, 350)]:
		_triangle(image, tree, 60, 150, Color("#3f7d4e"))


## A flame on a green hexagon against a warm sky.
func _fire(image: Image) -> void:
	image.fill(Color("#f6d2a6"))
	var centre := Vector2(512, 600)
	for y in SIZE:
		for x in SIZE:
			var offset := (Vector2(x, y) - centre).abs() / Vector2(380.0, 250.0)
			# A hexagon seen at an angle: flat top and bottom, pointed sides.
			if offset.y < 1.0 and offset.x + offset.y * 0.5 < 1.0:
				image.set_pixel(x, y, Color("#5d9c4b"))
	_triangle(image, Vector2i(512, 180), 170, 420, Color("#f0652a"))
	_triangle(image, Vector2i(512, 330), 95, 270, Color("#ffd15c"))


## A die showing five on a ring of coloured board spaces.
func _board(image: Image) -> void:
	image.fill(Color("#8fbf6a"))
	var bands: Array[Color] = [
		Color("#5fa8d3"), Color("#c8553d"), Color("#e0b84c"), Color("#9a6fb0"), Color("#f2e8d5")
	]
	var cell := 176
	var first := (SIZE - cell * 5) / 2
	for row in 5:
		for column in 5:
			if row > 0 and row < 4 and column > 0 and column < 4:
				continue
			var at := Vector2i(first + column * cell, first + row * cell)
			image.fill_rect(Rect2i(at + Vector2i(8, 8), Vector2i(cell - 16, cell - 16)), bands[4])
			var band := bands[(row * 3 + column) % 4]
			image.fill_rect(Rect2i(at + Vector2i(8, 8), Vector2i(cell - 16, 44)), band)
	image.fill_rect(Rect2i(352, 352, 320, 320), Color("#2f3a44"))
	image.fill_rect(Rect2i(364, 364, 296, 296), Color("#f7f1e3"))
	for pip: Vector2i in [
		Vector2i(-1, -1), Vector2i(1, -1), Vector2i(0, 0), Vector2i(-1, 1), Vector2i(1, 1)
	]:
		var centre := Vector2i(512, 512) + pip * 84
		image.fill_rect(Rect2i(centre - Vector2i(28, 28), Vector2i(56, 56)), Color("#2f3a44"))


## An orange fish with white bands in blue water, with bubbles.
func _fish(image: Image) -> void:
	image.fill(Color("#2f8fa8"))
	image.fill_rect(Rect2i(0, 860, SIZE, 164), Color("#ead9ab"))
	var centre := Vector2(470, 500)
	for y in SIZE:
		for x in SIZE:
			var offset := Vector2(x, y) - centre
			if Vector2(offset.x / 300.0, offset.y / 190.0).length() < 1.0:
				var band := absf(offset.x + 60.0) < 36.0 or absf(offset.x - 150.0) < 30.0
				image.set_pixel(x, y, Color("#f7f4ec") if band else Color("#f26b3a"))
	# The tail, widening to the right.
	for row in 360:
		var reach := int(240.0 * (1.0 - absf(row - 180.0) / 180.0))
		image.fill_rect(Rect2i(950 - reach, 320 + row, reach, 1), Color("#f26b3a"))
	image.fill_rect(Rect2i(250, 440, 44, 44), Color("#20262c"))
	for bubble: Vector3i in [Vector3i(150, 250, 34), Vector3i(230, 150, 24), Vector3i(120, 110, 16)]:
		for y in range(-bubble.z, bubble.z):
			for x in range(-bubble.z, bubble.z):
				if Vector2(x, y).length() < bubble.z:
					image.set_pixel(bubble.x + x, bubble.y + y, Color("#d8f0f7"))


## A sword standing in a stone doorway lit from within.
func _sword(image: Image) -> void:
	image.fill(Color("#2c333c"))
	image.fill_rect(Rect2i(232, 200, 560, 824), Color("#f0a03a"))
	for y in range(0, 280):
		for x in range(232, 792):
			# The arch: outside a half circle the wall shows again.
			if Vector2(x - 512, y - 480).length() > 280.0:
				image.set_pixel(x, y + 200, Color("#2c333c"))
	image.fill_rect(Rect2i(482, 260, 60, 480), Color("#e9eef2"))
	_triangle(image, Vector2i(512, 200), 30, 60, Color("#e9eef2"))
	image.fill_rect(Rect2i(392, 740, 240, 44), Color("#20262c"))
	image.fill_rect(Rect2i(488, 784, 48, 130), Color("#6b4f36"))
	image.fill_rect(Rect2i(470, 914, 84, 50), Color("#e0b84c"))


## A triangle with its tip at [param tip], spreading to [param half_width]
## either side over [param height] rows.
func _triangle(image: Image, tip: Vector2i, half_width: int, height: int, color: Color) -> void:
	for row in height:
		var half := int(float(half_width) * row / height)
		image.fill_rect(Rect2i(tip.x - half, tip.y + row, half * 2, 1), color)
