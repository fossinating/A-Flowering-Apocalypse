extends GutTest
# The real game's buildings hold scent in.


func test_the_games_buildings_hold_scent_in() -> void:
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	main.start_seed = 1
	add_child_autofree(main)
	await wait_physics_frames(5)
	var terrain: Terrain = main.get_node("Terrain")
	var scent: ScentField = main.scent
	scent.wind_drifts = false
	scent.wind = Vector2.ZERO
	assert_eq(scent.world, terrain.map)

	var fire := scent.add_source("cooking_fire", terrain.map.spawn_point())
	assert_almost_eq(scent.reach(fire, Vector3.RIGHT), 30.0, 0.001, "in the wild")
	scent.remove(fire)
	var cottages := terrain.map.buildings.filter(func(b: Building) -> bool: return b.template == "cottage")
	fire = scent.add_source("cooking_fire", cottages[0].position)
	var held := 0
	for offset in scent.outline(fire):
		held += int(offset.length() < 25.0)
	assert_gt(held, 48, "less far most of the way round")

	var saved: Dictionary = main.sim.to_dict()
	saved["world_seed"] = 2
	assert_eq(main.sim.from_dict(saved), OK)
	await wait_physics_frames(3)
	assert_eq(terrain.map.world_seed, 2)
	assert_eq(scent.world, terrain.map, "after a load too")
