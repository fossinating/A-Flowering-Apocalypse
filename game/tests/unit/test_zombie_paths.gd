extends GutTest
# The walking map zombies get round settlements by (ZombiePaths), on world 1.

var map: WorldMap
var paths: ZombiePaths


func before_all() -> void:
	map = WorldGenerator.generate(1)


func before_each() -> void:
	paths = ZombiePaths.new()
	add_child_autofree(paths)
	paths.map = map


func _nav() -> RID:
	return paths.get_world_3d().navigation_map


# The first building made from each template.
func _one_of_each() -> Array[Building]:
	var found: Dictionary[String, Building] = {}
	for building in map.buildings:
		if not found.has(building.template):
			found[building.template] = building
	return found.values()


# Straight out from the building at one of its ways in.
func _outward(building: Building, way: Vector3) -> Vector3:
	var area := building.footprint()
	var nearest := Vector2(way.x, way.z).clamp(area.position, area.end)
	return Vector3(way.x - nearest.x, 0, way.z - nearest.y).normalized()


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _path(from: Vector3, to: Vector3) -> PackedVector3Array:
	return NavigationServer3D.map_get_path(_nav(), from, to, true)


func _reaches(from: Vector3, to: Vector3) -> bool:
	var path := _path(from, to)
	return not path.is_empty() and _flat(path[0], from) < 0.5 and _flat(path[-1], to) < 0.3


# Loads the ground round a building, and waits (in real time: the map is put
# together on other threads) until there's a way from outside it to its door and
# the new tiles are joined up: a building can lie across tiles. That takes the
# navigation server two rebuilds of the map, 0.15 s each with a city loaded. If no
# tile was new there are none, so a map that's still for a second will do too.
func _load_at(building: Building) -> Vector3:
	var first := NavigationServer3D.map_get_iteration_id(_nav())
	paths.load_around(building.position)
	paths.finish(40.0)
	var way := building.ways_in()[0]
	var outside := way + _outward(building, way) * 2.0
	var version := first
	var changed := Time.get_ticks_msec() # when the map last did
	for i in 1000:
		await wait_physics_frames(1)
		var now := NavigationServer3D.map_get_iteration_id(_nav())
		if now != version:
			version = now
			changed = Time.get_ticks_msec()
		var joined := now >= first + 2 or Time.get_ticks_msec() - changed > 1000
		if joined and _reaches(outside, way):
			return outside
		OS.delay_msec(10)
	fail_test("no way to the door of the %s at %s" % [building.template, building.position])
	return outside


func test_every_room_and_way_in_can_be_reached() -> void:
	var buildings := _one_of_each()
	assert_eq(buildings.size(), BuildingTemplate.all().size(), "barns, churches and all")
	for building in buildings:
		var outside: Vector3 = await _load_at(building)
		for way in building.ways_in():
			assert_true(_reaches(outside, way), "%s, way in at %s" % [building.template, way])
		for room in building.rooms:
			var middle := room.rect.get_center()
			var there := NavigationServer3D.map_get_closest_point(_nav(), building.transform() * Vector3(middle.x, 0, middle.y))
			var where := "%s, %s at %s" % [building.template, room.type, there]
			assert_eq(building.room_at(there), room, where + ": floor to stand on")
			assert_true(_reaches(outside, there), where)


func test_a_route_goes_round_a_building_across_tiles() -> void:
	# A house with a tile seam between its two sides.
	var house: Building = null
	var from := Vector3.ZERO
	var to := Vector3.ZERO
	for building in map.buildings:
		if building.template != "house" or building.turns % 2 != 0:
			continue
		var out := building.footprint().size.x / 2 + 3.0
		from = map.on_ground(building.position + Vector3.LEFT * out)
		to = map.on_ground(building.position + Vector3.RIGHT * out)
		if ZombiePaths.tile_of(from) != ZombiePaths.tile_of(to):
			house = building
			break
	assert_not_null(house)
	await _load_at(house)
	assert_true(_reaches(from, to), "%s" % [_path(from, to)])
	var path := _path(from, to)
	var inside := 0
	var longest := 0.0
	for i in path.size() - 1:
		for step in 101:
			var at := path[i].lerp(path[i + 1], step / 100.0)
			inside += int(house.footprint().has_point(Vector2(at.x, at.z)))
		longest += _flat(path[i], path[i + 1])
	assert_eq(inside, 0, "never through it")
	assert_gt(longest, _flat(from, to) + 1.0, "round it")


func test_it_is_made_in_the_background_nearest_first() -> void:
	var at := map.settlements[0].position
	paths.load_around(at)
	assert_eq(paths.regions.size(), 0, "nothing made yet")
	assert_eq(paths.making().size(), ZombiePaths.AT_ONCE)
	assert_has(paths.making(), ZombiePaths.tile_of(at))
	assert_false(paths.covers(at))
	assert_true(await wait_until(func() -> bool:
		OS.delay_msec(10) # it's made in real time, on other threads
		paths.load_around(at)
		return paths.covers(at), 20.0))
	assert_eq(paths.settlement_at(at), 0)


func test_it_is_dropped_when_you_leave() -> void:
	var city := map.settlements[0]
	paths.load_around(city.position)
	paths.finish(60.0)
	assert_true(paths.covers(city.position))
	paths.load_around(city.position + Vector3.RIGHT * (ZombiePaths.UNLOAD_BEYOND + 100.0))
	assert_false(paths.covers(city.position))


func test_a_new_world_drops_everything_even_what_is_half_made() -> void:
	var at := map.settlements[0].position
	paths.load_around(at)
	paths.finish(40.0)
	paths.load_around(at) # starts the next ones
	assert_gt(paths.making().size(), 0)
	paths.map = WorldGenerator.generate(2, 512)
	await wait_seconds(1.0)
	assert_eq(paths.regions.size(), 0)
	assert_eq(paths.get_child_count(), 0)


func test_open_country_is_not_covered() -> void:
	var spawn := map.spawn_point()
	paths.load_around(spawn)
	paths.finish()
	assert_false(paths.covers(spawn))
	assert_eq(paths.settlement_at(spawn), -1)
