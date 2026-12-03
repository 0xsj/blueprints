extends TestCase


func test_starts_on_the_menu() -> void:
	var flow := ShellFlow.new()
	check_eq(flow.screen, ShellFlow.Screen.MENU)
	check(not flow.settings_open, "settings closed")
	check(not flow.dialog_open, "dialog closed")


func test_a_full_session() -> void:
	var flow := ShellFlow.new()
	check(flow.play(), "menu to playing")
	check(flow.pause(), "playing to paused")
	check(flow.resume(), "paused to playing")
	check(flow.finish(), "playing to results")
	check(flow.play(), "results to playing again")
	check(flow.pause(), "pause")
	check(flow.to_menu(), "paused to menu")
	check_eq(flow.screen, ShellFlow.Screen.MENU)


func test_moves_that_make_no_sense_are_refused() -> void:
	var flow := ShellFlow.new()
	check(not flow.pause(), "cannot pause the menu")
	check(not flow.resume(), "cannot resume the menu")
	check(not flow.finish(), "cannot finish from the menu")
	check(not flow.to_menu(), "already on the menu")
	flow.play()
	check(not flow.play(), "already playing")
	check(not flow.to_menu(), "must pause before leaving")
	check(not flow.open_settings(), "no settings while playing")
	check(not flow.open_dialog(), "no dialog while playing")
	check_eq(flow.screen, ShellFlow.Screen.PLAYING)
	flow.finish()
	check(not flow.pause(), "cannot pause the results")
	check(not flow.open_settings(), "no settings on the results")


func test_settings_open_over_menu_and_pause() -> void:
	var flow := ShellFlow.new()
	check(flow.open_settings(), "from the menu")
	check(not flow.open_settings(), "already open")
	check(not flow.play(), "play is blocked while settings are open")
	check(flow.close_settings(), "close")
	check(not flow.close_settings(), "already closed")
	flow.play()
	flow.pause()
	check(flow.open_settings(), "from pause")
	check(not flow.resume(), "resume is blocked while settings are open")
	check(not flow.to_menu(), "leaving is blocked while settings are open")
	flow.close_settings()
	check(flow.resume(), "resume after closing")


func test_dialog_blocks_the_menu() -> void:
	var flow := ShellFlow.new()
	check(flow.open_dialog(), "open on the menu")
	check(not flow.play(), "play is blocked")
	check(not flow.open_settings(), "settings are blocked")
	check(flow.close_dialog(), "close")
	check(flow.play(), "play after closing")


func test_background_pauses_only_a_game_in_play() -> void:
	var flow := ShellFlow.new()
	check(not flow.background(), "nothing to pause on the menu")
	flow.play()
	check(flow.background(), "a game in play is paused")
	check_eq(flow.screen, ShellFlow.Screen.PAUSED)
	check(not flow.background(), "already paused")
	flow.resume()
	flow.finish()
	check(not flow.background(), "nothing to pause on the results")


func test_back_action_for_every_state() -> void:
	var flow := ShellFlow.new()
	check_eq(flow.back_action(), ShellFlow.Back.QUIT, "menu")
	flow.open_dialog()
	check_eq(flow.back_action(), ShellFlow.Back.CLOSE_DIALOG, "dialog")
	flow.close_dialog()
	flow.open_settings()
	check_eq(flow.back_action(), ShellFlow.Back.CLOSE_SETTINGS, "settings over menu")
	flow.close_settings()
	flow.play()
	check_eq(flow.back_action(), ShellFlow.Back.PAUSE, "playing")
	flow.pause()
	check_eq(flow.back_action(), ShellFlow.Back.RESUME, "paused")
	flow.open_settings()
	check_eq(flow.back_action(), ShellFlow.Back.CLOSE_SETTINGS, "settings over pause")
	flow.close_settings()
	flow.resume()
	flow.finish()
	check_eq(flow.back_action(), ShellFlow.Back.TO_MENU, "results")
	check_eq(flow.screen, ShellFlow.Screen.RESULTS, "asking changes nothing")
