extends GutTest
# The real game scene, driven through input actions.

const ACTIONS: Array[String] = ["move_forward", "move_backward", "move_left", "move_right", "sprint", "jump"]

var main: Node3D
var player: CharacterBody3D
var body: PlayerBody


func before_each() -> void:
	main = load("res://scenes/main.tscn").instantiate()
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


func _hold(action: String, frames: int) -> void:
	Input.action_press(action)
	await wait_physics_frames(frames)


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


func test_hud_shows_the_values() -> void:
	body.stamina = 40.0
	body.sweat = 6.4
	await wait_process_frames(2)
	var hud := main.get_node("HUD")
	assert_almost_eq(hud.stamina_bar.value, 40.0, 3.0)
	assert_string_contains(hud.scent_label.text, "6.4")
	assert_false(hud.winded_label.visible)
	body.winded = true
	body.stamina = 0.0
	await wait_process_frames(2)
	assert_true(hud.winded_label.visible)
