extends TestCase


func test_no_cutout_means_no_insets() -> void:
	var window := Vector2(1080, 2400)
	var result := SafeArea.insets(window, Rect2(Vector2.ZERO, window), Vector2(720, 1600))
	check_eq(result, {"left": 0.0, "top": 0.0, "right": 0.0, "bottom": 0.0})


# Vector2 holds 32-bit floats, so results are compared to four decimal places.
func test_insets_are_scaled_to_the_viewport() -> void:
	# A 1080 x 2400 screen with 150 px taken at the top and 60 at the bottom,
	# laid out as 720 x 1600: one viewport unit is 1.5 pixels.
	var result := SafeArea.insets(
		Vector2(1080, 2400), Rect2(0, 150, 1080, 2190), Vector2(720, 1600)
	)
	check_near(result["top"], 100.0, 1e-4)
	check_near(result["bottom"], 40.0, 1e-4)
	check_near(result["left"], 0.0, 1e-4)
	check_near(result["right"], 0.0, 1e-4)


func test_side_cutouts_in_landscape() -> void:
	var result := SafeArea.insets(
		Vector2(2400, 1080), Rect2(120, 0, 2200, 1080), Vector2(1600, 720)
	)
	check_near(result["left"], 80.0, 1e-4)
	check_near(result["right"], (2400.0 - 2320.0) / 1.5, 1e-4)


func test_insets_are_never_negative() -> void:
	# A safe rectangle reported larger than the window must not pull content
	# off the screen.
	var result := SafeArea.insets(
		Vector2(1000, 2000), Rect2(-50, -50, 1200, 2200), Vector2(500, 1000)
	)
	check_eq(result, {"left": 0.0, "top": 0.0, "right": 0.0, "bottom": 0.0})


func test_a_followed_container_is_forgotten_once_it_is_gone() -> void:
	var holder := Control.new()
	SceneHarness.add(holder)
	var container := MarginContainer.new()
	holder.add_child(container)
	var viewport := container.get_viewport()
	var before := viewport.size_changed.get_connections().size()
	SafeArea.follow(container, 8)
	check_eq(viewport.size_changed.get_connections().size(), before + 1)
	container.free()
	check_eq(viewport.size_changed.get_connections().size(), before, "nothing is left listening")
	SceneHarness.close(holder)


func test_unusable_input_gives_zeros() -> void:
	var zeros := {"left": 0.0, "top": 0.0, "right": 0.0, "bottom": 0.0}
	check_eq(SafeArea.insets(Vector2.ZERO, Rect2(0, 0, 10, 10), Vector2(10, 10)), zeros)
	check_eq(SafeArea.insets(Vector2(NAN, 10), Rect2(0, 0, 10, 10), Vector2(10, 10)), zeros)
	check_eq(SafeArea.insets(Vector2(10, 10), Rect2(0, INF, 10, 10), Vector2(10, 10)), zeros)


func test_theme_styles_every_button_state() -> void:
	var theme := UiTheme.build()
	check_eq(theme.default_font_size, UiTheme.FONT_SIZE)
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		check(theme.has_stylebox(state, "Button"), "button %s" % state)
	check(theme.has_stylebox("panel", "PanelContainer"), "panel")
	check(theme.has_stylebox("fill", "ProgressBar"), "progress fill")
	check_eq(theme.get_color("font_color", "Label"), UiTheme.INK)
	check_eq(
		UiTheme.build(2).default_font_size, 8, "a tiny font size is raised to a readable floor"
	)


func test_buttons_are_tall_enough_to_tap() -> void:
	var control := UiTheme.button("Play", 300)
	check_eq(control.text, "Play")
	check_eq(control.custom_minimum_size, Vector2(300, UiTheme.TOUCH_HEIGHT))
	control.free()


