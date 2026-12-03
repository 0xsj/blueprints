class_name AnalyticsPlugin
extends AppPlugin
## Joins a game that has the analytics addon: asks the player's leave with a
## setting that starts off, notes what GameApp tracks while they agree, and
## hands the notes to a sink. The sink that ships writes them to a file on
## the device and sends them nowhere; replace it with your own service's.
## The contract is contracts/behavior/analytics.md.

const SETTING := &"share_play_data"
const FILE := "user://analytics.jsonl"
## The file is started again when it would grow past this many bytes.
const MAX_FILE_BYTES := 256 * 1024
## Notes are handed to the sink once this many are waiting, and whenever the
## game is paused or closed.
const BATCH := 20

var log := AnalyticsLog.new()
## Called with a batch of records, each a dictionary with event, at and
## details. Set it to send them to a service. An invalid one sends nothing.
var sink: Callable = write_to_file

var _app: GameApp
var _seconds := 0.0


func attach(app: GameApp) -> void:
	_app = app
	process_mode = Node.PROCESS_MODE_ALWAYS
	app.settings.define_toggle(SETTING, "Share play data", false)
	app.setting_changed.connect(_on_setting_changed)
	app.tracked.connect(_on_tracked)


## Hands everything waiting to the sink now.
func flush() -> void:
	if log.pending() == 0:
		return
	var batch := log.take()
	if sink.is_valid():
		sink.call(batch)


## The sink that ships: one line of JSON for each record, added to a file in
## the game's own data. Nothing leaves the device. It writes nothing when
## the game was started with saving off.
func write_to_file(batch: Array[Dictionary]) -> void:
	if _app == null or not _app.options.saving:
		return
	var existing := FileAccess.file_exists(FILE)
	var file: FileAccess
	if existing:
		file = FileAccess.open(FILE, FileAccess.READ_WRITE)
		if file != null and file.get_length() > MAX_FILE_BYTES:
			file.close()
			file = FileAccess.open(FILE, FileAccess.WRITE)
	else:
		file = FileAccess.open(FILE, FileAccess.WRITE)
	if file == null:
		return
	file.seek_end()
	for record in batch:
		file.store_line(JSON.stringify(record))
	file.close()


func _process(delta: float) -> void:
	_seconds += delta


func _notification(what: int) -> void:
	if (
		what == NOTIFICATION_APPLICATION_PAUSED
		or what == NOTIFICATION_APPLICATION_FOCUS_OUT
		or what == NOTIFICATION_WM_CLOSE_REQUEST
	):
		flush()


func _on_setting_changed(key: StringName, value: Variant) -> void:
	if key == SETTING:
		log.consent = value == true


func _on_tracked(event: StringName, details: Dictionary) -> void:
	if log.record(event, details, _seconds) and log.pending() >= BATCH:
		flush()
