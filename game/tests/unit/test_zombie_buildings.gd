extends GutTest
# Zombies in the real game scene finding their way round and into the buildings
# of world 1.

var main: Node3D
var player: Player
var terrain: Terrain
var map: WorldMap

# What happened on the last track.
var _entered := false # the zombie was ever inside `_watched`
var _watched: Building


func before_all() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.start_seed = 1
	add_child(main)
	main.scent.wind_drifts = false
	player = main.get_node("Player")
	terrain = main.get_node("Terrain")
	map = terrain.map
	# Doors in the way are test_zombie_doors.gd's.
	for key: Vector2i in main.doors.all_keys():
		if main.doors.leaf(key) == Doors.Leaf.SHUT:
			main.doors.toggle(key)


func after_all() -> void:
	main.free()


func before_each() -> void:
	main.zombies.minds.clear()
	player.body.smell.sweat = 0.0
	_entered = false
	_watched = null
	await wait_physics_frames(2)


# The building of a template nearest the spawn, in a settlement of a size.
func _building(template: String, size: Settlement.Size) -> Building:
	var found: Building = null
	var spawn := map.spawn_point()
	for building in map.buildings:
		if building.template == template and map.settlements[building.settlement].size == size and (found == null
				or building.position.distance_to(spawn) < found.position.distance_to(spawn)):
			found = building
	assert_not_null(found, "a %s in a %s" % [template, Settlement.Size.find_key(size)])
	return found


# In front of its first way in, `out` metres further from the wall.
func _before_the_door(building: Building, out := 4.0) -> Vector3:
	var way := building.ways_in()[0]
	var area := building.footprint()
	var away := way - Vector3(clampf(way.x, area.position.x, area.end.x), way.y, clampf(way.z, area.position.y, area.end.y))
	return map.on_ground(way + away.normalized() * out)


# Behind it, `out` metres from the back wall. At 0 turns the back is north.
func _behind(building: Building, out := 3.0) -> Vector3:
	return map.on_ground(building.transform() * Vector3(0, 0, -building.plan().extent().y / 2 - out))


func _back_room(building: Building) -> Room:
	var back: Room = building.rooms[0]
	for room in building.rooms:
		if room.rect.get_center().y < back.rect.get_center().y:
			back = room
	return back


func _nav() -> RID:
	return player.get_world_3d().navigation_map


# Floor with room to stand, near the middle of a room.
func _in_room(building: Building, room: Room) -> Vector3:
	var middle := room.rect.get_center()
	var at := NavigationServer3D.map_get_closest_point(_nav(), building.transform() * Vector3(middle.x, 0, middle.y))
	assert_eq(building.room_at(at), room, "a place to stand in the %s" % room.type)
	return Vector3(at.x, building.position.y, at.z)


# Loads everything round a building, walking map and all.
func _go_to(building: Building) -> void:
	_stand(_before_the_door(building, 8.0))
	await wait_physics_frames(30)
	terrain.paths.finish(80.0)
	var from := _before_the_door(building)
	var door := building.ways_in()[0]
	for i in 500:
		var path := NavigationServer3D.map_get_path(_nav(), from, door, true)
		if not path.is_empty() and path[-1].distance_to(door) < 1.0 and path[0].distance_to(from) < 1.0:
			return
		OS.delay_msec(10)
		await wait_physics_frames(1)
	fail_test("no walking map at the %s" % building.template)


func _stand(at: Vector3) -> void:
	player.velocity = Vector3.ZERO
	player.global_position = at + Vector3.UP * 0.1


# The player at `to`, smelly enough for a zombie at `from`, even through a couple
# of walls, and the zombie there.
func _set_out(from: Vector3, to: Vector3) -> void:
	_stand(to)
	player.body.smell.sweat = maxf(from.distance_to(to) * 6.0, 60.0)
	await wait_physics_frames(5)
	main.zombies.add(from)
	await wait_physics_frames(3)


func _zombie() -> Zombie:
	return main.zombie_nodes.values()[0] if not main.zombie_nodes.is_empty() else null


# Nothing solid between the zombie and the player, and close enough to touch.
func _reached() -> bool:
	var zombie := _zombie()
	if zombie == null or zombie.global_position.distance_to(player.global_position) > 1.6:
		return false
	var query := PhysicsRayQueryParameters3D.create(zombie.global_position + Vector3.UP * 1.2, player.global_position + Vector3.UP * 1.2)
	query.exclude = [zombie.get_rid(), player.get_rid()]
	return player.get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _arrives(seconds := 30.0) -> bool:
	return await wait_until(func() -> bool:
		var zombie := _zombie()
		if zombie and _watched:
			var at := zombie.global_position
			_entered = _entered or _watched.footprint().has_point(Vector2(at.x, at.z))
		return _reached(), seconds)


func _where() -> String:
	if _zombie() == null:
		return "no zombie"
	return "ends at %s, player at %s, %.1f m away" % [_zombie().global_position, player.global_position,
		_zombie().global_position.distance_to(player.global_position)]


func _into_the_back_room(template: String, size: Settlement.Size) -> void:
	var building := _building(template, size)
	await _go_to(building)
	var room := _back_room(building)
	await _set_out(_before_the_door(building), _in_room(building, room))
	assert_true(await _arrives(), _where())
	assert_eq(building.room_at(_zombie().global_position), room, "in the room with you")


func test_gets_into_the_back_room_of_a_house_in_a_town() -> void:
	await _into_the_back_room("house", Settlement.Size.TOWN)


