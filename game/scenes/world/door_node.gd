class_name DoorNode
extends StaticBody3D
## One doorway or wide opening: its door, its barricade, and whether they stop you.
## Doors decides which are there; this only shows them. An open door isn't solid.

const THICK := 0.05 # of a door, metres
const BOARD := Vector2(0.17, 0.03) # height and thickness
const BOARDS_AT: Array[float] = [0.12, 0.34, 0.58, 0.82] # of the opening's height
const TILTS: Array[float] = [0.03, -0.05, 0.04, -0.02] # radians
const SWING_SECONDS := 0.25
const SHAKE_SECONDS := 0.2
const DRAWN_WITHIN := 120.0 # metres
const DOOR_COLOURS: Array[Color] = [Color(0.43, 0.27, 0.16), Color(0.30, 0.36, 0.33), Color(0.52, 0.38, 0.24), Color(0.38, 0.17, 0.14)]
const BOARD_COLOUR := Color(0.66, 0.51, 0.33)
const NAIL := Color(0.25, 0.25, 0.27)
const KNOCKS: Array[AudioStream] = [
	preload("res://assets/sounds/blocks/log/log-01.wav"), preload("res://assets/sounds/blocks/log/log-02.wav"),
	preload("res://assets/sounds/blocks/log/log-03.wav"), preload("res://assets/sounds/blocks/log/log-04.wav"),
]

static var _meshes: Dictionary[Array, ArrayMesh] = {}
static var _shapes: Dictionary[Vector2, BoxShape3D] = {}
static var _paint: StandardMaterial3D

var key := Doors.NOWHERE

var _doors: Doors
var _leaf := MeshInstance3D.new()
var _boards := MeshInstance3D.new()
var _shape := CollisionShape3D.new()
var _open_turn := 0.0 # the leaf's, radians
var _swing: Tween
var _shake: Tween


## The one for an opening, or null where its building isn't shown.
static func of(view: BuildingsView, p_key: Vector2i) -> DoorNode:
	return view.door_nodes.get(p_key)


## Goes into its building's node.
func _init(doors: Doors, p_key: Vector2i) -> void:
	_doors = doors
	key = p_key
	var wall := doors.wall(key)
	var plan := doors.building(key).plan()
	var size := Vector2(plan.opening_width(wall.opening), plan.opening_top(wall.opening))
	# Its own x runs along the wall.
	var turn := 0.0 if wall.along_x else -PI / 2
	transform = Transform3D(Basis(Vector3.UP, turn), Doors.middle_of(plan, wall))
	if not _shapes.has(size):
		_shapes[size] = BoxShape3D.new()
		_shapes[size].size = Vector3(size.x, size.y, 0.12)
	_shape.shape = _shapes[size]
	_shape.position.y = size.y / 2
	add_child(_shape)
	if wall.opening == BuildingTemplate.Opening.DOOR:
		# Opens into the building, or to the back or left between two rooms.
		var inward := (1 if wall.at.y == 0 else -1) if wall.along_x else (-1 if wall.at.x == 0 else 1)
		_open_turn = -inward * PI / 2
		_leaf.mesh = _door_mesh(size, DOOR_COLOURS[(key.x if wall.outside else 2) % DOOR_COLOURS.size()])
		_leaf.position.x = -size.x / 2
		_leaf.visibility_range_end = DRAWN_WITHIN
		add_child(_leaf)
	_boards.mesh = _boards_mesh(size)
	_boards.visibility_range_end = DRAWN_WITHIN
	add_child(_boards)
	_show(false)


func solid() -> bool:
	return not _shape.disabled


## Matches what Doors says now.
func refresh() -> void:
	_show(is_inside_tree())


func shake() -> void:
	if not is_inside_tree():
		return
	if _shake:
		_shake.kill()
	_shake = create_tween()
	for push: float in [0.04, -0.03, 0.0]:
		_shake.tween_method(_push, 0.0 if push == 0.04 else _leaf.position.z, push, SHAKE_SECONDS / 3)
	var sound := AudioStreamPlayer3D.new()
	sound.stream = KNOCKS.pick_random()
	sound.finished.connect(sound.queue_free)
	add_child(sound)
	sound.play()


