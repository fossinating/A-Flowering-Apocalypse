extends GutTest
# Buildings in the real game scene: you walk in through the doors, walls and
# furniture stop you, and they load around you.

const AT_ONCE := 5 # physics frames

var main: Node3D
var player: Player
var terrain: Terrain
var map: WorldMap


func before_all() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.start_seed = 1
	add_child(main)
	player = main.get_node("Player")
	terrain = main.get_node("Terrain")
	map = terrain.map
	for key: Vector2i in main.doors.all_keys(): # test_door_use.gd tries the shut ones
		if main.doors.leaf(key) == Doors.Leaf.SHUT:
			main.doors.toggle(key)
	# The same physics steps, only sooner.
	Engine.time_scale = 4
	Engine.physics_ticks_per_second = 240
	Engine.max_physics_steps_per_frame = 32


func after_all() -> void:
	Engine.time_scale = 1
	Engine.physics_ticks_per_second = 60
	Engine.max_physics_steps_per_frame = 8
	main.free()


func after_each() -> void:
	Input.action_release("move_forward")


# The first building made from each template.
func _one_of_each() -> Array[Building]:
	var found: Dictionary[String, Building] = {}
	for building in map.buildings:
		if not found.has(building.template):
			found[building.template] = building
	return found.values()


func _walk(from: Vector3, towards: Vector3, frames: int) -> void:
	player.global_position = from
	player.velocity = Vector3.ZERO
	player.basis = Basis.looking_at((towards - from) * Vector3(1, 0, 1))
	await wait_physics_frames(AT_ONCE)
	Input.action_press("move_forward")
	await wait_physics_frames(frames)
	Input.action_release("move_forward")


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = [player.get_rid()]
	return player.get_world_3d().direct_space_state.intersect_ray(query)


func test_every_template_stands_somewhere_in_world_1() -> void:
	assert_eq(_one_of_each().size(), BuildingTemplate.all().size())


func test_you_can_walk_in_through_every_way_in() -> void:
	for building in _one_of_each():
		for way in building.ways_in():
			var inward := way - building.position
			# ways_in is a metre outside, so its wall is the nearest edge.
			var inside := _nearest_inside(building, way)
			inward = (inside - way) * Vector3(1, 0, 1)
			await _walk(way - inward.normalized() * 1.0 + Vector3.UP * 0.5, inside, 50)
			var where := "%s %d, in at %s" % [building.template, building.turns, way]
			assert_eq(map.building_at(player.global_position), building, where)
			assert_not_null(building.room_at(player.global_position), where)
			assert_almost_eq(player.global_position.y, building.position.y, 0.05, where + ": on its floor")


func _nearest_inside(building: Building, outside: Vector3) -> Vector3:
	var area := building.footprint().grow(-1.0)
	return Vector3(clampf(outside.x, area.position.x, area.end.x), building.position.y, clampf(outside.z, area.position.y, area.end.y))


func test_walls_and_windows_stop_you() -> void:
	var tried := {}
	for building in _one_of_each():
		var plan := building.plan()
		for opening: BuildingTemplate.Opening in [BuildingTemplate.Opening.NONE, BuildingTemplate.Opening.WINDOW]:
			for wall in plan.walls:
				if wall.opening == opening and wall.along_x and wall.at.y == plan.size.y: # at the front
					var at := plan.corner(wall.at) + Vector2(1.0, 1.5)
					var from := building.transform() * Vector3(at.x, 0.5, at.y)
					var to := building.transform() * Vector3(at.x, 0.5, at.y - 2)
					await _walk(from, to, 50)
					var where := "%s, %s" % [building.template, BuildingTemplate.Opening.find_key(opening)]
					assert_false(building.footprint().has_point(Vector2(player.global_position.x, player.global_position.z)), where)
					tried[opening] = tried.get(opening, 0) + 1
					break
	assert_gt(tried[BuildingTemplate.Opening.NONE], 10)
	assert_gt(tried[BuildingTemplate.Opening.WINDOW], 5)


