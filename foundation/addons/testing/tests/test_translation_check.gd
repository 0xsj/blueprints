extends TestCase


func test_a_word_that_is_the_same_in_both_languages_is_left_over() -> void:
	var english: Array[String] = ["Score 4", "Build", "12", "II"]
	var spanish: Array[String] = ["Puntos 4", "Build", "12", "II"]
	var names: Array[String] = ["II"]
	check_eq(TranslationCheck.untranslated(english, spanish, names), ["Build"] as Array[String])
	check(TranslationCheck.untranslated(english, english, ["Score 4", "Build", "II"]).is_empty())


func test_a_label_of_several_lines_is_judged_line_by_line() -> void:
	var english: Array[String] = ["You were away for 2 h.\nVisitors paid 9 coins."]
	var half: Array[String] = ["Has estado fuera 2 h.\nVisitors paid 9 coins."]
	check_eq(
		TranslationCheck.untranslated(english, half),
		["Visitors paid 9 coins."] as Array[String],
		"one translated line does not hide another"
	)
	var whole: Array[String] = ["Has estado fuera 2 h.\nLos visitantes han pagado 9 monedas."]
	check(TranslationCheck.untranslated(english, whole).is_empty())
	var reflowed: Array[String] = ["Has estado fuera 2 h. Han pagado 9."]
	check(TranslationCheck.untranslated(english, reflowed).is_empty(), "a different shape differs")


func test_numbers_and_signs_are_not_words() -> void:
	var shown: Array[String] = ["×3", "12 / 40", "+5", "→"]
	check(TranslationCheck.untranslated(shown, shown).is_empty())


func test_a_walk_of_a_different_length_is_reported() -> void:
	var left := TranslationCheck.untranslated(["a", "b"] as Array[String], ["a"] as Array[String])
	check_eq(left.size(), 1)
	check(left[0].contains("2") and left[0].contains("1"))


func test_stale_and_broken_translations_are_found() -> void:
	var translation := Translation.new()
	translation.add_message("Score %d", "Puntos %d")
	translation.add_message("Gone", "Ido")
	translation.add_message("Lost %d of %s", "Perdido %s")
	translation.add_message("Empty", "")
	var source := 'label.text = tr("Score %d")\nvar x := "lost %d of %s"\nvar y := "Empty"'
	check_eq(TranslationCheck.unused(translation, source), ["Gone"] as Array[String])
	var bad := TranslationCheck.broken(translation)
	bad.sort()
	check_eq(bad, ["Empty", "Lost %d of %s"] as Array[String])


func test_stretching_lengthens_and_keeps_placeholders() -> void:
	check_eq(TranslationCheck.stretched("Feed", 1.5), "Feedee")
	check_eq(TranslationCheck.stretched("12  ·  →"), "12  ·  →", "nothing without letters grows")
	var long := TranslationCheck.stretched("Cleared in %s with %d deaths.")
	check(long.begins_with("Cleared in %s with %d deaths. und"), long)
	check(long.length() >= 40 and not long.ends_with(" "), long)
	var two := TranslationCheck.stretched("Start\nNow").split("\n")
	check_eq(two.size(), 2, "each line grows on its own")
	check(two[0].begins_with("Start") and two[0].length() == 7, two[0])


func test_the_long_language_can_be_shown_and_taken_away() -> void:
	var before := TranslationServer.get_locale()
	var long := TranslationCheck.show_long()
	check_eq(TranslationServer.get_locale(), TranslationCheck.LONG_LOCALE)
	check_eq(long.locale, TranslationCheck.LONG_LOCALE)
	for message in long.get_message_list():
		check(String(long.get_message(message)).length() >= message.length(), message)
	check_eq(TranslationCheck.broken(long), [] as Array[String], "no placeholder is lost")
	TranslationCheck.hide_long(long)
	check_eq(TranslationServer.get_locale(), "en")
	TranslationServer.set_locale(before)
