class_name ShellFlow
extends RefCounted
## Which screen the app is on and which moves between screens are allowed.
##
## It holds no nodes. AppShell shows whatever this says and asks it before
## every change. The contract is contracts/behavior/shell.md.

enum Screen { MENU, PLAYING, PAUSED, RESULTS }
## What the system back action (Android back, Escape) should do right now.
enum Back { CLOSE_DIALOG, CLOSE_SETTINGS, PAUSE, RESUME, TO_MENU, QUIT }

var screen: Screen:
	get:
		return _screen

## Settings can be open over the menu or the pause screen.
var settings_open: bool:
	get:
		return _settings_open

## A yes-or-no question can be open over the menu.
var dialog_open: bool:
	get:
		return _dialog_open

var _screen: Screen = Screen.MENU
var _settings_open := false
var _dialog_open := false


## Starts or restarts play from the menu or the results screen.
func play() -> bool:
	if _overlay_open() or not (_screen == Screen.MENU or _screen == Screen.RESULTS):
		return false
	_screen = Screen.PLAYING
	return true


func pause() -> bool:
	if _screen != Screen.PLAYING:
		return false
	_screen = Screen.PAUSED
	return true


func resume() -> bool:
	if _overlay_open() or _screen != Screen.PAUSED:
		return false
	_screen = Screen.PLAYING
	return true


## Ends play and shows the results.
func finish() -> bool:
	if _screen != Screen.PLAYING:
		return false
	_screen = Screen.RESULTS
	return true


## Leaves a paused game or the results for the menu.
func to_menu() -> bool:
	if _overlay_open() or not (_screen == Screen.PAUSED or _screen == Screen.RESULTS):
		return false
	_screen = Screen.MENU
	return true


func open_settings() -> bool:
	if _overlay_open() or not (_screen == Screen.MENU or _screen == Screen.PAUSED):
		return false
	_settings_open = true
	return true


func close_settings() -> bool:
	if not _settings_open:
		return false
	_settings_open = false
	return true


func open_dialog() -> bool:
	if _overlay_open() or _screen != Screen.MENU:
		return false
	_dialog_open = true
	return true


func close_dialog() -> bool:
	if not _dialog_open:
		return false
	_dialog_open = false
	return true


## The app lost focus or went to the background. A game in play is paused;
## returns whether anything changed.
func background() -> bool:
	return pause()


## What a back action should do now. It changes nothing; the caller carries
## the action out.
func back_action() -> Back:
	if _dialog_open:
		return Back.CLOSE_DIALOG
	if _settings_open:
		return Back.CLOSE_SETTINGS
	match _screen:
		Screen.PLAYING:
			return Back.PAUSE
		Screen.PAUSED:
			return Back.RESUME
		Screen.RESULTS:
			return Back.TO_MENU
	return Back.QUIT


func _overlay_open() -> bool:
	return _settings_open or _dialog_open
