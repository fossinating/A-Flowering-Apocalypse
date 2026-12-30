class_name Player
extends CharacterBody3D
## First-person player: turns input into movement, and tells `body` how hard
## they're working. The feel is carried over from the old game.

const WALK_SPEED := 4.0
const SPRINT_SPEED := 6.8
const ACCELERATION := 20.0
const AIR_CONTROL := 0.4
const JUMP_VELOCITY := 6.0
const MOUSE_SENSITIVITY := 0.002 # radians per pixel
const MAX_PITCH := 1.5
# Slower than this is standing still, e.g. pushing against a wall.
const MOVING_SPEED := 0.5

## Stamina and sweat. Whoever runs the simulation adds this to it.
var body := PlayerBody.new()

@onready var camera: Camera3D = $Camera3D


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("free_mouse"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * MOUSE_SENSITIVITY)
		camera.rotation.x = clampf(camera.rotation.x - event.relative.y * MOUSE_SENSITIVITY, -MAX_PITCH, MAX_PITCH)


func _physics_process(delta: float) -> void:
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_backward")
	var sprint := Input.is_action_pressed("sprint") and not input.is_zero_approx() and body.can_sprint()

	var direction := basis * Vector3(input.x, 0, input.y)
	var target := direction * (SPRINT_SPEED if sprint else WALK_SPEED)
	var step := ACCELERATION * delta * (1.0 if is_on_floor() else AIR_CONTROL)
	var flat := Vector3(velocity.x, 0, velocity.z).move_toward(target, step)
	velocity = Vector3(flat.x, velocity.y, flat.z)

	if not is_on_floor():
		velocity += get_gravity() * delta
	elif Input.is_action_pressed("jump"):
		velocity.y = JUMP_VELOCITY
	move_and_slide()

	var moved := get_real_velocity()
	body.moving = Vector2(moved.x, moved.z).length() > MOVING_SPEED
	body.sprinting = sprint and body.moving
