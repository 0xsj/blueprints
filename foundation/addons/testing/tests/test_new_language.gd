extends TestCase
## The text a new language starts from.

const NewLanguage := preload("res://addons/testing/new_language.gd")
const SOURCE := """# Spanish for a game.
# A second line of comment.
msgid ""
msgstr ""
"Language: es\\n"
"Content-Type: text/plain; charset=UTF-8\\n"

# Shown on the first button.
msgid "Feed"
msgstr "Alimentar"

msgid "A long line "
"in two parts with %d"
msgstr "Una línea larga "
"en dos partes con %d"

msgid "Last"
msgstr "Último"
"""


func test_every_translation_is_taken_out_and_every_message_kept() -> void:
	var text := NewLanguage.emptied(SOURCE, "fr")
	check(text.begins_with("# fr: to be translated.\n"), text.left(40))
	check(not text.contains("Spanish for a game"), "the other language's heading is gone")
	check(text.contains('"Language: fr\\n"'))
	check(text.contains('"Content-Type: text/plain; charset=UTF-8\\n"'), "the header is kept")
	check(text.contains("# Shown on the first button."), "a note on a message is kept")
	check(text.contains('msgid "Feed"\nmsgstr ""\n'))
	check(text.contains('msgid "A long line "\n"in two parts with %d"\nmsgstr ""\n'))
	check(text.contains('msgid "Last"\nmsgstr ""'))
	for word: String in ["Alimentar", "Una línea", "en dos partes", "Último"]:
		check(not text.contains(word), "'%s' is not carried over" % word)
	check_eq(text.count('\nmsgstr ""'), 4, "the header and three messages")


func test_a_code_is_letters_and_underscores() -> void:
	check(NewLanguage._is_code("fr") and NewLanguage._is_code("pt_BR"))
	check(not NewLanguage._is_code("f") and not NewLanguage._is_code("../x"))
	check(not NewLanguage._is_code("") and not NewLanguage._is_code("fr.po"))