func test_outlined_text_lets_touches_through() -> void:
	var label := UiParts.outlined_label(20)
	check_eq(label.get_theme_font_size("font_size"), 20)
	check_eq(label.get_theme_color("font_color"), Color.WHITE)
	check(label.get_theme_constant("outline_size") > 0)
	check_eq(label.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	var plain := UiParts.outlined_label()
	check_eq(plain.get_theme_font_size("font_size"), UiTheme.SMALL_FONT_SIZE)
	label.free()
	plain.free()


func test_small_print_and_meters() -> void:
	var label := UiParts.small_label("Crews 2 of 3")
	check_eq(label.text, "Crews 2 of 3")
	check_eq(label.get_theme_font_size("font_size"), UiTheme.SMALL_FONT_SIZE)
	var bar := UiParts.meter(16)
	check(not bar.show_percentage)
	check_eq(bar.custom_minimum_size.y, 16.0)
	label.free()
	bar.free()


func test_floating_words_are_coloured_by_whether_they_are_good() -> void:
	var gain := UiParts.floating_label("+5", true)
	var loss := UiParts.floating_label("-5", false, 30)
	check_eq(gain.get_theme_color("font_outline_color"), UiTheme.GOOD)
	check_eq(loss.get_theme_color("font_outline_color"), UiTheme.BAD)
	check_eq(loss.get_theme_font_size("font_size"), 30)
	check(gain.theme != null, "it brings its own theme")
	UiParts.centre_on(gain, Vector2(100, 50))
	var size := gain.get_combined_minimum_size()
	check_near(gain.position.x + size.x * 0.5, 100.0, 1e-3)
	check_near(gain.position.y + size.y * 0.5, 50.0, 1e-3)
	gain.free()
	loss.free()


func test_a_sheet_opens_and_closes() -> void:
	var sheet := UiSheet.create(UiTheme.build(), 500, "Upgrades")
	var times := [0]
	sheet.closed.connect(func() -> void: times[0] += 1)
	check(not sheet.is_open(), "a new sheet is closed")
	check_eq(sheet.title(), "Upgrades")
	check_eq(sheet.content.custom_minimum_size.x, 500.0)
	sheet.open()
	check(sheet.is_open())
	sheet.close()
	sheet.close()
	check(not sheet.is_open())
	check_eq(times[0], 1, "closing a closed sheet says nothing")
	sheet.free()


func test_a_sheet_can_have_a_button_in_its_corner() -> void:
	var sheet := UiSheet.create(UiTheme.build(), 500, "Choose")
	var button := sheet.add_corner_button("II", "Pause")
	check_eq(button.text, "II")
	check_eq(button.tooltip_text, "Pause")
	check(button.custom_minimum_size.y < UiTheme.TOUCH_HEIGHT, "smaller than a button in the open")
	check(button.custom_minimum_size.y >= 64.0, "and still large enough for a thumb")
	var row := sheet.content.get_child(0) as HBoxContainer
	check(row != null, "it shares a row with the heading")
	if row != null:
		check_eq(row.get_child(row.get_child_count() - 1), button, "at the far end")
		var first := row.get_child(0) as Control
		check_eq(first.custom_minimum_size.x, button.custom_minimum_size.x, "which stays centred")
	check_eq(sheet.title(), "Choose")
	sheet.set_title("")
	check(button.is_visible_in_tree() or not sheet.visible, "an empty heading keeps the button")
	sheet.free()


func test_a_sheet_holds_a_list_and_a_way_out() -> void:
	var sheet := UiSheet.create(UiTheme.build(), 500)
	check_eq(sheet.title(), "")
	check(not sheet.content.get_child(0).visible, "no heading without a title")
	sheet.set_title("Goals")
	check(sheet.content.get_child(0).visible)
	var list := sheet.add_list(300)
	list.add_child(Label.new())
	check_eq(list.get_child_count(), 1)
	var scroll := list.get_parent() as ScrollContainer
	check(scroll != null and scroll.custom_minimum_size.y == 300.0, "the list scrolls")
	var button := sheet.add_close_button("Back")
	check_eq(button.text, "Back")
	sheet.open()
	button.pressed.emit()
	check(not sheet.is_open(), "the button closes it")
	sheet.free()


func test_a_callout_sits_above_its_target_when_there_is_room() -> void:
	var screen := Vector2(1280, 720)
	var size := Vector2(400, 100)
	var above := UiCoach.place(Vector2(640, 500), size, screen)
	check_near(above.x + size.x * 0.5, 640.0, 1e-3, "centred on the target")
	check(above.y + size.y < 500.0, "above it")
	var below := UiCoach.place(Vector2(640, 60), size, screen)
	check(below.y > 60.0, "below when there is no room above")


func test_a_callout_stays_on_the_screen() -> void:
	var screen := Vector2(1280, 720)
	var size := Vector2(400, 100)
	for target: Vector2 in [
		Vector2(0, 0), Vector2(1280, 720), Vector2(-500, 300), Vector2(9000, 9000)
	]:
		var at := UiCoach.place(target, size, screen)
		check(at.x >= 0.0 and at.y >= 0.0, "not off the top or left for %s" % target)
		check(at.x + size.x <= 1280.0 and at.y + size.y <= 720.0, "nor the bottom or right")


func test_the_coach_shows_one_tip_and_says_when_it_is_dismissed() -> void:
	var coach := UiCoach.new()
	var heard: Array[StringName] = []
	coach.dismissed.connect(func(id: StringName) -> void: heard.append(id))
	check_eq(coach.showing(), &"")
	coach.show_tip(&"pull", "Tap a pack.", Vector2(300, 300))
	check_eq(coach.showing(), &"pull")
	coach.show_tip(&"pull", "Tap a pack.", Vector2(320, 300))
	check_eq(coach.showing(), &"pull", "moving it keeps it")
	coach.show_tip(&"ability", "Use an ability.", Vector2(100, 600))
	check_eq(coach.showing(), &"ability", "a new tip replaces the old")
	coach._on_okay()
	check_eq(heard, [&"ability"] as Array[StringName])
	check_eq(coach.showing(), &"")
	coach.hide_tip()
	check_eq(heard.size(), 1, "hiding is not dismissing")
	check_eq(coach.mouse_filter, Control.MOUSE_FILTER_IGNORE, "the game can be touched through it")
	coach.free()
