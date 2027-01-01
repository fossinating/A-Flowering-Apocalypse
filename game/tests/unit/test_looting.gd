extends GutTest
# Searching containers in the real game scene, with its keys.

var main: Node3D
var player: Player
var looter: Looter
var containers: Containers


var _start: Vector3


# One world for all of them: making it takes a second or two.
func before_all() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.start_seed = 1
	main.start_at = "town"
	add_child(main)
	player = main.get_node("Player")
	player.set_physics_process(false) # stays where it's put
	looter = main.get_node("Looter")
	containers = main.containers
	_start = player.position


func before_each() -> void:
	player.position = _start
	player.mouse_captured = true
	looter.close()
	containers.from_dict({"left": {}})
	main.pack.items.clear()
	await wait_physics_frames(2)


func after_all() -> void:
	main.free()


# One with at least `most` things in it, in the town.
func _find(kind: String, least: int, most := 99) -> Vector3i:
	for key in containers.all_keys():
		var building := containers.world.buildings[key.x]
		if containers.furniture(key).kind == kind and building.position.distance_to(player.position) < 100.0:
			var things := _count(containers.contents(key))
			if things >= least and things <= most:
				return key
	fail_test("no %s to search" % kind)
	return Containers.NOWHERE


func _count(inside: Dictionary) -> int:
	return inside.values().reduce(func(a: int, b: int) -> int: return a + b, 0)


# In front of a container (or `away` metres off), with their eyes on it.
func _face(key: Vector3i, away := 0.8) -> void:
	var item := containers.furniture(key)
	var at := containers.world.buildings[key.x].transform()
	var middle := at * Vector3(item.position.x, item.size().y / 2, item.position.y)
	var own: Vector3 = Furniture.kinds()[item.kind].size
	var front := at.basis * Basis(Vector3.UP, item.turns * PI / 2) * Vector3.BACK
	player.position = Vector3(middle.x, at.origin.y, middle.z) + front * (own.z / 2 + away)
	player.look_at(Vector3(middle.x, player.position.y, middle.z))
	player.camera.rotation = Vector3.ZERO
	player.camera.look_at(middle)
	await wait_physics_frames(4)
	await wait_process_frames(2)


