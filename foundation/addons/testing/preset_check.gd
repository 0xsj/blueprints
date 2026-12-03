class_name PresetCheck
extends RefCounted
## Checks on a project's export settings that no export would report. A
## project has two Android presets, one that makes APKs and one that makes
## the app bundle Google Play takes, and they must describe the same game.
## The contract is contracts/behavior/testing.md.

const PRESETS := "res://export_presets.cfg"
const APK := "Android"
const BUNDLE := "Android Bundle"
## Settings that are how a bundle is built, and so are the bundle's alone.
const _BUILD := "gradle_build/"
## What a preset says outside its options that must also agree.
const _SHARED := ["platform", "export_filter", "include_filter", "exclude_filter"]


## What is wrong between the two Android presets in the text of an
## export_presets.cfg, as sentences; empty when they agree.
static func bundle_problems(text: String) -> Array[String]:
	var presets := ConfigFile.new()
	if presets.parse(text) != OK:
		return ["export_presets.cfg cannot be read"]
	var apk := _section(presets, APK)
	var bundle := _section(presets, BUNDLE)
	if apk.is_empty():
		return ["there is no preset named %s" % APK]
	if bundle.is_empty():
		return ["there is no preset named %s" % BUNDLE]
	var problems: Array[String] = []
	for key: String in _SHARED:
		if presets.get_value(apk, key, "") != presets.get_value(bundle, key, ""):
			problems.append("the two Android presets differ in %s" % key)
	var ours := _options(presets, apk)
	var theirs := _options(presets, bundle)
	for key: String in ours:
		if not theirs.has(key):
			problems.append("%s is set for the APK and not for the bundle" % key)
		elif theirs[key] != ours[key]:
			problems.append("%s differs between the APK and the bundle" % key)
	for key: String in theirs:
		if not ours.has(key):
			problems.append("%s is set for the bundle and not for the APK" % key)
	if presets.get_value(bundle + ".options", _BUILD + "use_gradle_build", false) != true:
		problems.append("the bundle preset does not build with Gradle")
	if presets.get_value(bundle + ".options", _BUILD + "export_format", 0) != 1:
		problems.append("the bundle preset does not make an app bundle")
	return problems


## The same for the project being run.
static func project_problems() -> Array[String]:
	return bundle_problems(FileAccess.get_file_as_string(PRESETS))


static func _section(presets: ConfigFile, preset_name: String) -> String:
	for section in presets.get_sections():
		if (
			not section.ends_with(".options")
			and presets.get_value(section, "name", "") == preset_name
		):
			return section
	return ""


static func _options(presets: ConfigFile, section: String) -> Dictionary:
	var options := {}
	var name := section + ".options"
	if not presets.has_section(name):
		return options
	for key in presets.get_section_keys(name):
		if not key.begins_with(_BUILD):
			options[key] = presets.get_value(name, key)
	return options