func test_gets_into_a_house_in_a_hamlet() -> void:
	await _into_the_back_room("house", Settlement.Size.HAMLET)


func test_gets_into_a_building_in_a_city() -> void:
	await _into_the_back_room("office", Settlement.Size.CITY)


func test_gets_out_of_a_shop() -> void:
	var shop := _building("shop", Settlement.Size.TOWN)
	await _go_to(shop)
	await _set_out(_in_room(shop, _back_room(shop)), _before_the_door(shop))
	assert_true(await _arrives(), _where())
	assert_false(shop.footprint().has_point(Vector2(_zombie().global_position.x, _zombie().global_position.z)))


# The door is at the front and you're round the back.
func test_goes_round_a_building() -> void:
	var house := _building("house", Settlement.Size.TOWN)
	await _go_to(house)
	_watched = house
	await _set_out(_before_the_door(house, 2.0), _behind(house))
	assert_true(await _arrives(), _where())
	assert_false(_entered, "round, not through")


# Closer than STOP_AT as the crow flies, with a wall in between.
func test_walks_round_to_you_when_you_are_just_the_other_side_of_a_wall() -> void:
	var house := _building("house", Settlement.Size.TOWN)
	await _go_to(house)
	var room := _back_room(house)
	var inside := Vector3.INF
	var outside := Vector3.INF
	# Along the back wall, until there's floor right against it.
	var back := -house.plan().extent().y / 2
	for step in 40:
		var x := room.rect.position.x + 0.5 + step * 0.1
		var at := house.transform() * Vector3(x, 0, back + 0.5)
		var on_mesh := NavigationServer3D.map_get_closest_point(_nav(), at)
		if x < room.rect.end.x - 0.5 and Vector2(on_mesh.x - at.x, on_mesh.z - at.z).length() < 0.05:
			inside = at
			outside = map.on_ground(house.transform() * Vector3(x, 0, back - 0.55))
			break
	assert_true(inside.is_finite(), "floor against the back wall")
	assert_lt(Vector2(inside.x - outside.x, inside.z - outside.z).length(), ZombieMind.STOP_AT)
	await _set_out(outside, inside)
	assert_true(await _arrives(), _where())


func test_one_added_inside_a_building_stands_on_its_floor_clear_of_furniture() -> void:
	var house := _building("house", Settlement.Size.TOWN)
	await _go_to(house)
	var item := _back_room(house).furniture[0]
	var on_it := house.transform() * Vector3(item.position.x, 0, item.position.y)
	main.zombies.add(Vector3(on_it.x, map.height_at(on_it.x, on_it.z), on_it.z))
	await wait_physics_frames(20)
	assert_not_null(_zombie())
	if _zombie() == null:
		return
	var at := _zombie().global_position
	assert_almost_eq(at.y, house.position.y, 0.05, "on the floor")
	var local := house.transform().affine_inverse() * at
	assert_false(item.footprint().grow(0.2).has_point(Vector2(local.x, local.z)), "not in the furniture")


func test_one_indoors_gets_no_body_until_the_walking_map_is_there() -> void:
	var house := _building("house", Settlement.Size.TOWN)
	await _go_to(house)
	var spot := _in_room(house, _back_room(house))
	terrain.paths.map = map # drops it all, to be made again
	main.zombies.add(Vector3(spot.x, map.height_at(spot.x, spot.z), spot.z))
	main._match_zombies()
	assert_null(_zombie(), "no body yet")
	assert_true(await wait_until(func() -> bool: return _zombie() != null, 20.0))
	if _zombie() == null:
		return
	assert_true(terrain.paths.covers(spot))
	assert_almost_eq(_zombie().global_position.y, house.position.y, 0.05, "on the floor")


func test_one_that_loses_its_body_forgets_the_way_left() -> void:
	main.zombies.add(_before_the_door(_building("house", Settlement.Size.TOWN)))
	await _go_to(_building("house", Settlement.Size.TOWN))
	var mind: ZombieMind = main.zombies.minds.values()[0]
	assert_true(mind.has_body)
	mind.way_left = 6.0
	mind.position = Vector3(-mind.position.x, 0, -mind.position.z) # no ground loaded there
	main._match_zombies()
	assert_false(mind.has_body)
	assert_eq(mind.way_left, 0.0)


func test_key_8_adds_a_zombie_on_the_floor_indoors() -> void:
	var house := _building("house", Settlement.Size.TOWN)
	await _go_to(house)
	var room := _back_room(house)
	var spot := _in_room(house, room)
	_stand(spot)
	player.basis = Basis.IDENTITY
	await wait_physics_frames(5)
	var ahead := player.global_position - player.global_basis.z * 4.0
	var expected: Vector3 = map.standing_at(ahead)
	for key: Key in [KEY_F3, KEY_8, KEY_F3]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.pressed = true
		main.get_viewport().push_input(event)
	var mind: ZombieMind = main.zombies.minds.values()[0]
	assert_almost_eq(mind.position.y, expected.y, 0.01)


func test_a_place_in_a_building_stands_on_its_floor() -> void:
	var house := _building("house", Settlement.Size.TOWN)
	var inside := Vector3(house.position.x, -20, house.position.z)
	assert_eq(map.standing_at(inside), Vector3(inside.x, house.position.y, inside.z))
	var outside := _before_the_door(house)
	assert_eq(map.standing_at(outside + Vector3.UP * 7), outside)
