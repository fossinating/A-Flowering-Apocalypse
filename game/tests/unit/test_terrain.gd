extends GutTest
# The generated world in the real game scene: you can stand on it, it loads
# around you, and it is what the map says.

var main: Node3D
var player: Player
var terrain: Terrain


func before_each() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.start_seed = 1
	add_child_autofree(main)
	player = main.get_node("Player")
	terrain = main.get_node_or_null("Terrain")
	await wait_physics_frames(20)


func after_each() -> void:
	Input.action_release("move_forward")


func _ground_under(x: float, z: float) -> float:
	var query := PhysicsRayQueryParameters3D.create(Vector3(x, 200, z), Vector3(x, -50, z))
	query.exclude = [player.get_rid()]
	var hit := player.get_world_3d().direct_space_state.intersect_ray(query)
	return hit.position.y if hit else -999.0


func test_you_start_standing_at_the_spawn_point() -> void:
	var spawn := terrain.map.spawn_point()
	assert_true(player.is_on_floor())
	assert_almost_eq(player.global_position.x, spawn.x, 0.5)
	assert_almost_eq(player.global_position.z, spawn.z, 0.5)
	assert_almost_eq(player.global_position.y, spawn.y, 0.3)


# Every 1.7 m, so between grid points and across the seams between chunks.
func test_the_ground_is_where_the_map_says() -> void:
	var worst := 0.0
	for i in range(-40, 41):
		var x := player.global_position.x + i * 1.7
		var z := player.global_position.z + i * 0.9
		worst = maxf(worst, absf(_ground_under(x, z) - terrain.map.height_at(x, z)))
	assert_lt(worst, 0.02)


func test_ground_is_drawn_where_it_is_solid() -> void:
	var at := player.global_position
	var chunk: Node3D = terrain.chunks[terrain.chunk_at(at)]
	var mesh: Mesh = chunk.get_node("Ground").mesh
	var off := 0
	var vertices: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for vertex in vertices:
		var point := chunk.global_position + vertex
		off += int(absf(point.y - terrain.map.height_at(point.x, point.z)) > 0.001)
	assert_eq(vertices.size(), 17 * 17)
	assert_eq(off, 0)


func test_chunks_load_ahead_and_unload_behind() -> void:
	var start := terrain.chunk_at(player.global_position)
	await wait_physics_frames(200)
	var loaded := terrain.chunks.size()
	assert_gt(loaded, 50, "all around")
	assert_true(terrain.chunks.has(start + Vector2i(3, 0)))
	player.global_position += Vector3(900, 0, 0)
	await wait_physics_frames(300)
	assert_false(terrain.chunks.has(start), "left behind")
	assert_lt(terrain.chunks.size(), loaded * 2, "they don't pile up")
	assert_eq(terrain.get_node("Chunks").get_child_count(), terrain.chunks.size())


func test_ground_is_there_at_once_after_a_jump_across_the_world() -> void:
	player.global_position = Vector3(-500, terrain.map.height_at(-500, 300) + 0.5, 300)
	await wait_physics_frames(40)
	assert_true(player.is_on_floor())
	assert_almost_eq(player.global_position.y, terrain.map.height_at(player.global_position.x, player.global_position.z), 0.3)


func test_you_cannot_leave_the_world(p: Vector3 = use_parameters([
	Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK,
])) -> void:
	var wall := terrain.map.size / 2.0 - Terrain.WALL_INSIDE_EDGE
	player.global_position = p * (wall - 4.0)
	player.basis = Basis.looking_at(p)
	Input.action_press("move_forward")
	await wait_physics_frames(180) # 12 m at walking speed, so 8 m past the wall
	assert_between(player.global_position.dot(p), wall - 1.0, wall, "stopped at the wall")
	assert_true(player.is_on_floor(), "wading")


func test_lakes_and_rivers_are_drawn_at_their_own_level() -> void:
	var map := terrain.map
	var cell := map.rivers[map.rivers.size() / 2]
	var at := map.point_of(cell)
	player.global_position = at + Vector3.UP
	await wait_physics_frames(5)
	var chunk: Node3D = terrain.chunks[terrain.chunk_at(at)]
	var found := false
	for vertex: Vector3 in chunk.get_node("Water").mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		var point := chunk.global_position + vertex
		if Vector2(point.x - at.x, point.z - at.z).length() < 0.01:
			found = true
			assert_almost_eq(point.y, map.water[cell], 0.001)
	assert_true(found, "the river has a surface")


func test_the_seed_runs_the_simulation_and_shows_on_the_overlay() -> void:
	assert_eq(terrain.map.world_seed, 1)
	assert_eq(main.sim.world_seed, 1)
	assert_string_contains(main.get_node("ScentOverlay").get_node("%WorldLabel").text, "World 1")


func test_loading_a_save_brings_back_its_world() -> void:
	var saved: Dictionary = main.sim.to_dict()
	saved["world_seed"] = 2
	assert_eq(main.sim.from_dict(saved), OK)
	await wait_physics_frames(2)
	assert_eq(terrain.map.fingerprint(), WorldGenerator.generate(2).fingerprint())
	assert_string_contains(main.get_node("ScentOverlay").get_node("%WorldLabel").text, "World 2")


func test_the_command_line_picks_the_seed() -> void:
	assert_eq(main.pick_seed(PackedStringArray(["--seed=42"])), 42)
	assert_eq(main.pick_seed(PackedStringArray(["--seed=-42"])), -42)
	assert_eq(main.pick_seed(PackedStringArray(["--seed=roses"])), "roses".hash(), "words work too")
	assert_eq(main.pick_seed(PackedStringArray()), 1, "else the scene's own")
	main.start_seed = 0
	assert_ne(main.pick_seed(PackedStringArray()), main.pick_seed(PackedStringArray()), "else a new one each time")
