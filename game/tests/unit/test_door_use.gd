extends GutTest
# Opening, breaking and building doors and barricades in the real game scene,
# with its keys.

var main: Node3D
var player: Player
var user: DoorUser
var doors: Doors
var key: Vector2i # the front door of a house in town
var _start: Vector3


func before_all() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.start_seed = 1
	main.start_at = "town"
	add_child(main)
	main.scent.wind_drifts = false
	player = main.get_node("Player")
	user = main.get_node("DoorUser")
	doors = main.doors
	_start = player.position
	key = _nearest("house")
	player.position = doors.middle(key) + doors.facing(key) * 6.0
	await wait_physics_frames(60)


func before_each() -> void:
	player.set_physics_process(false) # stays where it's put
	player.velocity = Vector3.ZERO
	player.body.moving = false # from walking in the last test
	player.mouse_captured = true
	player.body.stamina = PlayerBody.MAX_STAMINA
	player.body.winded = false
	player.body.smell.sweat = 0.0
	main.zombies.minds.clear()
	main.pack.items.clear()
	doors.put(key, Doors.Leaf.SHUT)
	await _face()


func after_each() -> void:
	for action: String in ["move_forward"]:
		Input.action_release(action)
	_mouse(false)
	for k: Key in [KEY_B, KEY_E]:
		_key(k, false)


func after_all() -> void:
	main.free()


func _nearest(template: String) -> Vector2i:
	var found := Doors.NOWHERE
	for k in doors.all_keys():
		if doors.building(k).template == template and doors.wall(k).along_x and doors.wall(k).at.y == doors.building(k).plan().size.y and (found == Doors.NOWHERE
				or doors.middle(k).distance_to(_start) < doors.middle(found).distance_to(_start)):
			found = k
	return found


# Outside the door, looking straight at it.
func _face(away := 1.5) -> void:
	player.position = doors.middle(key) + doors.facing(key) * away
	player.basis = Basis.looking_at(-doors.facing(key))
	player.camera.rotation = Vector3.ZERO
	await _settle()


func _settle() -> void:
	await wait_physics_frames(3)
	await wait_process_frames(2)