func _press(key: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.pressed = down
		get_viewport().push_input(event)
	await wait_process_frames(2)


func _wheel(button: MouseButton) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = true
	get_viewport().push_input(event)
	await wait_process_frames(2)


func _prompt() -> String:
	var label: Label = looter.get_node("%Prompt")
	return label.text if label.is_visible_in_tree() else ""


func _panel() -> String:
	var panel: Control = looter.get_node("%Panel")
	return looter.get_node("%Title").text + "\n" + looter.get_node("%List").get_parsed_text() if panel.is_visible_in_tree() else ""


func test_a_prompt_names_what_you_look_at() -> void:
	assert_eq(_prompt(), "", "nothing in the street")
	await _face(_find("fridge", 1))
	assert_string_contains(_prompt(), "Fridge")
	assert_string_contains(_prompt(), "E")
	assert_eq(_panel(), "", "closed until you open it")


func test_you_have_to_be_close() -> void:
	var key := _find("fridge", 1)
	await _face(key, 1.4)
	assert_string_contains(_prompt(), "Fridge")
	await _face(key, 3.0) # another container may be nearer there
	assert_false(_prompt().contains("Fridge"))
	await _press(KEY_E)
	assert_false(_panel().contains("Fridge"))


func test_opening_shows_everything_inside() -> void:
	var key := _find("shelf", 3)
	await _face(key)
	await _press(KEY_E)
	assert_string_contains(_panel(), "Shelf")
	for id in containers.contents(key):
		assert_string_contains(_panel(), Item.kinds()[id].name)
	assert_eq(main.pack.items.size(), 0, "opening isn't taking")


func test_e_takes_the_picked_thing() -> void:
	var key := Containers.NOWHERE
	for other in containers.all_keys():
		if containers.contents(other).size() > 1 and containers.furniture(other).kind == "shelf" \
				and containers.world.buildings[other.x].position.distance_to(player.position) < 100.0:
			key = other
			break
	assert_ne(key, Containers.NOWHERE)
	var ids := containers.contents(key).keys()
	var before := _count(containers.contents(key))
	await _face(key)
	await _press(KEY_E)
	await _wheel(MOUSE_BUTTON_WHEEL_DOWN)
	await _press(KEY_E)
	assert_eq(main.pack.items, {ids[1]: 1} as Dictionary[String, int], "the second in the list")
	assert_eq(_count(containers.contents(key)), before - 1)
	await _wheel(MOUSE_BUTTON_WHEEL_UP)
	await _press(KEY_E)
	assert_eq(main.pack.items.get(ids[0]), 1, "then the first")


func test_r_takes_everything_and_it_stays_empty() -> void:
	var key := _find("shelf", 3)
	var inside := containers.contents(key).duplicate()
	await _face(key)
	await _press(KEY_R)
	assert_eq(main.pack.items.size(), 0, "not before it's open")
	await _press(KEY_E)
	await _press(KEY_R)
	assert_eq(main.pack.items, inside)
	assert_string_contains(_panel(), "Empty")
	await _press(KEY_E)
	assert_eq(_panel(), "", "nothing left, so E closes it")
	assert_string_contains(_prompt(), "empty")


# Opening one that had nothing in it counts as having seen it's empty.
func test_one_that_was_empty_all_along_says_so_once_opened() -> void:
	await _face(_find("shelf", 0, 0))
	assert_string_contains(_prompt(), "Search")
	await _press(KEY_E)
	assert_string_contains(_panel(), "Empty")
	await _press(KEY_E)
	assert_string_contains(_prompt(), "empty")


func test_walking_away_closes_it() -> void:
	var key := _find("fridge", 1)
	await _face(key)
	await _press(KEY_E)
	assert_ne(_panel(), "")
	player.position += player.basis.z * 3.0
	await wait_physics_frames(3)
	await wait_process_frames(2)
	assert_eq(_panel(), "")


func test_esc_closes_it_and_keeps_the_mouse() -> void:
	await _face(_find("fridge", 1))
	await _press(KEY_E)
	await _press(KEY_ESCAPE)
	assert_eq(_panel(), "")
	assert_true(player.mouse_captured)
	await _press(KEY_ESCAPE)
	assert_false(player.mouse_captured, "the next one frees the mouse")


func test_you_cannot_search_through_a_wall() -> void:
	# From behind: every container against a wall has one between.
	var key := _find("fridge", 1)
	await _face(key)
	assert_ne(_prompt(), "")
	await _face(key, -2.2)
	assert_eq(_prompt(), "")


func test_a_bed_is_not_a_container() -> void:
	for b in containers.world.buildings.size():
		var building := containers.world.buildings[b]
		if building.position.distance_to(player.position) > 100.0:
			continue
		for r in building.rooms.size():
			for f in building.rooms[r].furniture.size():
				if building.rooms[r].furniture[f].kind == "bed":
					await _face(Vector3i(b, r, f))
					assert_eq(_prompt(), "")
					return
	fail_test("no bed")


# Errors fail the test: a zombie isn't the kind of body a building is.
func test_looking_at_a_zombie_up_close_is_fine() -> void:
	await _face(_find("fridge", 1))
	assert_ne(_prompt(), "")
	var body := CharacterBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = SphereShape3D.new()
	shape.shape.radius = 0.1
	body.add_child(shape)
	main.add_child(body)
	body.global_position = player.camera.global_position - player.camera.global_basis.z * 0.5
	await wait_physics_frames(3)
	await wait_process_frames(2)
	assert_eq(_prompt(), "", "it's in the way")
	body.free()


func test_looted_containers_and_pack_survive_a_load() -> void:
	var key := _find("shelf", 3)
	var saved: Dictionary = main.sim.to_dict()
	await _face(key)
	await _press(KEY_E)
	await _press(KEY_R)
	var looted: Dictionary = main.sim.to_dict()
	assert_eq(main.sim.from_dict(saved), OK)
	assert_gt(_count(containers.contents(key)), 2)
	assert_eq(main.pack.items.size(), 0)
	assert_eq(main.sim.from_dict(looted), OK)
	assert_eq(_count(containers.contents(key)), 0)
	assert_gt(main.pack.items.size(), 0)


func test_the_test_maps_still_run_without_containers() -> void:
	var field: Node3D = load("res://scenes/maps/field.tscn").instantiate()
	add_child_autofree(field)
	await wait_physics_frames(3)
	assert_eq(field.pack.items.size(), 0)
