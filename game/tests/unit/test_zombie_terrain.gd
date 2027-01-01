extends GutTest
# Zombies in the real game scene, tracking the player over the generated
# wilderness. The routes are places in world 1.

var main: Node3D
var player: Player
var terrain: Terrain
var map: WorldMap

# What happened on the last track.
var _highest := 0.0
var _chunks := {}
var _waded := false


func before_each() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.start_seed = 1
	add_child_autofree(main)
	main.scent.wind_drifts = false
	player = main.get_node("Player")
	terrain = main.get_node("Terrain")
	map = terrain.map
	_highest = -1000.0
	_chunks = {}
	_waded = false
	await wait_physics_frames(20)


func _ground(x: float, z: float) -> Vector3:
	return Vector3(x, map.height_at(x, z), z)


func _zombie() -> Zombie:
	return main.zombie_nodes.values()[0]


func _cell(point: Vector3) -> int:
	return roundi((point.z + map.size / 2.0) / WorldMap.CELL) * map.side + roundi((point.x + map.size / 2.0) / WorldMap.CELL)


func _move_player(to: Vector3) -> void:
	player.velocity = Vector3.ZERO
	player.global_position = to + Vector3.UP * 0.3


# Puts the player at `to`, smelly enough for a zombie at `from`, and the zombie
# there once the ground has loaded.
func _set_out(from: Vector3, to: Vector3) -> void:
	_move_player(to)
	player.body.smell.sweat = from.distance_to(to) * 1.3
	await wait_physics_frames(60)
	main.zombies.add(from)
	await wait_physics_frames(2)


# Whether the zombie gets to the player in time, noting what it passed on the way.
func _arrives(seconds: float) -> bool:
	return await wait_until(func() -> bool:
		var at := _zombie().global_position
		_highest = maxf(_highest, at.y)
		_chunks[terrain.chunk_at(at)] = true
		_waded = _waded or (map.is_water(_cell(at)) and at.y < map.water[_cell(at)])
		return at.distance_to(player.global_position) < 1.6, seconds)


func _where() -> String:
	return "ends at %s, %.1f m away" % [_zombie().global_position, _zombie().global_position.distance_to(player.global_position)]


func test_tracks_the_player_over_a_hill() -> void:
	var from := _ground(-380, -715)
	var to := _ground(-380, -645)
	await _set_out(from, to)
	assert_true(await _arrives(35.0), _where())
	assert_gt(_highest, maxf(from.y, to.y) + 10.0, "went over the top")
	assert_gt(_chunks.size(), 1, "across a seam")


func test_tracks_the_player_through_a_river() -> void:
	await _set_out(_ground(-537, -568), _ground(-487, -568))
	assert_true(await _arrives(25.0), _where())
	assert_true(_waded, "through the water")


func test_tracks_the_player_across_chunk_seams() -> void:
	await _set_out(_ground(-512, -593), _ground(-512, -543))
	assert_true(await _arrives(25.0), _where())
	assert_gt(_chunks.size(), 1)


# Just over 45 degrees, which the player can't walk up.
func test_climbs_the_steepest_ground() -> void:
	await _set_out(_ground(387.03, 244.78), _ground(412.97, 275.22))
	assert_true(await _arrives(25.0), _where())


func test_keeps_living_without_a_body_while_its_ground_is_unloaded() -> void:
	var spawn := map.spawn_point()
	var id: String = main.zombies.add(_ground(spawn.x - 6, spawn.z))
	var mind: ZombieMind = main.zombies.minds[id]
	await wait_physics_frames(10)
	assert_true(mind.has_body)
	_move_player(_ground(spawn.x + 900, spawn.z))
	await wait_physics_frames(300)
	assert_false(terrain.chunks.has(terrain.chunk_at(mind.position)), "its ground is gone")
	assert_eq(main.zombie_nodes.size(), 0, "and its body")
	assert_eq(main.zombies.minds.get(id), mind, "but not its mind")
	assert_false(mind.has_body)
	var was := mind.position
	assert_true(await wait_until(func() -> bool: return mind.position.distance_to(was) > 1.0, 30.0), "wanders on")
	assert_almost_eq(mind.position.y, map.height_at(mind.position.x, mind.position.z), 0.001, "over the same land")
	_move_player(spawn)
	await wait_physics_frames(60)
	assert_eq(main.zombie_nodes.size(), 1, "a body again")
	assert_true(mind.has_body)
	assert_lt(_zombie().global_position.distance_to(mind.position), 0.1)
	assert_true(_zombie().is_on_floor())


func test_key_8_adds_a_zombie_on_the_ground_in_front_of_you() -> void:
	for key: Key in [KEY_F3, KEY_8]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.pressed = true
		main.get_viewport().push_input(event)
	await wait_physics_frames(10)
	assert_eq(main.zombie_nodes.size(), 1)
	if main.zombie_nodes.is_empty():
		return
	var at := _zombie().global_position
	assert_lt(at.distance_to(player.global_position), 5.0)
	assert_almost_eq(at.y, map.height_at(at.x, at.z), 0.3)
	assert_string_contains(main.get_node("ScentOverlay/%KeysLabel").text, "zombie")


func test_zombies_follow_a_loaded_game() -> void:
	var spawn := map.spawn_point()
	var id: String = main.zombies.add(_ground(spawn.x - 6, spawn.z))
	await wait_physics_frames(10)
	var saved: Dictionary = main.sim.to_dict()
	var at: Vector3 = main.zombies.minds[id].position
	await wait_seconds(1)
	main.zombies.add(_ground(spawn.x + 6, spawn.z))
	await wait_physics_frames(3)
	assert_eq(main.sim.from_dict(saved), OK)
	await wait_physics_frames(3)
	assert_eq(main.zombie_nodes.size(), 1)
	assert_lt(_zombie().global_position.distance_to(at), 0.5, "back where it was saved")
