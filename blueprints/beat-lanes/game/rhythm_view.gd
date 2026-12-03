class_name RhythmView
extends Node3D
## Draws the song coming: lanes running away from the camera, a line near
## it where a note is to be struck, and the notes as blocks sliding down
## their lanes to it. It shows what it is given; it decides nothing.

const LANE_COLORS: Array[Color] = [
	Color("#d1495b"),
	Color("#f2c230"),
	Color("#39c7a5"),
	Color("#3a86d9"),
	Color("#8e6fd8"),
	Color("#f2a13a"),
]
const _FLOOR := Color("#2b2f3a")
const _LANE := Color("#3a4050")
const _LANE_OTHER := Color("#343a48")
const _LINE := Color("#f4f6f8")
const _LANE_WIDTH := 3.4
## Metres a note travels a second, and how many seconds ahead are drawn.
const _SPEED := 9.0
const AHEAD := 2.2
## How long a lane stays lit after a tap, in seconds.
const _FLASH := 0.12
## How deep a note that is only tapped is drawn, in metres.
const _NOTE_DEPTH := 0.7

## When true nothing bursts, for reduced motion.
var still := false

var _lanes := 4
var _floor: Node3D
var _note_parent: Node3D
var _effects: Node3D
var _pads: Array[MeshInstance3D] = []
var _flash: PackedFloat32Array = PackedFloat32Array()
## Blocks made and kept, so that none is made anew each frame.
var _pool: Array[MeshInstance3D] = []
var _shown := 0
var _long := 0


func _ready() -> void:
	_note_parent = Node3D.new()
	add_child(_note_parent)
	_effects = Node3D.new()
	add_child(_effects)


## Lays this many lanes.
func build(lanes: int) -> void:
	_lanes = lanes
	if _floor != null:
		_floor.free()
	_floor = Node3D.new()
	add_child(_floor)
	move_child(_floor, 0)
	_pads.clear()
	_flash.resize(lanes)
	_flash.fill(0.0)
	var length := _SPEED * AHEAD + 2.0
	var width := lanes * _LANE_WIDTH
	_box(
		_floor,
		Vector3(width + 0.6, 0.2, length + 1.0),
		_FLOOR,
		Vector3(0.0, -0.12, -length / 2.0 + 1.0)
	)
	for lane in lanes:
		var colour := _LANE_OTHER if lane % 2 == 1 else _LANE
		var strip := Vector3(_LANE_WIDTH - 0.08, 0.04, length)
		_box(_floor, strip, colour, Vector3(lane_x(lane), 0.0, -length / 2.0 + 1.0))
		var pad := _box(
			_floor,
			Vector3(_LANE_WIDTH - 0.16, 0.06, 0.9),
			LANE_COLORS[lane],
			Vector3(lane_x(lane), 0.02, 0.0)
		)
		(pad.mesh as BoxMesh).material = LookMaterials.unshaded(LANE_COLORS[lane].darkened(0.55))
		_pads.append(pad)
	var line := _box(_floor, Vector3(width, 0.05, 0.12), _LINE, Vector3(0.0, 0.07, -0.5))
	(line.mesh as BoxMesh).material = LookMaterials.unshaded(_LINE)
	_shown = 0
	for block in _pool:
		block.visible = false


## Draws the notes still to be struck, as the run has them now, and what
## is left of each note being held. A held note is drawn as long as it
## lasts.
func refresh(run: RhythmRun) -> void:
	# Each is a lane and the times its block runs from and to.
	var blocks: Array[Vector3] = []
	for note in run.waiting(run.time - run.content.miss_window - 4.0, run.time + AHEAD):
		var from: float = note["time"]
		var to: float = from + float(note["length"])
		if to >= run.time - run.content.miss_window:
			blocks.append(Vector3(note["lane"], from, minf(to, run.time + AHEAD)))
	for held in run.holding():
		blocks.append(Vector3(held["lane"], run.time, minf(held["end"], run.time + AHEAD)))
	while _pool.size() < blocks.size():
		var made := _box(_note_parent, Vector3.ONE, Color.WHITE, Vector3.ZERO)
		made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_pool.append(made)
	for index in _pool.size():
		var block := _pool[index]
		block.visible = index < blocks.size()
		if not block.visible:
			continue
		var lane := int(blocks[index].x)
		var near := -(blocks[index].y - run.time) * _SPEED - 0.5
		var far := -(blocks[index].z - run.time) * _SPEED - 0.5
		var mesh := block.mesh as BoxMesh
		mesh.material = LookMaterials.flat(LANE_COLORS[lane])
		mesh.size = Vector3(_LANE_WIDTH - 0.3, 0.34, _NOTE_DEPTH + near - far)
		block.position = Vector3(lane_x(lane), 0.2, (near + far) / 2.0)
	_shown = blocks.size()
	_long = blocks.filter(func(block: Vector3) -> bool: return block.z > block.y).size()


## Lights a lane for a moment, as a tap on it does.
func flash(lane: int) -> void:
	if lane >= 0 and lane < _flash.size():
		_flash[lane] = _FLASH
		_light(lane, true)


## A burst on the line where a note was struck.
func burst(lane: int) -> void:
	if still or not is_inside_tree() or lane < 0 or lane >= _lanes:
		return
	var particles := LookEffects.burst(LANE_COLORS[lane], 0.5, 2.0)
	particles.position = Vector3(lane_x(lane), 0.4, -0.5)
	_effects.add_child(particles)
	particles.emitting = true


## Where the middle of a lane is across the floor.
func lane_x(lane: int) -> float:
	return (lane - (_lanes - 1) / 2.0) * _LANE_WIDTH


## Where on the floor the middle of a lane's pad is, where a thumb aims.
func pad_position(lane: int) -> Vector3:
	return Vector3(lane_x(lane), 0.0, 0.0)


## Which lane a place across the floor belongs to; one off either side
## belongs to the lane at that side.
func lane_of(x: float) -> int:
	return clampi(int(floor(x / _LANE_WIDTH + _lanes / 2.0)), 0, _lanes - 1)


func lane_count() -> int:
	return _pads.size()


## How many notes are drawn now.
func note_count() -> int:
	return _shown


## How many of them are drawn long, as held notes are.
func long_count() -> int:
	return _long


func is_lit(lane: int) -> bool:
	return lane >= 0 and lane < _flash.size() and _flash[lane] > 0.0


func _process(delta: float) -> void:
	for lane in _flash.size():
		if _flash[lane] > 0.0:
			_flash[lane] -= delta
			if _flash[lane] <= 0.0:
				_light(lane, false)


func _light(lane: int, lit: bool) -> void:
	var colour := LANE_COLORS[lane] if lit else LANE_COLORS[lane].darkened(0.55)
	(_pads[lane].mesh as BoxMesh).material = LookMaterials.unshaded(colour)


static func _box(parent: Node3D, size: Vector3, color: Color, at: Vector3) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = LookMaterials.flat(color)
	instance.mesh = mesh
	instance.position = at
	parent.add_child(instance)
	return instance
