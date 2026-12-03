extends TestCase


func test_defaults() -> void:
	var options := LaunchOptions.parse(PackedStringArray())
	check(options.saving, "saving is on unless turned off")
	check_eq(options.fixed_seed, -1)


func test_no_save_and_seed() -> void:
	var options := LaunchOptions.parse(PackedStringArray(["--seed=42", "--no-save"]))
	check(not options.saving, "saving is off")
	check_eq(options.fixed_seed, 42)
	check_eq(LaunchOptions.parse(PackedStringArray(["--seed=0"])).fixed_seed, 0)


func test_unknown_arguments_are_ignored() -> void:
	var options := LaunchOptions.parse(
		PackedStringArray(["--out=/tmp/shot.png", "--frames=30", "--nosave", "seed=5"])
	)
	check(options.saving, "a near miss does not turn saving off")
	check_eq(options.fixed_seed, -1)


func test_bad_seeds_are_ignored() -> void:
	for text: String in ["--seed=", "--seed=abc", "--seed=-3", "--seed=1.5", "--seed=1234567890"]:
		check_eq(LaunchOptions.parse(PackedStringArray([text])).fixed_seed, -1, text)
	check_eq(LaunchOptions.parse(PackedStringArray(["--seed=123456789"])).fixed_seed, 123456789)


func test_the_last_seed_wins() -> void:
	check_eq(LaunchOptions.parse(PackedStringArray(["--seed=1", "--seed=2"])).fixed_seed, 2)


func test_seed_for_prefers_request_then_fixed_then_fallback() -> void:
	var plain := LaunchOptions.new()
	check_eq(plain.seed_for(7, 99), 7, "a requested seed is used")
	check_eq(plain.seed_for(0, 99), 0, "zero is a real seed")
	check_eq(plain.seed_for(-1, 99), 99, "with nothing asked, the fallback is used")
	var fixed := LaunchOptions.parse(PackedStringArray(["--seed=5"]))
	check_eq(fixed.seed_for(-1, 99), 5, "a fixed seed beats the fallback")
	check_eq(fixed.seed_for(7, 99), 7, "but not an explicit request")


func test_clock_seed_is_in_range() -> void:
	var value := LaunchOptions.clock_seed()
	check(value >= 0 and value < 1000000, "0 to 999999")


func test_the_frame_meter_can_be_asked_for() -> void:
	check(not LaunchOptions.parse(PackedStringArray()).show_frame_time)
	check(LaunchOptions.parse(PackedStringArray(["--frame-time"])).show_frame_time)
	var both := LaunchOptions.parse(PackedStringArray(["--no-save", "--frame-time"]))
	check(both.show_frame_time and not both.saving)


func test_a_language_can_be_asked_for() -> void:
	check_eq(LaunchOptions.parse(["--language=es"]).language, "es")
	check_eq(LaunchOptions.parse(["--language=pt_BR"]).language, "pt_BR")
	check_eq(LaunchOptions.parse([]).language, "", "none unless asked")
	for bad: String in ["--language=", "--language=e", "--language=../x", "--language=es es"]:
		check_eq(LaunchOptions.parse([bad]).language, "", "%s is ignored" % bad)


func test_a_text_size_can_be_asked_for() -> void:
	check_eq(LaunchOptions.parse(["--no-save"]).text_size, "")
	check_eq(LaunchOptions.parse(["--text-size=largest"]).text_size, "largest")
	check_eq(LaunchOptions.parse(["--text-size=large"]).text_size, "large")
	check_eq(LaunchOptions.parse(["--text-size=enormous"]).text_size, "", "only a size there is")


func test_a_state_to_show_can_be_asked_for() -> void:
	var plain := LaunchOptions.parse(["--show=debug_fight"])
	check_eq(plain.show_method, "debug_fight")
	check_eq(plain.show_argument, null, "nothing to pass unless a number follows")
	var counted := LaunchOptions.parse(["--show=debug_fight:40"])
	check_eq(counted.show_method, "debug_fight")
	check_eq(counted.show_argument, 40)
	check_eq(LaunchOptions.parse([]).show_method, "", "none unless asked")


func test_only_debug_methods_can_be_asked_for() -> void:
	for text: String in [
		"--show=",
		"--show=start_run",
		"--show=_debug_start",
		"--show=debug_fight:",
		"--show=debug_fight:-1",
		"--show=debug_fight:1.5",
		"--show=debug_fight:1:2",
		"--show=debug_fight(1)",
		"--show=debug fight",
	]:
		var options := LaunchOptions.parse(PackedStringArray([text]))
		check_eq(options.show_method, "", text)
		check_eq(options.show_argument, null, text)


func test_options_can_be_read_from_a_file() -> void:
	var path := "user://test_launch_options.txt"
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string("--no-save\n  --show=debug_fight:40 --text-size=largest\r\n\n")
	file.close()
	var words := LaunchOptions.read_file(path)
	check_eq(Array(words), ["--no-save", "--show=debug_fight:40", "--text-size=largest"])
	var options := LaunchOptions.parse(words)
	check(not options.saving)
	check_eq(options.show_argument, 40)
	check_eq(options.text_size, "largest")
	file = FileAccess.open(path, FileAccess.WRITE)
	file.store_string("--no-save ".repeat(400))
	file.close()
	check_eq(LaunchOptions.read_file(path).size(), 0, "too long to be a list of options")
	DirAccess.remove_absolute(path)
	check_eq(LaunchOptions.read_file(path).size(), 0, "no file, no options")
