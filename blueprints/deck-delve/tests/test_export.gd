extends TestCase
## The export settings: the preset that makes APKs and the one that makes
## the app bundle for Google Play must describe the same game.


func test_the_two_android_presets_agree() -> void:
	var problems := PresetCheck.project_problems()
	check(problems.is_empty(), "the export settings disagree: %s" % ", ".join(problems))
