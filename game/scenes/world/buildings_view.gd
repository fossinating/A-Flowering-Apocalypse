class_name BuildingsView
extends Node3D
## Shows the buildings of a WorldMap around a point and makes them solid.

const AT_ONCE := 45.0 # metres: any this near are there when load_around returns
const LOAD_WITHIN := 320.0 # as far as Terrain
const UNLOAD_BEYOND := 370.0
const MOVED := 8.0 # metres before it looks again

## Setting it drops everything shown for the last one.
var map: WorldMap:
	set(value):
		map = value
		for building: Building in shown.keys():
			_drop(building)
		_waiting.clear()
		_looked_from = Vector3.INF
## Set before the map, or doorways stay empty.
var doors: Doors:
	set(value):
		doors = value
		doors.changed.connect(func(key: Vector2i) -> void:
			if door_nodes.has(key):
				door_nodes[key].refresh())
		doors.struck.connect(func(key: Vector2i) -> void:
			if door_nodes.has(key):
				door_nodes[key].shake())
		doors.replaced.connect(func() -> void:
			for node: DoorNode in door_nodes.values():
				node.refresh())
var door_nodes: Dictionary[Vector2i, DoorNode] = {}
var shown: Dictionary[Building, StaticBody3D] = {}

var _waiting: Array[Building] = [] # the nearest last
var _looked_from := Vector3.INF


## Call every physics frame with where the player is: it shows the rest one at a time.
func load_around(point: Vector3) -> void:
	point.y = 0
	if not _looked_from.is_finite() or point.distance_to(_looked_from) > MOVED:
		_look_from(point)
	elif not _waiting.is_empty():
		_show(_waiting.pop_back())


func _look_from(point: Vector3) -> void:
	_looked_from = point
	for building: Building in shown.keys():
		if _far(building, point) > UNLOAD_BEYOND:
			_drop(building)
	var far: Dictionary[Building, float] = {}
	for building in map.buildings:
		if shown.has(building):
			continue
		var metres := _far(building, point)
		if metres < AT_ONCE:
			_show(building)
		elif metres < LOAD_WITHIN:
			far[building] = metres
	_waiting = far.keys()
	_waiting.sort_custom(func(a: Building, b: Building) -> bool: return far[a] > far[b])


func _far(building: Building, point: Vector3) -> float:
	return Vector2(building.position.x - point.x, building.position.z - point.z).length()


func _show(building: Building) -> void:
	var body := BuildingMesh.build(building)
	body.transform = building.transform()
	shown[building] = body
	if doors:
		for key in doors.keys_of(building):
			door_nodes[key] = DoorNode.new(doors, key)
			body.add_child(door_nodes[key])
	add_child(body)


func _drop(building: Building) -> void:
	var body := shown[building]
	shown.erase(building)
	for child in body.get_children():
		if child is DoorNode:
			door_nodes.erase(child.key)
	remove_child(body)
	body.queue_free()
