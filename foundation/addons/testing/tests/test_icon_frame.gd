extends TestCase
## The arithmetic of an app icon, and the checks on a finished one.


func _filled(side: int, color: Color) -> Image:
	var image := Image.create(side, side, false, Image.FORMAT_RGBA8)
	image.fill(color)
	return image


func _layer_with(subject: Rect2i) -> Image:
	var image := _filled(IconFrame.LAYER_SIDE, Color(0, 0, 0, 0))
	image.fill_rect(subject, Color.RED)
	return image


func test_a_backdrop_runs_from_one_colour_to_the_other_and_hides_nothing() -> void:
	var image := IconFrame.backdrop(64, Color.RED, Color.BLUE)
	check_eq(image.get_size(), Vector2i(64, 64))
	check_eq(image.detect_alpha(), Image.ALPHA_NONE, "nothing shows through")
	check(image.get_pixel(0, 0).r > image.get_pixel(0, 63).r, "red at the top")
	check(image.get_pixel(0, 63).b > image.get_pixel(0, 0).b, "blue at the bottom")
	check(
		image.get_pixel(32, 30).get_luminance() > image.get_pixel(0, 30).get_luminance(),
		"lighter in the middle than at the side"
	)


func test_a_camera_shows_a_box_at_the_share_asked() -> void:
	var box := AABB(Vector3(-1, -2, -1), Vector3(2, 4, 2))
	# Seen straight on, the box's far corner is the square root of 5 away.
	check_near(IconFrame.camera_size(box, Basis.IDENTITY, 1.0), 2.0 * sqrt(5.0), 0.001)
	check_near(IconFrame.camera_size(box, Basis.IDENTITY, 0.5), 4.0 * sqrt(5.0), 0.001)
	var flat := AABB(Vector3(-3, 0, 0), Vector3(6, 0, 0))
	check_near(IconFrame.camera_size(flat, Basis.IDENTITY, 1.0), 6.0, 0.001, "a thin thing")
	check(IconFrame.camera_size(AABB(), Basis.IDENTITY, 1.0) > 0.0, "nothing is not framed at 0")


func test_a_picture_is_reframed_by_what_was_drawn_in_it() -> void:
	var fitted := IconFrame.fit(Rect2i(100, 300, 200, 400), 1000, 0.8)
	check_eq(fitted["move"], Vector2(-300, 0), "towards the subject's middle")
	check_near(fitted["scale"], 0.5, 0.001, "four tenths of the side must become eight")
	var empty := IconFrame.fit(Rect2i(), 1000, 0.8)
	check_eq(empty["move"], Vector2.ZERO)
	check_near(empty["scale"], 1.0, 0.001, "an empty picture is left as it is")


func test_the_box_round_a_model_takes_in_every_mesh_where_it_stands() -> void:
	var model := Node3D.new()
	for at: Vector3 in [Vector3.ZERO, Vector3(4, 0, 0)]:
		var part := MeshInstance3D.new()
		part.mesh = BoxMesh.new()
		part.position = at
		model.add_child(part)
	var box := IconFrame.bounds_of(model)
	check_near(box.size.x, 5.0, 0.001)
	check_near(box.get_center().x, 2.0, 0.001)
	model.free()
	var bare := Node3D.new()
	check_eq(IconFrame.bounds_of(bare).size, Vector3.ZERO, "no mesh, no box")
	bare.free()


func test_an_icon_must_be_the_stores_size_and_solid() -> void:
	var good := _filled(IconFrame.ICON_SIDE, Color.RED)
	good.convert(Image.FORMAT_RGB8)
	check(IconFrame.icon_problems(good).is_empty(), str(IconFrame.icon_problems(good)))
	check(not IconFrame.icon_problems(_filled(512, Color.RED)).is_empty(), "too small")
	var holed := _filled(IconFrame.ICON_SIDE, Color.RED)
	holed.set_pixel(5, 5, Color(1, 0, 0, 0.5))
	check(str(IconFrame.icon_problems(holed)).contains("Apple"), "a see-through pixel")
	check(not IconFrame.icon_problems(null).is_empty(), "no picture at all")


func test_a_foreground_must_keep_to_the_middle_a_launcher_shows() -> void:
	var side := IconFrame.LAYER_SIDE
	var middle := _layer_with(Rect2i(side / 2 - 100, side / 2 - 100, 200, 200))
	var found := IconFrame.foreground_problems(middle)
	check(found.is_empty(), str(found))
	var wide := _layer_with(Rect2i(20, side / 2 - 50, side - 40, 100))
	check(str(IconFrame.foreground_problems(wide)).contains("middle"), "a subject too wide")
	var nothing := _layer_with(Rect2i())
	check(str(IconFrame.foreground_problems(nothing)).contains("empty"))
	check(not IconFrame.foreground_problems(_filled(100, Color.RED)).is_empty(), "wrong size")


func test_a_background_must_be_the_layer_size_and_solid() -> void:
	var good := IconFrame.backdrop(IconFrame.LAYER_SIDE, Color.RED, Color.BLUE)
	check(IconFrame.background_problems(good).is_empty())
	var clear := _filled(IconFrame.LAYER_SIDE, Color(1, 0, 0, 0.3))
	check(not IconFrame.background_problems(clear).is_empty(), "see-through")
	check(not IconFrame.background_problems(_filled(64, Color.RED)).is_empty(), "too small")


func test_the_single_colour_layer_is_the_subjects_outline_in_white() -> void:
	var side := IconFrame.LAYER_SIDE
	var foreground := _layer_with(Rect2i(side / 2 - 80, side / 2 - 80, 160, 160))
	foreground.fill_rect(Rect2i(side / 2, side / 2, 40, 40), Color.BLUE)
	var layer := IconFrame.monochrome(foreground)
	check_eq(layer.get_pixel(side / 2 - 40, side / 2 - 40), Color.WHITE, "red became white")
	check_eq(layer.get_pixel(side / 2 + 10, side / 2 + 10), Color.WHITE, "and so did blue")
	check_eq(layer.get_pixel(5, 5).a, 0.0, "what was clear stays clear")
	check(IconFrame.monochrome_problems(layer).is_empty(), "it passes its own check")
	var found := str(IconFrame.monochrome_problems(foreground))
	check(found.contains("more than one colour"), found)
	var wide := IconFrame.monochrome(_layer_with(Rect2i(10, 200, side - 20, 30)))
	check(str(IconFrame.monochrome_problems(wide)).contains("single-colour layer"))


func test_the_export_settings_name_every_layer() -> void:
	var lines := IconFrame.preset_lines()
	check_eq(lines.size(), 3)
	check(lines[2].contains("adaptive_monochrome_432x432") and lines[2].contains("icon_monochrome"))
	check(lines[0].contains("adaptive_foreground_432x432") and lines[0].contains("icon_foreground"))
	check(lines[1].contains("adaptive_background_432x432") and lines[1].contains("icon_background"))
