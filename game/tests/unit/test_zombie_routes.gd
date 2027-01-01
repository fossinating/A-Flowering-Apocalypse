extends GutTest
# What zombies do where a route ends, and routes over a bridge, on a small made-up
# map: flat, with a river too steep to get down running north to south at x = 0.

const ZOMBIE := preload("res://scenes/zombie/zombie.tscn")
const DEPTH := 12.0

var paths: ZombiePaths


func before_each() -> void:
	paths = ZombiePaths.new()
	add_child_autofree(paths)


func _map(settlements: Array[Vector3], bridged := false) -> WorldMap:
	var map := WorldMap.new(1, 512)
	for cell in map.heights.size():
		if absf(map.point_of(cell).x) <= 4.0:
			map.heights[cell] = -DEPTH
	for at in settlements:
		var settlement := Settlement.new()
		settlement.position = at
		settlement.radius = 40.0
		map.settlements.append(settlement)
	if bridged:
		var bridge := Bridge.new()
		bridge.from = Vector3(-12, 0, 0)
		bridge.to = Vector3(12, 0, 0)
		map.bridges.append(bridge)
	return map


# Makes the walking map and waits until there's a path along `from` to `to`.
func _load(map: WorldMap, from: Vector3, to: Vector3) -> void:
	paths.map = map
	paths.load_around(from)
	paths.finish(100.0)
	for i in 300:
		await wait_physics_frames(1)
		var path := NavigationServer3D.map_get_path(paths.get_world_3d().navigation_map, from, to, true)
		if not path.is_empty() and path[0].distance_to(from) < 1.0 and path[-1].distance_to(to) < 1.0:
			return
		OS.delay_msec(10)
	fail_test("no walking map from %s to %s" % [from, to])


# A zombie on solid flat ground (the river is only in the walking map, so one that
# walks on past the end of its route shows), tracking `target`.
func _zombie(from: Vector3, target: Vector3) -> Zombie:
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	ground.add_child(shape)
	add_child_autofree(ground)
	var zombie: Zombie = ZOMBIE.instantiate()
	zombie.mind = ZombieMind.new(from)
	zombie.mind.state = ZombieMind.State.TRACK
	zombie.mind.target = target
	zombie.paths = paths
	add_child_autofree(zombie)
	return zombie


func test_waits_at_the_nearest_spot_to_what_it_cannot_reach() -> void:
	var from := Vector3(-20, 0, 0)
	var target := Vector3(20, 0, 0)
	await _load(_map([Vector3.ZERO]), from, Vector3(-10, 0, 0))
	assert_eq(paths.settlement_at(from), paths.settlement_at(target))
	var zombie := _zombie(from, target)
	await wait_seconds(6.0)
	# The near bank ends at x = -8, and it keeps its own width from that.
	assert_between(zombie.global_position.x, -11.0, -5.0, "at the bank")
	assert_eq(zombie.mind.way_left, 0.0)


# The route stops at the river, well inside the walking map: momentum alone can't
# take the zombie off it.
func test_carries_straight_on_out_of_the_walking_map() -> void:
	var from := Vector3(-20, 0, 0)
	var target := Vector3(110, 0, 0)
	await _load(_map([Vector3(-48, 0, 0)]), from, Vector3(-10, 0, 0))
	assert_false(paths.covers(target))
	var zombie := _zombie(from, target)
	assert_true(await wait_until(func() -> bool: return zombie.global_position.x > 0.0, 10.0),
		"at %s" % zombie.global_position)


func test_carries_straight_on_towards_another_settlement() -> void:
	var from := Vector3(-20, 0, 0)
	var target := Vector3(40, 0, 0)
	await _load(_map([Vector3(-48, 0, 0), Vector3(48, 0, 0)]), from, Vector3(-10, 0, 0))
	assert_true(paths.covers(target))
	assert_ne(paths.settlement_at(from), paths.settlement_at(target))
	var zombie := _zombie(from, target)
	assert_true(await wait_until(func() -> bool: return zombie.global_position.x > 0.0, 10.0),
		"at %s" % zombie.global_position)


func test_a_route_crosses_a_bridge_between_its_rails() -> void:
	var map := _map([Vector3.ZERO], true)
	# From one side of the bridge's line and from the other, to press on each rail.
	for z: float in [12.0, -12.0]:
		var from := Vector3(-20, 0, z)
		var to := Vector3(20, 0, z)
		await _load(map, from, to)
		var path := NavigationServer3D.map_get_path(paths.get_world_3d().navigation_map, from, to, true)
		var widest := 0.0
		var over := 0
		for i in path.size() - 1:
			for step in 201:
				var at := path[i].lerp(path[i + 1], step / 200.0)
				if absf(at.x) <= 8.0:
					over += 1
					widest = maxf(widest, absf(at.z))
		assert_gt(over, 0, "crosses the river")
		# Half the deck, less a rail and the zombie's radius, is 1.9.
		assert_lt(widest, Bridge.WIDTH / 2 - Terrain.RAIL_WIDTH - ZombiePaths.AGENT_RADIUS + 0.05,
			"%s" % [path])
