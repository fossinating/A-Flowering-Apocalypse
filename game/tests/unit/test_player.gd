extends GutTest
# The real game scene, driven through input actions.

const ACTIONS: Array[String] = ["move_forward", "move_backward", "move_left", "move_right", "sprint", "jump"]
const KEYS: Array[Key] = [KEY_W, KEY_A, KEY_S, KEY_D, KEY_SHIFT, KEY_SPACE]

var main: Node3D
var player: CharacterBody3D
var body: PlayerBody


func before_each() -> void:
	main = load("res://scenes/maps/field.tscn").instantiate()
	add_child_autofree(main)
	player = main.get_node_or_null("Player")
	if player == null:
		return
	body = player.body
	await wait_physics_frames(10) # settle on the ground


func after_each() -> void:
	for action in ACTIONS:
		if InputMap.has_action(action):
			Input.action_release(action)
	for key in KEYS:
		_key(key, false)
	Input.flush_buffered_events()


func _hold(action: String, frames: int) -> void:
	Input.action_press(action)
	await wait_physics_frames(frames)


func _key(key: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = pressed
	Input.parse_input_event(event)


func _speed() -> float:
	return Vector2(player.velocity.x, player.velocity.z).length()


func test_the_game_has_a_player_standing_on_the_ground() -> void:
	assert_not_null(player)
	if player:
		assert_true(player.is_on_floor())
		assert_eq(body.scent(), 0.0)


func test_walks_forward_without_using_stamina() -> void:
	var start := player.global_position
	await _hold("move_forward", 60)
	assert_almost_eq(_speed(), player.WALK_SPEED, 0.05)
	assert_lt(player.global_position.z, start.z - 3.0, "forward is where the camera looks")
	assert_eq(body.stamina, 100.0)
	assert_almost_eq(body.scent(), 0.1, 0.03, "a second of walking")


# Facing left (-X), so this also checks that directions follow the player.
func test_each_key_moves_its_own_way(p: Array = use_parameters([
	[KEY_W, Vector3.LEFT], [KEY_S, Vector3.RIGHT], [KEY_A, Vector3.BACK], [KEY_D, Vector3.FORWARD],
])) -> void:
	player.rotation.y = PI / 2
	var start := player.global_position
	_key(p[0], true)
	await wait_physics_frames(30)
	var moved := player.global_position - start
	assert_gt(moved.dot(p[1]), 1.0, "%s moves %s" % [OS.get_keycode_string(p[0]), p[1]])
	assert_almost_eq(moved.length(), moved.dot(p[1]), 0.05, "and no other way")


func test_shift_sprints_and_space_jumps() -> void:
	_key(KEY_SHIFT, true)
	_key(KEY_W, true)
	await wait_physics_frames(40)
	assert_almost_eq(_speed(), player.SPRINT_SPEED, 0.05)
	_key(KEY_SPACE, true)
	await wait_physics_frames(5)
	assert_false(player.is_on_floor())


func test_sprinting_is_faster_drains_stamina_and_raises_scent() -> void:
	Input.action_press("sprint")
	await _hold("move_forward", 60)
	assert_almost_eq(_speed(), player.SPRINT_SPEED, 0.05)
	assert_lt(body.stamina, 90.0)
	assert_gt(body.scent(), 0.6)


func test_holding_sprint_while_standing_costs_nothing() -> void:
	await _hold("sprint", 60)
	assert_eq(body.stamina, 100.0)
	assert_eq(body.scent(), 0.0)


func test_winded_player_can_only_walk() -> void:
	body.stamina = 1.0
	Input.action_press("sprint")
	await _hold("move_forward", 60)
	assert_false(body.can_sprint())
	assert_almost_eq(_speed(), player.WALK_SPEED, 0.05)


func test_running_into_a_wall_costs_nothing() -> void:
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(20, 6, 1)
	wall.add_child(shape)
	wall.position = player.global_position + Vector3(0, 0, -1.0)
	main.add_child(wall)
	Input.action_press("sprint")
	await _hold("move_forward", 30) # reach it
	var stamina := body.stamina
	var scent := body.scent()
	await wait_physics_frames(60)
	assert_gte(body.stamina, stamina)
	assert_eq(body.scent(), scent)


func test_jumps_and_lands() -> void:
	var ground := player.global_position.y
	Input.action_press("jump")
	await wait_physics_frames(10)
	Input.action_release("jump")
	assert_gt(player.global_position.y, ground + 0.5)
	await wait_physics_frames(80)
	assert_true(player.is_on_floor())


func test_cannot_jump_again_in_mid_air() -> void:
	Input.action_press("jump")
	await wait_physics_frames(3)
	Input.action_release("jump")
	await wait_physics_frames(10)
	assert_false(player.is_on_floor())
	var rising := player.velocity.y
	Input.action_press("jump")
	await wait_physics_frames(3)
	assert_lt(player.velocity.y, rising, "still slowing down, not relaunched")


func test_mouse_turns_the_player_and_forward_follows() -> void:
	_move_mouse(Vector2(-PI / 2 / player.MOUSE_SENSITIVITY, 0)) # a quarter turn left
	var start := player.global_position
	await _hold("move_forward", 60)
	assert_lt(player.global_position.x, start.x - 3.0, "forward is now left")
	assert_almost_eq(player.global_position.z, start.z, 0.1)


func test_mouse_tilts_the_camera_up_to_a_limit() -> void:
	_move_mouse(Vector2(0, 100))
	assert_almost_eq(player.camera.rotation.x, -0.2, 0.001, "mouse down looks down")
	_move_mouse(Vector2(0, 5000))
	assert_almost_eq(player.camera.rotation.x, -player.MAX_PITCH, 0.001)
	_move_mouse(Vector2(0, -9000))
	assert_almost_eq(player.camera.rotation.x, player.MAX_PITCH, 0.001)
	assert_eq(player.rotation.y, 0.0, "tilting doesn't turn")


func test_escape_frees_the_mouse_and_a_click_takes_it_back() -> void:
	var escape := InputEventKey.new()
	escape.physical_keycode = KEY_ESCAPE
	escape.pressed = true
	player.get_viewport().push_input(escape)
	assert_false(player.mouse_captured)
	_move_mouse(Vector2(100, 100))
	assert_eq(player.rotation.y, 0.0)
	assert_eq(player.camera.rotation.x, 0.0)

	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	player.get_viewport().push_input(click)
	assert_true(player.mouse_captured)
	_move_mouse(Vector2(100, 0))
	assert_almost_eq(player.rotation.y, -0.2, 0.001)


func _move_mouse(relative: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.relative = relative
	player.get_viewport().push_input(motion)


func test_hud_shows_the_values() -> void:
	body.stamina = 40.0
	body.smell.sweat = 11.4
	body.smell.flowers = 1 # hides 5 of it
	await wait_process_frames(2)
	var hud := main.get_node("HUD")
	assert_almost_eq(hud.stamina_bar.value, 40.0, 3.0)
	assert_string_contains(hud.scent_label.text, "6.4")
	assert_false(hud.winded_label.visible)
	body.winded = true
	body.stamina = 0.0
	await wait_process_frames(2)
	assert_true(hud.winded_label.visible)


func test_the_player_is_smelled_where_they_stand() -> void:
	assert_eq(main.scent.smell_at(player.global_position).strongest, "", "clean")
	body.smell.sweat = 10.0
	player.global_position += Vector3(8, 0, 0)
	await wait_physics_frames(2)
	var smelled: Dictionary = main.scent.smell_at(player.global_position + Vector3(2, 0, 0))
	assert_eq(smelled.strongest, "player")
	assert_almost_eq(smelled.position.distance_to(player.global_position), 0.0, 0.1)


func test_the_game_runs_and_saves_the_scent_field() -> void:
	var corpse: String = main.scent.add_source("corpse", Vector3.ZERO)
	main.scent.wind = Vector2.ZERO
	var fresh: float = main.scent.reach(corpse, Vector3.RIGHT)
	await wait_physics_frames(30)
	main.scent.wind = Vector2.ZERO # compare in still air
	assert_gt(main.scent.reach(corpse, Vector3.RIGHT), fresh, "it rots")
	assert_has(main.sim.to_dict()["systems"]["scent"]["sources"], corpse)
