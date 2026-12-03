class_name StandInPanel
extends CanvasLayer
## What StandInBackend shows in place of a payment sheet or an advert. It
## says plainly that it is a stand-in, and answers once.

const _WIDTH := 560
const _LAYER := 90

var _sheet: UiSheet
var _text: Label
var _yes: Button
var _no: Button
var _done := Callable()
var _left := 0.0
var _advert := false


func _init() -> void:
	layer = _LAYER
	# An advert or a payment is not stopped by the game being paused.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_sheet = UiSheet.create(UiTheme.build(), _WIDTH, "Stand-in store")
	add_child(_sheet)
	_text = Label.new()
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sheet.content.add_child(_text)
	_yes = UiTheme.button("Pay")
	_yes.pressed.connect(answer.bind(true))
	_sheet.content.add_child(_yes)
	_no = UiTheme.button("Cancel")
	_no.pressed.connect(answer.bind(false))
	_sheet.content.add_child(_no)


## Asks whether to pretend to pay for [param title].
func ask_payment(title: String, done: Callable) -> void:
	_begin(done)
	_advert = false
	_text.text = "%s\nThis is a stand-in for the shop. No money is taken." % title
	_yes.text = "Pretend to pay"
	_yes.disabled = false
	_no.text = "Cancel"


## Pretends to play an advert for [param seconds]. Closing it before the end
## earns nothing.
func play_advert(title: String, seconds: float, done: Callable) -> void:
	_begin(done)
	_advert = true
	_left = maxf(seconds, 0.0)
	_text.text = "%s\nAn advert would play here." % title
	_no.text = "Close"
	_show_countdown()


func is_open() -> bool:
	return _sheet.is_open()


## Whether the advert has been watched to the end, or a payment is waiting.
func can_accept() -> bool:
	return is_open() and not _yes.disabled


## Answers what was asked: [param yes] pays, or collects after an advert
## that has finished. Anything else earns nothing.
func answer(yes: bool) -> void:
	if not is_open():
		return
	var earned := yes and not _yes.disabled
	var done := _done
	_done = Callable()
	_sheet.close()
	if done.is_valid():
		done.call(earned)


func _process(delta: float) -> void:
	if not _advert or not is_open() or _left <= 0.0:
		return
	_left = maxf(_left - delta, 0.0)
	_show_countdown()


## Whatever was being asked before is answered no.
func _begin(done: Callable) -> void:
	answer(false)
	_done = done
	_sheet.open()


func _show_countdown() -> void:
	_yes.disabled = _left > 0.0
	_yes.text = "Collect" if _left <= 0.0 else "Wait %d" % ceili(_left)
