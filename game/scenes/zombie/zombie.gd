class_name Zombie
extends CharacterBody3D
## Walks a ZombieMind's body to where it wants to go: straight there over open
## ground, and by a route round walls where there's a navigation mesh.

const TURN_SPEED := 6.0 # radians per second
const ACCELERATION := 20.0
# Radians the limbs swing each way, and per metre walked.
const LEG_SWING := 0.5
const ARM_SWING := 0.12
const STRIDE := 3.5
const CORNER := 0.2 # metres from a turn in the route, flat, to have made it
const OFF_ROUTE := 1.0 # metres
const STALE := 0.1 # of its distance: a target that moves this far needs a new route
const STALE_AT_LEAST := 0.5 # metres
const ROUTE_EVERY := 0.25 # seconds between routes, at least
const LEGS: Array[String] = ["upperleg.L", "upperleg.R"]
const ARMS: Array[String] = ["upperarm.L", "upperarm.R"]

## Set before it enters the tree.
var mind: ZombieMind
## The settlements' walking map, also set before. Null on a map whose navigation
## mesh is everywhere.
var paths: ZombiePaths

var skeleton: Skeleton3D
var _stride := 0.0

var _route := PackedVector3Array()
var _next := 0 # the point of it being walked to
var _route_to := Vector3.ZERO # the target it was worked out for
var _route_of := -1 # the navigation map's state then
var _route_wait := 0.0


func _ready() -> void:
	skeleton = $Model.find_children("*", "Skeleton3D")[0]
	mind.has_body = true
	global_position = mind.position
	_pose()


func _physics_process(delta: float) -> void:
	_route_wait -= delta
	# First, as it may take a route to know there's still somewhere to go.
	var way := _next_point() - global_position
	way.y = 0.0
	var heading := way.normalized() * mind.speed() if way.length() > 0.05 else Vector3.ZERO
	var flat := Vector3(velocity.x, 0, velocity.z).move_toward(heading, ACCELERATION * delta)
	velocity = Vector3(flat.x, velocity.y, flat.z)
	if not is_on_floor():
		velocity += get_gravity() * delta
	move_and_slide()
	mind.position = global_position

	if heading:
		rotation.y = rotate_toward(rotation.y, atan2(-heading.x, -heading.z), TURN_SPEED * delta)
	var moved := get_real_velocity()
	_stride += Vector2(moved.x, moved.z).length() * delta * STRIDE
	_pose()


# Where to walk now: straight to the target over open ground, and by a route
# where there's a walking map. Sets how far there is still to go.
func _next_point() -> Vector3:
	var nav := get_world_3d().navigation_map
	var covered := paths.covers(global_position) if paths else not NavigationServer3D.map_get_regions(nav).is_empty()
	if covered and NavigationServer3D.map_get_iteration_id(nav) != 0:
		_keep_route(nav)
	else:
		_route.clear()
	if _route.is_empty():
		mind.way_left = 0.0
		return mind.target
	while _next < _route.size() and _flat(global_position, _route[_next]) < CORNER:
		_next += 1
	if _next < _route.size():
		var left := _flat(global_position, _route[_next])
		for i in range(_next, _route.size() - 1):
			left += _flat(_route[i], _route[i + 1])
		mind.way_left = left
		return _route[_next]
	# The end of the route. Straight on from there out of the walking map, or to
	# another settlement's. Otherwise it's as near as it can get, so it waits.
	mind.way_left = 0.0
	if not paths or not paths.covers(mind.target) or paths.settlement_at(mind.target) != paths.settlement_at(global_position):
		return mind.target
	return global_position


func _keep_route(nav: RID) -> void:
	var state := NavigationServer3D.map_get_iteration_id(nav)
	var slack := maxf(STALE_AT_LEAST, STALE * _flat(global_position, mind.target))
	var stale := _route.is_empty() or state != _route_of or _flat(mind.target, _route_to) > slack or _off_route()
	if not stale or _route_wait > 0.0:
		return
	_route_wait = ROUTE_EVERY
	_route_of = state
	_route_to = mind.target
	_route = NavigationServer3D.map_get_path(nav, global_position, mind.target, true)
	_next = 0
	# A route that starts somewhere else means the mesh here isn't in yet.
	if not _route.is_empty() and _flat(global_position, _route[0]) > OFF_ROUTE:
		_route.clear()


func _off_route() -> bool:
	if _next <= 0 or _next >= _route.size():
		return false
	var at := Vector2(global_position.x, global_position.z)
	var from := Vector2(_route[_next - 1].x, _route[_next - 1].z)
	var to := Vector2(_route[_next].x, _route[_next].z)
	return at.distance_to(Geometry2D.get_closest_point_to_segment(at, from, to)) > OFF_ROUTE


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# The model has no animations: arms held out in front, everything swinging.
func _pose() -> void:
	var swing := sin(_stride)
	for i in 2:
		var side := 1.0 if i == 0 else -1.0
		_turn_bone(LEGS[i], Quaternion(Vector3.RIGHT, side * swing * LEG_SWING))
		_turn_bone(ARMS[i], Quaternion(Vector3.RIGHT, -side * swing * ARM_SWING) * Quaternion(Vector3.UP, side * PI / 2))


# Turns a bone from its rest, about the model's own axes.
func _turn_bone(bone_name: String, turn: Quaternion) -> void:
	var bone := skeleton.find_bone(bone_name)
	skeleton.set_bone_pose_rotation(bone, turn * skeleton.get_bone_rest(bone).basis.get_rotation_quaternion())
