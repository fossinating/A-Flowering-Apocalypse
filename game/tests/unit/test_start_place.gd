extends GutTest
# The start option that puts you in a hamlet, town or city, and what F3 says
# about where you are.

var main: Node3D


func _start(at: String) -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.start_seed = 1
	main.start_at = at
	add_child_autofree(main)
	await wait_physics_frames(20)


func _map() -> WorldMap:
	return main.get_node("Terrain").map


func test_you_can_start_in_each_size_of_settlement(at: String = use_parameters(["hamlet", "town", "city"])) -> void:
	await _start(at)
	var player: Player = main.get_node("Player")
	var here := player.global_position
	var settlement := _map().nearest_settlement(here)
	assert_eq(settlement.size_name(), at)
	assert_lt(Vector2(here.x - settlement.position.x, here.z - settlement.position.z).length(), settlement.radius)
	assert_lt(_map().road_distance[_map().cell_at(here.x, here.z)], WorldMap.ROAD_HALF_WIDTH, "on a street")
	assert_null(_map().building_at(here))
	assert_true(player.is_on_floor())
	assert_almost_eq(here.y, _map().height_at(here.x, here.z), 0.3)


func test_the_command_line_picks_the_place() -> void:
	await _start("")
	assert_lt(main.get_node("Player").global_position.distance_to(_map().spawn_point()), 1.0, "in the wild unless asked")
	assert_eq(main.pick_place(PackedStringArray(["--seed=3", "--at=town"])), "town")
	assert_eq(main.pick_place(PackedStringArray(["--seed=3"])), "")


func test_the_overlay_names_district_building_and_room() -> void:
	await _start("city")
	var overlay := main.get_node("ScentOverlay")
	overlay.on = true
	var player: Player = main.get_node("Player")
	var label: Label = overlay.get_node("%InsideLabel")
	for building in _map().buildings:
		if building.template != "hospital":
			continue
		var room := building.rooms[0]
		var middle := room.rect.get_center()
		player.global_position = building.transform() * Vector3(middle.x, 1, middle.y)
		await wait_physics_frames(2)
		await wait_process_frames(2)
		assert_string_contains(label.text, "Hospital district")
		assert_string_contains(label.text, building.plan().name)
		assert_string_contains(label.text, room.type.replace("_", " "))
		break
	player.global_position = _map().spawn_point() + Vector3.UP
	await wait_process_frames(3)
	assert_false(label.visible, "nothing to name in the wild")
