extends GutTest
# A zombie in the real test map, which has a building between it and the player.

var map: Node3D
var player: Player
var smell: BodyScent
var overlay: Node3D
var mind: ZombieMind


func before_each() -> void:
	map = load("res://scenes/maps/scent_test.tscn").instantiate()
	add_child_autofree(map)
	map.scent.wind_drifts = false
	player = map.get_node("Player")
	smell = player.body.smell
	overlay = map.get_node("ScentOverlay")
	mind = map.zombies.minds.values()[0]
	await wait_physics_frames(10) # settle on the ground


func _zombie() -> Node3D:
	return map.zombie_nodes.values()[0]


func _distance() -> float:
	return _zombie().global_position.distance_to(player.global_position)


# Up to this many seconds for something to become true.
func _until(what: Callable, seconds: float) -> bool:
	return await wait_until(what, seconds)


func _press(key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = true
	map.get_viewport().push_input(event)


func test_finds_the_sweaty_player_round_the_building() -> void:
	assert_eq(mind.state, ZombieMind.State.TRACK, "the player starts out smelly enough")
	var space := map.get_world_3d().direct_space_state
	var sight := PhysicsRayQueryParameters3D.create(_zombie().global_position + Vector3.UP, player.global_position + Vector3.UP)
	sight.exclude = [_zombie().get_rid(), player.get_rid()]
	assert_false(space.intersect_ray(sight).is_empty(), "a building is in the way")
	assert_true(await _until(func() -> bool: return _distance() < 1.5, 20.0), "ends up %.1f m away" % _distance())
	await wait_physics_frames(60)
	assert_gt(_distance(), 0.8, "stops in front of the player")


func test_loses_the_masked_player() -> void:
	await wait_seconds(2)
	var last_smelled := player.global_position
	smell.wear_perfume("strong")
	player.global_position += Vector3(20, 0, 4)
	await wait_physics_frames(15)
	assert_eq(mind.state, ZombieMind.State.SEARCH)
	assert_true(await _until(func() -> bool: return _zombie().global_position.distance_to(last_smelled) < 2.0, 20.0), "looks where it last smelled them")
	assert_true(await _until(func() -> bool: return mind.state == ZombieMind.State.WANDER, 15.0), "then gives up")
	assert_gt(_distance(), 8.0, "and never reached them")


func test_walks_facing_ahead_and_swings_its_legs() -> void:
	await wait_seconds(1)
	var zombie := _zombie()
	var leg: int = zombie.skeleton.find_bone(zombie.LEGS[0])
	var before: Quaternion = zombie.skeleton.get_bone_pose_rotation(leg)
	var from := zombie.global_position
	await wait_physics_frames(12)
	var moved := (zombie.global_position - from).normalized()
	assert_gt(moved.dot(-zombie.global_basis.z), 0.9)
	assert_false(before.is_equal_approx(zombie.skeleton.get_bone_pose_rotation(leg)))


func test_the_overlay_shows_what_the_zombie_is_after() -> void:
	_press(KEY_F3)
	await wait_physics_frames(3)
	var id: String = map.zombies.minds.keys()[0]
	assert_string_contains(overlay.marks[id].label.text, "tracking")
	var line: MeshInstance3D = overlay.marks[id].shape
	var end := 0.0
	for vertex: Vector3 in line.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		end = maxf(end, vertex.length())
	assert_almost_eq(end, _distance(), 0.5, "the line reaches the player")
	_press(KEY_6)
	await wait_physics_frames(15)
	assert_eq(smell.scent(), 0.0, "6 puts perfume on")
	assert_string_contains(overlay.marks[id].label.text, "searching")


func test_debug_keys_add_sweat_and_zombies() -> void:
	_press(KEY_8)
	assert_eq(map.zombies.minds.size(), 1, "only while the overlay is on")
	_press(KEY_F3)
	var sweat := smell.sweat
	_press(KEY_7)
	assert_almost_eq(smell.sweat, sweat + 10.0, 0.01)
	_press(KEY_8)
	await wait_physics_frames(3)
	assert_eq(map.zombie_nodes.size(), 2)
	assert_lt(map.zombie_nodes.values()[1].global_position.distance_to(player.global_position), 5.0)


func test_zombie_nodes_follow_a_loaded_game() -> void:
	var saved: Dictionary = map.sim.to_dict()
	var at: Vector3 = mind.position
	await wait_seconds(1)
	map.zombies.add(Vector3(5, 0, 14))
	await wait_physics_frames(3)
	assert_eq(map.sim.from_dict(saved), OK)
	await wait_physics_frames(3)
	assert_eq(map.zombie_nodes.size(), 1)
	assert_lt(_zombie().global_position.distance_to(at), 0.5, "back where it was saved")


func test_the_field_has_no_zombies() -> void:
	var field: Node3D = load("res://scenes/maps/field.tscn").instantiate()
	add_child_autofree(field)
	await wait_physics_frames(3)
	var keys: Label = field.get_node("ScentOverlay").get_node("%KeysLabel")
	assert_eq(field.zombies.minds.size(), 0)
	assert_false(keys.text.contains("zombie"), "no key for something that can't walk there")
