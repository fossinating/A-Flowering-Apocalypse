class_name Zombie
extends CharacterBody3D
## Walks a ZombieMind's body to where it wants to go: straight there over open
## ground, and round walls where there's a navigation mesh.

const TURN_SPEED := 6.0 # radians per second
const ACCELERATION := 20.0
# Radians the limbs swing each way, and per metre walked.
const LEG_SWING := 0.5
const ARM_SWING := 0.12
const STRIDE := 3.5
const ON_MESH := 0.3 # metres from a navigation mesh, at most, to be on it
const ON_MESH_HEIGHT := 1.5 # a baked mesh floats about 0.5 m above the ground
const LEGS: Array[String] = ["upperleg.L", "upperleg.R"]
const ARMS: Array[String] = ["upperarm.L", "upperarm.R"]

## Set before it enters the tree.
var mind: ZombieMind

var skeleton: Skeleton3D
var _stride := 0.0

@onready var _agent: NavigationAgent3D = $NavigationAgent3D


func _ready() -> void:
	skeleton = $Model.find_children("*", "Skeleton3D")[0]
	mind.has_body = true
	global_position = mind.position
	_pose()


func _physics_process(delta: float) -> void:
	var heading := _heading() * mind.speed()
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


# The way to walk now, or zero when there's nowhere to go.
func _heading() -> Vector3:
	if mind.speed() == 0.0:
		return Vector3.ZERO
	var way := _next_point() - global_position
	way.y = 0.0
	return way.normalized() if way.length() > 0.05 else Vector3.ZERO


# Straight there over open ground. On a navigation mesh (there's one wherever
# there are walls) by its route, and straight on from where that ends.
func _next_point() -> Vector3:
	var nav := _agent.get_navigation_map()
	if NavigationServer3D.map_get_iteration_id(nav) == 0 or NavigationServer3D.map_get_regions(nav).is_empty():
		return mind.target
	var on_mesh := NavigationServer3D.map_get_closest_point(nav, global_position) - global_position
	if Vector2(on_mesh.x, on_mesh.z).length() > ON_MESH or absf(on_mesh.y) > ON_MESH_HEIGHT:
		return mind.target
	_agent.target_position = mind.target
	var next := _agent.get_next_path_position()
	return mind.target if _agent.is_navigation_finished() else next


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
