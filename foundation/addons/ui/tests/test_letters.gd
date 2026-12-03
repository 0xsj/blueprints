extends TestCase
## The typeface, what stands in for it, and whether the project's
## translations can be drawn.


func test_the_typeface_has_western_letters_and_the_signs_the_games_use() -> void:
	check_eq(UiTheme.lacks("The quick brown fox, 0123456789!"), "")
	check_eq(UiTheme.lacks("¿Qué tal? ¡Añádelo! Über façade, crème brûlée"), "")
	check_eq(UiTheme.lacks("·  ×  −  …  +  %"), "")


func test_letters_beyond_western_europe_need_another_font() -> void:
	check_eq(UiTheme.lacks("Zażółć"), "żć", "Polish is not all there")
	check_eq(UiTheme.lacks("Русский"), "Руский")
	# Any font will do to show that one given is used; the engine has one.
	var other: Array[Font] = [ThemeDB.fallback_font]
	check_eq(UiTheme.lacks("Zażółć gęślą. Příliš. Ελληνικά. Русский.", other), "")
	check_eq(UiTheme.lacks("日本", other), "日本", "and it is asked, not assumed")


func test_a_project_without_fonts_of_its_own_has_no_fallbacks() -> void:
	if DirAccess.dir_exists_absolute(UiTheme.GAME_FONTS):
		check(UiTheme.fallbacks().size() >= 1, "fonts in res://fonts are used")
	else:
		check_eq(UiTheme.fallbacks().size(), 0)
		check_eq(UiTheme.font().fallbacks.size(), 0, "so no line of text grows taller")


func test_letters_nothing_can_draw_are_named_once_each() -> void:
	check_eq(UiTheme.lacks("日本語 and 日本 → ok"), "日本語→")
	check_eq(UiTheme.lacks(" \n\t"), "", "spaces need no letter")


func test_fonts_are_found_in_a_directory_by_name() -> void:
	var found := UiTheme.fonts_in("res://addons/ui/fonts")
	check_eq(found.size(), 1, "the typeface, once, whatever else lies beside it")
	check_eq(UiTheme.fonts_in("res://no/such/place").size(), 0)


func test_every_translation_in_the_project_can_be_drawn() -> void:
	var directories: Array[String] = ["res://locale"]
	for addon in DirAccess.get_directories_at("res://addons"):
		directories.append("res://addons/%s/locale" % addon)
	var files := 0
	for directory in directories:
		if not DirAccess.dir_exists_absolute(directory):
			continue
		for file in DirAccess.get_files_at(directory):
			if file.get_extension() != "po":
				continue
			files += 1
			var translation := load("%s/%s" % [directory, file]) as Translation
			var text := ""
			for message in translation.get_message_list():
				text += message + String(translation.get_message(message))
			var missing := UiTheme.lacks(text)
			check_eq(missing, "", "%s/%s uses letters no font here has" % [directory, file])
	check(files >= 1, "translations were found to check")


func test_an_arrow_points_the_way_it_is_turned() -> void:
	var right := UiArrow.outline(40.0, 0.0)
	var up := UiArrow.outline(40.0, 90.0)
	var tip_right := right[3]
	var tip_up := up[3]
	check(tip_right.x > 35.0 and absf(tip_right.y - 20.0) < 0.01, str(tip_right))
	check(tip_up.y < 5.0 and absf(tip_up.x - 20.0) < 0.01, "up is towards the top: %s" % tip_up)
	for point in up:
		check(Rect2(0, 0, 40, 40).grow(0.01).has_point(point), "it stays in its square")
	var arrow := UiArrow.create(32.0)
	check_eq(arrow.custom_minimum_size, Vector2(32, 32))
	arrow.degrees = 120.0
	check_eq(arrow.degrees, 120.0)
	arrow.free()
