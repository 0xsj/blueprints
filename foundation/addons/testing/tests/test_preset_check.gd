extends TestCase
## The two Android presets must describe the same game.

const GOOD := """[preset.0]

name="Android"
platform="Android"
export_filter="all_resources"
exclude_filter="tests/*"

[preset.0.options]

package/unique_name="com.example.game"
version/code=3
version/name="1.2.0"

[preset.1]

name="iOS"
platform="iOS"

[preset.1.options]

application/version="3"

[preset.2]

name="Android Bundle"
platform="Android"
export_filter="all_resources"
exclude_filter="tests/*"

[preset.2.options]

gradle_build/use_gradle_build=true
gradle_build/export_format=1
package/unique_name="com.example.game"
version/code=3
version/name="1.2.0"
"""


func test_presets_that_agree_have_nothing_wrong() -> void:
	var found := PresetCheck.bundle_problems(GOOD)
	check(found.is_empty(), str(found))


func test_a_version_changed_in_one_preset_only_is_found() -> void:
	var last := GOOD.rfind("version/code=3")
	var uneven := GOOD.substr(0, last) + "version/code=9" + GOOD.substr(last + 14)
	var found := str(PresetCheck.bundle_problems(uneven))
	check(found.contains("version/code differs"), found)


func test_a_setting_one_preset_lacks_is_found_either_way() -> void:
	var extra := GOOD.replace(
		"gradle_build/export_format=1\n", "gradle_build/export_format=1\npermissions/vibrate=true\n"
	)
	check(str(PresetCheck.bundle_problems(extra)).contains("for the bundle and not for the APK"))
	var last := GOOD.rfind('version/name="1.2.0"')
	var fewer := GOOD.substr(0, last)
	check(str(PresetCheck.bundle_problems(fewer)).contains("for the APK and not for the bundle"))


func test_what_is_left_out_of_the_app_must_agree_too() -> void:
	var last := GOOD.rfind('exclude_filter="tests/*"')
	var open := GOOD.substr(0, last) + 'exclude_filter=""' + GOOD.substr(last + 24)
	check(str(PresetCheck.bundle_problems(open)).contains("exclude_filter"))


func test_a_bundle_preset_must_build_a_bundle() -> void:
	var apk := GOOD.replace("gradle_build/export_format=1", "gradle_build/export_format=0")
	check(str(PresetCheck.bundle_problems(apk)).contains("does not make an app bundle"))
	var prebuilt := GOOD.replace(
		"gradle_build/use_gradle_build=true", "gradle_build/use_gradle_build=false"
	)
	check(str(PresetCheck.bundle_problems(prebuilt)).contains("does not build with Gradle"))


func test_a_missing_preset_is_said_plainly() -> void:
	var none := GOOD.replace('name="Android Bundle"', 'name="Other"')
	check(str(PresetCheck.bundle_problems(none)).contains("no preset named Android Bundle"))
	check(not PresetCheck.bundle_problems("not [a file").is_empty())