func _push(out: float) -> void:
	_leaf.position.z = out
	_boards.position.z = out


func _show(swinging: bool) -> void:
	_shape.disabled = not _doors.blocks(key)
	_boards.visible = _doors.barricaded(key)
	_leaf.visible = _doors.leaf(key) != Doors.Leaf.NONE
	var turn := _open_turn if _doors.leaf(key) == Doors.Leaf.OPEN else 0.0
	if _swing:
		_swing.kill()
	if swinging and _leaf.visible:
		_swing = create_tween()
		_swing.tween_property(_leaf, "rotation:y", turn, SWING_SECONDS)
	else:
		_leaf.rotation.y = turn


# From the hinge along +x.
static func _door_mesh(size: Vector2, colour: Color) -> ArrayMesh:
	var of_what := ["door", size, colour]
	if not _meshes.has(of_what):
		var boxes: Array = [[Vector3(size.x / 2, size.y / 2, 0), Vector3(size.x - 0.02, size.y - 0.02, THICK), colour]]
		for low: float in [0.3, 1.2]: # raised panels
			boxes.append([Vector3(size.x / 2, low + 0.35, 0), Vector3(size.x - 0.36, 0.7, THICK + 0.02), colour.lightened(0.12)])
		boxes.append([Vector3(size.x - 0.1, 1.05, 0), Vector3(0.05, 0.05, THICK + 0.12), NAIL.lightened(0.4)])
		_meshes[of_what] = _mesh_of(boxes)
	return _meshes[of_what]


# Across both sides, so you see them from in and out.
static func _boards_mesh(size: Vector2) -> ArrayMesh:
	var of_what := ["boards", size]
	if not _meshes.has(of_what):
		var boxes: Array = []
		for side: float in [-1.0, 1.0]:
			for i in BOARDS_AT.size():
				var at := Vector3(0, size.y * BOARDS_AT[i], side * 0.06)
				var turn := Basis(Vector3.BACK, TILTS[i] * side)
				var colour := BOARD_COLOUR.darkened(0.08 * (i % 3))
				boxes.append([at, Vector3(size.x - 0.02, BOARD.x, BOARD.y), colour, turn])
				for end: float in [-1.0, 1.0]:
					boxes.append([at + turn * Vector3(end * (size.x / 2 - 0.08), 0, side * 0.01), Vector3(0.03, 0.03, BOARD.y), NAIL, turn])
		_meshes[of_what] = _mesh_of(boxes)
	return _meshes[of_what]


# Each is [middle, size, colour] and a Basis, if it's turned.
static func _mesh_of(boxes: Array) -> ArrayMesh:
	if _paint == null:
		_paint = StandardMaterial3D.new()
		_paint.vertex_color_use_as_albedo = true
		_paint.vertex_color_is_srgb = true
		_paint.roughness = 1.0
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	var corners := PackedInt32Array()
	for box: Array in boxes:
		var shape := BoxMesh.new()
		shape.size = box[1]
		var turn: Basis = box[3] if box.size() > 3 else Basis.IDENTITY
		var arrays := shape.get_mesh_arrays()
		var first := points.size()
		for i: int in arrays[Mesh.ARRAY_INDEX]:
			corners.append(first + i)
		for i: int in arrays[Mesh.ARRAY_VERTEX].size():
			points.append(box[0] + turn * arrays[Mesh.ARRAY_VERTEX][i])
			normals.append(turn * arrays[Mesh.ARRAY_NORMAL][i])
			colours.append(box[2])
	var all := []
	all.resize(Mesh.ARRAY_MAX)
	all[Mesh.ARRAY_VERTEX] = points
	all[Mesh.ARRAY_NORMAL] = normals
	all[Mesh.ARRAY_COLOR] = colours
	all[Mesh.ARRAY_INDEX] = corners
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, all)
	mesh.surface_set_material(0, _paint)
	return mesh