func _key(k: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = k
	event.pressed = down
	get_viewport().push_input(event)


func _mouse(down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	get_viewport().push_input(event)


func _tap(k: Key) -> void:
	_key(k, true)
	_key(k, false)
	await _settle()


func _hold(k: Key, seconds: float) -> void:
	_key(k, true)
	await wait_seconds(seconds)
	_key(k, false)
	await _settle()


func _prompt() -> String:
	var label: Label = user.get_node("%Prompt")
	return label.text if label.is_visible_in_tree() else ""


func _zombie_in_the_doorway() -> void:
	main.zombies.add(doors.middle(key))
	await wait_physics_frames(3)
	var zombie: Zombie = main.zombie_nodes.values()[0]
	zombie.set_physics_process(false)
	zombie.global_position = doors.middle(key)
	await _settle()


# Looks away halfway, then back, with the key down all along.
func _hold_and_look_away(k: Key) -> void:
	_key(k, true)
	await wait_seconds(1.0)
	player.camera.rotation.y = PI
	await wait_seconds(1.5)
	player.camera.rotation.y = 0.0
	await wait_seconds(1.5)
	_key(k, false)
	await _settle()


# Stands at an open door, far enough off for it to shut, with a container right
# behind it, looking at both, and returns the door's key.
func _face_a_container_through_a_door() -> Vector2i:
	var containers: Containers = main.containers
	for c in containers.all_keys():
		var building := containers.world.buildings[c.x]
		if building.position.distance_to(_start) > 100.0:
			continue
		var item := containers.furniture(c)
		var target := building.transform() * Vector3(item.position.x, item.size().y / 2, item.position.y)
		for k in doors.keys_of(building):
			var middle := doors.middle(k)
			var way := Vector3(middle.x - target.x, 0, middle.z - target.z)
			if doors.wall(k).opening != BuildingTemplate.Opening.DOOR or way.length() > 2.0:
				continue
			doors.put(k, Doors.Leaf.OPEN)
			player.position = middle + way.normalized() * 0.6
			player.basis = Basis.looking_at(-way)
			player.camera.rotation = Vector3.ZERO
			player.camera.look_at(target)
			await _settle()
			# Asked of the world, not of the Looter or the DoorUser.
			var eyes := player.camera.global_position
			var ahead := -player.camera.global_basis.z
			var ray := PhysicsRayQueryParameters3D.create(eyes, eyes + ahead * Looter.REACH, 0xffffffff, [player.get_rid()])
			var hit := player.get_world_3d().direct_space_state.intersect_ray(ray)
			if hit and doors.looked_at(eyes, ahead, DoorUser.REACH) == k and containers.key_at(building, hit.position + ahead * Looter.INTO) == c:
				return k
	return Doors.NOWHERE


# Walks at the door for a while, and says whether that got them in.
func _walks_in() -> bool:
	player.set_physics_process(true)
	Input.action_press("move_forward")
	await wait_seconds(1.2)
	Input.action_release("move_forward")
	player.set_physics_process(false)
	return doors.building(key).room_at(player.position) != null


func test_e_opens_and_shuts_the_door() -> void:
	assert_string_contains(_prompt(), "Open")
	await _tap(KEY_E)
	assert_eq(doors.leaf(key), Doors.Leaf.OPEN)
	assert_string_contains(_prompt(), "Shut")
	await _tap(KEY_E)
	assert_eq(doors.leaf(key), Doors.Leaf.SHUT)


func test_a_shut_door_stops_you_and_an_open_one_does_not() -> void:
	assert_false(await _walks_in())
	doors.put(key, Doors.Leaf.OPEN)
	await _face()
	assert_true(await _walks_in())


func test_a_barricade_stops_you_even_with_the_door_open() -> void:
	doors.put(key, Doors.Leaf.OPEN, true)
	await _settle()
	assert_false(await _walks_in())


func test_you_have_to_be_near_it_and_see_it() -> void:
	await _face(3.5)
	assert_eq(_prompt(), "")
	await _tap(KEY_E)
	assert_eq(doors.leaf(key), Doors.Leaf.SHUT)
	await _face()
	player.camera.rotation.y = PI
	await _settle()
	assert_eq(_prompt(), "")


func test_holding_the_mouse_breaks_the_door_at_a_cost() -> void:
	_mouse(true)
	await wait_seconds(1.0)
	assert_eq(doors.leaf(key), Doors.Leaf.SHUT, "not at once")
	assert_lt(player.body.stamina, PlayerBody.MAX_STAMINA)
	assert_gt(player.body.smell.sweat, 0.0)
	await wait_seconds(3.0)
	_mouse(false)
	assert_eq(doors.leaf(key), Doors.Leaf.NONE)
	assert_eq(main.pack.items.get("planks", 0), Doors.DOOR_PLANKS)
	assert_true(await _walks_in())


func _clicks_to_break() -> int:
	doors.put(key, Doors.Leaf.SHUT)
	for i in range(1, 30):
		player.body.stamina = PlayerBody.MAX_STAMINA
		_mouse(true)
		_mouse(false)
		await wait_seconds(0.7)
		if doors.leaf(key) == Doors.Leaf.NONE:
			return i
	return 99


func test_a_crowbar_or_a_hammer_makes_it_half_the_hits() -> void:
	var bare := await _clicks_to_break()
	assert_lt(bare, 20)
	for tool: String in ["crowbar", "hammer"]:
		main.pack.items.clear()
		main.pack.add(tool)
		assert_eq(await _clicks_to_break(), ceili(bare / 2.0), tool)


func test_you_cannot_hit_when_winded() -> void:
	player.body.winded = true
	player.body.stamina = 0.0
	_mouse(true)
	await wait_seconds(0.5)
	assert_eq(player.body.smell.sweat, 0.0)


func test_the_click_that_takes_the_mouse_back_hits_nothing() -> void:
	player.mouse_captured = false
	_mouse(true)
	await wait_seconds(0.3)
	assert_eq(player.body.smell.sweat, 0.0)


func test_holding_b_builds_a_barricade() -> void:
	main.pack.add("planks", 2)
	main.pack.add("nails")
	await _settle()
	assert_string_contains(_prompt(), "Barricade")
	await _hold(KEY_B, 1.0)
	assert_false(doors.barricaded(key), "let go too soon")
	assert_eq(main.pack.items["planks"], 2)
	_key(KEY_B, true)
	await wait_seconds(1.0)
	assert_true(user.get_node("%Progress").is_visible_in_tree())
	await wait_seconds(1.3)
	_key(KEY_B, false)
	assert_true(doors.barricaded(key))
	assert_eq(main.pack.items.size(), 0)


func test_holding_e_takes_a_barricade_down() -> void:
	doors.put(key, Doors.Leaf.SHUT, true)
	await _settle()
	assert_string_contains(_prompt(), "Take down")
	await _tap(KEY_E)
	assert_true(doors.barricaded(key))
	await _hold(KEY_E, 2.3)
	assert_false(doors.barricaded(key))
	assert_eq(doors.leaf(key), Doors.Leaf.SHUT, "and the door stays as it was")
	assert_eq(main.pack.items, {"planks": 2} as Dictionary[String, int])


func test_an_empty_doorway_says_what_a_door_needs_and_gets_one() -> void:
	doors.put(key, Doors.Leaf.NONE)
	await _settle()
	assert_string_contains(_prompt(), "4 planks")
	await _hold(KEY_B, 2.3)
	assert_eq(doors.leaf(key), Doors.Leaf.NONE, "not without planks")
	main.pack.add("planks", 4)
	main.pack.add("nails")
	await _hold(KEY_B, 2.3)
	assert_eq(doors.leaf(key), Doors.Leaf.SHUT)


func test_a_door_does_not_shut_on_someone_in_the_doorway() -> void:
	doors.put(key, Doors.Leaf.OPEN)
	await _face(0.3)
	await _tap(KEY_E)
	assert_eq(doors.leaf(key), Doors.Leaf.OPEN)
	assert_string_contains(_prompt(), "in the way")
	await _face()
	await _zombie_in_the_doorway()
	await _tap(KEY_E)
	assert_eq(doors.leaf(key), Doors.Leaf.OPEN, "nor on a zombie")


func test_nothing_is_built_on_someone_in_the_doorway() -> void:
	var carried: Dictionary[String, int] = {"planks": 2, "nails": 1}
	main.pack.items.assign(carried)
	doors.put(key, Doors.Leaf.OPEN)
	await _face(0.3)
	await _hold(KEY_B, 2.3)
	assert_false(doors.barricaded(key))
	assert_eq(main.pack.items, carried, "and nothing is used up")
	assert_string_contains(_prompt(), "You're in the way")
	await _face()
	await _zombie_in_the_doorway()
	await _hold(KEY_B, 2.3)
	assert_false(doors.barricaded(key), "nor on a zombie")
	assert_eq(main.pack.items, carried)
	assert_string_contains(_prompt(), "Something's in the way")
	main.zombies.minds.clear()
	await _settle()
	await _hold(KEY_B, 2.3)
	assert_true(doors.barricaded(key), "once it's gone, it can be")


# The moment you need one most.
func test_a_shut_door_can_be_barricaded_with_someone_pressed_against_it() -> void:
	main.pack.add("planks", 2)
	main.pack.add("nails")
	await _zombie_in_the_doorway()
	var zombie: Zombie = main.zombie_nodes.values()[0]
	zombie.global_position = doors.middle(key) - doors.facing(key) * 0.8
	await _settle()
	zombie.move_and_collide(doors.facing(key) * 0.8) # up against the far side
	assert_lt(zombie.global_position.distance_to(doors.middle(key)), 0.5)
	await _settle()
	await _hold(KEY_B, 2.3)
	assert_true(doors.barricaded(key), "a zombie on the far side")
	main.zombies.minds.clear()
	main.pack.add("planks", 2)
	main.pack.add("nails")
	doors.put(key, Doors.Leaf.SHUT)
	await _face(0.42)
	await _hold(KEY_B, 2.3)
	assert_true(doors.barricaded(key), "you on this side")


func test_looking_away_stops_building_and_taking_down() -> void:
	main.pack.add("planks", 2)
	main.pack.add("nails")
	await _settle()
	await _hold_and_look_away(KEY_B)
	assert_false(doors.barricaded(key))
	assert_eq(main.pack.items, {"planks": 2, "nails": 1} as Dictionary[String, int])
	main.pack.items.clear()
	doors.put(key, Doors.Leaf.SHUT, true)
	await _settle()
	await _hold_and_look_away(KEY_E)
	assert_true(doors.barricaded(key))
	assert_eq(main.pack.items.size(), 0)


func test_e_is_for_the_container_when_a_door_is_in_view_too() -> void:
	var seen := await _face_a_container_through_a_door()
	if seen == Doors.NOWHERE:
		fail_test("no container to see through a door")
		return
	var looter: Looter = main.get_node("Looter")
	assert_true(looter.get_node("%Prompt").is_visible_in_tree())
	assert_eq(_prompt(), "", "only the container's prompt")
	await _tap(KEY_E)
	assert_true(looter.get_node("%Panel").is_visible_in_tree(), "it's being searched")
	assert_eq(doors.leaf(seen), Doors.Leaf.OPEN, "and the door is left alone")
	looter.close()


func test_a_wall_in_between_hides_it() -> void:
	# Along the front wall from inside the next tile, looking at the doorway edge-on.
	var side := Vector3.UP.cross(doors.facing(key))
	player.position = doors.middle(key) + side * 1.5 + doors.facing(key) * 0.5
	var look := doors.middle(key) - doors.facing(key) * 0.6 + Vector3.UP * 1.6 - (player.position + Vector3.UP * 1.6)
	player.basis = Basis.looking_at(Vector3(look.x, 0, look.z))
	player.camera.rotation = Vector3.ZERO
	await _settle()
	assert_eq(_prompt(), "")


func test_what_is_drawn_follows_a_loaded_game() -> void:
	var node := DoorNode.of(main.get_node("Terrain").buildings, key)
	assert_true(node.solid())
	doors.put(key, Doors.Leaf.OPEN)
	assert_false(node.solid())
	main.sim.from_dict(main.sim.to_dict())
	assert_false(node.solid())
	doors.from_dict({"changed": {key: [Doors.Leaf.NONE, 0.0, 50.0]}})
	assert_true(node.solid())


func test_the_outline_on_the_ground_follows_the_door() -> void:
	var fire: String = main.scent.add_source("cooking_fire", doors.middle(key) - doors.facing(key))
	var shut: PackedVector3Array = main.scent.outline(fire)
	await _tap(KEY_E)
	assert_ne(main.scent.outline(fire), shut)
	main.scent.remove(fire)