func test_furniture_is_solid_and_there_is_a_ceiling() -> void:
	for building in _one_of_each():
		player.global_position = building.position + Vector3.UP * 100
		await wait_physics_frames(AT_ONCE)
		var missing := 0
		for room in building.rooms:
			for item in room.furniture:
				var above := building.transform() * Vector3(item.position.x, building.plan().height - 0.1, item.position.y)
				var hit := _ray(above, above + Vector3.DOWN * 10)
				missing += int(not hit or absf(hit.position.y - building.position.y - item.size().y) > 0.02)
			var middle := room.rect.get_center()
			var floor_there := building.transform() * Vector3(middle.x, building.plan().height - 0.3, middle.y)
			var ceiling := _ray(floor_there, floor_there + Vector3.UP * 50)
			missing += int(not ceiling or absf(ceiling.position.y - building.position.y - building.plan().height) > 0.02)
		assert_eq(missing, 0, building.template)


# Taller buildings are closed above the ground floor.
func test_a_building_is_as_tall_as_its_storeys() -> void:
	for building in _one_of_each():
		player.global_position = building.position + Vector3.UP * 100
		await wait_physics_frames(AT_ONCE)
		var high := building.position + Vector3(0.3, 90, 0.3)
		var hit := _ray(high, high + Vector3.DOWN * 100)
		assert_gt(hit.position.y - building.position.y, building.storeys * building.plan().height - 0.01, building.template)


func test_buildings_load_around_you_and_unload_behind() -> void:
	var views := terrain.buildings
	var city := map.settlements[0]
	player.global_position = city.position + Vector3.UP * 60
	await wait_physics_frames(AT_ONCE)
	var near := 0
	for building in map.buildings:
		if building.position.distance_to(city.position) < 40:
			near += 1
			assert_true(views.shown.has(building), "%s is there at once" % building.template)
	assert_gt(near, 2)
	for i in 300:
		player.global_position = city.position + Vector3.UP * 60
		player.velocity = Vector3.ZERO
		await wait_physics_frames(1)
	for number in map.buildings.size():
		if map.buildings[number].settlement == 0:
			assert_true(views.shown.has(map.buildings[number]), "the whole city")
	player.global_position = -city.position
	await wait_physics_frames(300)
	for building in views.shown:
		assert_ne(building.settlement, 0, "left behind")
	assert_eq(views.get_child_count(), views.shown.size())


func _within(world: WorldMap, place: Vector3, metres: float) -> Array[Building]:
	return world.buildings.filter(func(b: Building) -> bool:
		return Vector2(b.position.x - place.x, b.position.z - place.z).length() < metres)


# As when a save from another world is loaded, with the player staying put: a
# place where both worlds have buildings.
func test_another_world_replaces_the_buildings() -> void:
	var views := terrain.buildings
	var other := WorldGenerator.generate(2)
	var place := Vector3.ZERO
	var most := 0
	for settlement in map.settlements:
		var both := mini(_within(map, settlement.position, 300).size(), _within(other, settlement.position, 300).size())
		if both > most:
			most = both
			place = settlement.position
	assert_gt(most, 10)
	place.y = 100
	player.set_physics_process(false)
	player.global_position = place
	await wait_physics_frames(AT_ONCE)
	assert_gt(views.shown.size(), 0)
	assert_lt(views.shown.size(), _within(map, place, 300).size(), "some are still waiting")

	var saved: Dictionary = main.sim.to_dict()
	saved["world_seed"] = 2
	assert_eq(main.sim.from_dict(saved), OK)
	await wait_physics_frames(200)
	assert_eq(terrain.map.world_seed, 2)
	for building in _within(terrain.map, place, 300):
		assert_true(views.shown.has(building), "the new world's are there")
	var old := 0
	for building in views.shown:
		old += int(building not in terrain.map.buildings)
	assert_eq(old, 0, "none of the old world's are left, or turn up later")
	assert_eq(views.get_child_count(), views.shown.size())

	player.set_physics_process(true)
	saved["world_seed"] = 1 # for any test after this one
	main.sim.from_dict(saved)
	await wait_physics_frames(2)
	map = terrain.map
