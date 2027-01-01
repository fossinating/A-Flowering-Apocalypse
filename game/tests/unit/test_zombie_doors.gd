extends GutTest
# Zombies and shut doors in the real game scene.

var main: Node3D
var player: Player
var doors: Doors
var terrain: Terrain
var key: Vector2i
var inside: Vector3
var outside: Vector3


func before_all() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.start_seed = 1
	main.start_at = "town"
	add_child(main)
	main.scent.wind_drifts = false
	player = main.get_node("Player")
	terrain = main.get_node("Terrain")
	doors = main.doors
	key = Doors.NOWHERE
	for k in doors.all_keys(): # a shed: one room and one door
		if doors.building(k).template == "shed" and (key == Doors.NOWHERE
				or doors.middle(k).distance_to(player.position) < doors.middle(key).distance_to(player.position)):
			key = k
	inside = doors.middle(key) - doors.facing(key) * 2.2
	outside = doors.middle(key) + doors.facing(key) * 4.0
	outside = terrain.map.on_ground(outside)
	player.position = inside + Vector3.UP * 0.1
	player.set_physics_process(false)
	await wait_physics_frames(60)
	terrain.paths.finish(60.0)
	await wait_physics_frames(60)


func before_each() -> void:
	main.zombies.minds.clear()
	player.body.smell.sweat = 0.0
	player.position = inside + Vector3.UP * 0.1
	await wait_physics_frames(3)


func after_all() -> void:
	main.free()


func _zombie_at(at: Vector3) -> Zombie:
	main.zombies.add(at)
	await wait_physics_frames(3)
	return main.zombie_nodes.values()[0]


func _is_in(zombie: Zombie) -> bool:
	return doors.building(key).room_at(zombie.global_position) != null


func test_one_after_you_breaks_through_a_shut_door() -> void:
	doors.put(key, Doors.Leaf.SHUT)
	player.body.smell.sweat = 60.0
	var zombie := await _zombie_at(outside)
	await wait_seconds(6.0)
	assert_eq(doors.leaf(key), Doors.Leaf.SHUT, "it takes a while")
	assert_false(_is_in(zombie))
	assert_true(await wait_until(func() -> bool: return doors.leaf(key) == Doors.Leaf.NONE, 12.0), "broken")
	assert_true(await wait_until(func() -> bool: return _is_in(zombie), 6.0), "in")
	assert_eq(main.pack.items.size(), 0, "you get nothing for it")


func test_a_barricade_holds_longer() -> void:
	doors.put(key, Doors.Leaf.SHUT, true)
	player.body.smell.sweat = 60.0
	var zombie := await _zombie_at(outside)
	await wait_seconds(15.0)
	assert_true(doors.barricaded(key))
	assert_true(await wait_until(func() -> bool: return not doors.blocks(key), 30.0))
	assert_true(await wait_until(func() -> bool: return _is_in(zombie), 6.0))


func test_you_are_not_safe_right_behind_the_door() -> void:
	doors.put(key, Doors.Leaf.SHUT)
	player.position = doors.middle(key) - doors.facing(key) * 0.5 + Vector3.UP * 0.1
	player.body.smell.sweat = 30.0
	await _zombie_at(outside)
	assert_true(await wait_until(func() -> bool: return doors.leaf(key) == Doors.Leaf.NONE, 20.0))


func test_one_that_smells_nothing_leaves_doors_alone() -> void:
	doors.put(key, Doors.Leaf.SHUT)
	var zombie := await _zombie_at(outside)
	for i in 30:
		zombie.mind.target = inside # wandering into it
		await wait_seconds(0.3)
	assert_eq(zombie.mind.state, ZombieMind.State.WANDER)
	assert_false(_is_in(zombie))
	assert_false(doors.hit(key, Doors.DOOR_HEALTH - 1.0), "not a scratch")


func test_an_open_door_lets_it_straight_in() -> void:
	doors.put(key, Doors.Leaf.OPEN)
	player.body.smell.sweat = 60.0
	var zombie := await _zombie_at(outside)
	assert_true(await wait_until(func() -> bool: return _is_in(zombie), 5.0))
	assert_eq(doors.leaf(key), Doors.Leaf.OPEN)
