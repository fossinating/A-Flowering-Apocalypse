extends GutTest
# Where people used to live: hamlets, towns and cities spaced out over the
# wilderness, the roads between them, and a safe place to start.

const SEEDS: Array[int] = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]
const HAMLET := Settlement.Size.HAMLET
const TOWN := Settlement.Size.TOWN
const CITY := Settlement.Size.CITY

var worlds: Array[WorldMap] = []


func before_all() -> void:
	for world_seed in SEEDS:
		worlds.append(WorldGenerator.generate(world_seed))


func _flat(at: Vector3) -> Vector2:
	return Vector2(at.x, at.z)


func _from_spawn(world: WorldMap, settlement: Settlement) -> float:
	return _flat(world.spawn_point()).distance_to(_flat(settlement.position))


func _count(world: WorldMap, size: Settlement.Size) -> int:
	return world.settlements.filter(func(s: Settlement) -> bool: return s.size == size).size()


func test_the_same_seed_gives_the_same_settlements_and_roads() -> void:
	var again := WorldGenerator.generate(SEEDS[0])
	assert_eq(again.settlements.size(), worlds[0].settlements.size())
	for i in mini(again.settlements.size(), worlds[0].settlements.size()):
		assert_eq(again.settlements[i].name, worlds[0].settlements[i].name)
		assert_eq(again.settlements[i].position, worlds[0].settlements[i].position)
	assert_true(again.road_distance == worlds[0].road_distance)
	assert_eq(again.fingerprint(), worlds[0].fingerprint())


func test_the_fingerprint_covers_settlements_roads_and_the_spawn() -> void:
	var world := WorldGenerator.generate(SEEDS[0])
	var whole := world.fingerprint()
	world.settlements[0].danger += 0.01
	assert_ne(world.fingerprint(), whole, "settlements")
	world.settlements[0].danger = worlds[0].settlements[0].danger
	assert_eq(world.fingerprint(), whole)
	world.roads[0].overgrown = not world.roads[0].overgrown
	assert_ne(world.fingerprint(), whole, "roads")
	world.roads[0].overgrown = not world.roads[0].overgrown
	world.spawn_cell += 1
	assert_ne(world.fingerprint(), whole, "spawn")


func test_each_world_has_hamlets_towns_and_a_city_or_two() -> void:
	for world in worlds:
		var line := "world %d:" % world.world_seed
		for settlement in world.settlements:
			line += " %s (%s, %d m)" % [settlement.name, settlement.size_name(), _from_spawn(world, settlement)]
		gut.p(line)
		assert_between(_count(world, HAMLET), 7, 9, "world %d: hamlets" % world.world_seed)
		assert_between(_count(world, TOWN), 3, 4, "world %d: towns" % world.world_seed)
		assert_between(_count(world, CITY), 1, 2, "world %d: cities" % world.world_seed)


func test_settlements_have_empty_land_between_them() -> void:
	for world in worlds:
		var least := INF
		for a in world.settlements.size():
			for b in a:
				var one := world.settlements[a]
				var other := world.settlements[b]
				least = minf(least, _flat(one.position).distance_to(_flat(other.position)) - one.radius - other.radius)
		assert_gte(least, 120.0, "world %d" % world.world_seed)


func test_you_start_in_the_wild_with_a_hamlet_near_and_nothing_big_close() -> void:
	for world in worlds:
		var hamlet := INF
		for settlement in world.settlements:
			var far := _from_spawn(world, settlement)
			match settlement.size:
				HAMLET:
					hamlet = minf(hamlet, far)
					assert_gte(far, 120.0, "world %d: in the wild" % world.world_seed)
				TOWN:
					assert_gte(far, 300.0, "world %d: town" % world.world_seed)
				CITY:
					assert_gte(far, 600.0, "world %d: city" % world.world_seed)
		assert_between(hamlet, 120.0, 260.0, "world %d: a hamlet nearby" % world.world_seed)


func test_you_do_not_start_on_a_road() -> void:
	for world in worlds:
		var nearest := INF
		for road in world.roads:
			for point in road.points:
				nearest = minf(nearest, _flat(point).distance_to(_flat(world.spawn_point())))
		assert_gt(nearest, 32.0, "world %d" % world.world_seed)


func test_bigger_settlements_are_further_out() -> void:
	var total := {HAMLET: 0.0, TOWN: 0.0, CITY: 0.0}
	var number := {HAMLET: 0, TOWN: 0, CITY: 0}
	for world in worlds:
		for settlement in world.settlements:
			total[settlement.size] += _from_spawn(world, settlement)
			number[settlement.size] += 1
	var hamlets: float = total[HAMLET] / maxi(number[HAMLET], 1)
	var towns: float = total[TOWN] / maxi(number[TOWN], 1)
	var cities: float = total[CITY] / maxi(number[CITY], 1)
	gut.p("mean metres from the spawn: hamlets %d, towns %d, cities %d" % [hamlets, towns, cities])
	assert_gt(hamlets, 0.0)
	assert_gt(towns, hamlets)
	assert_gt(cities, towns)


func test_danger_grows_with_size_and_distance() -> void:
	for world in worlds:
		for one in world.settlements:
			assert_between(one.danger, 0.0, 1.0)
			for other in world.settlements:
				var further := _from_spawn(world, one) > _from_spawn(world, other) + 1.0
				if further and one.size >= other.size:
					assert_gt(one.danger, other.danger, "world %d: %s, %s" % [world.world_seed, one.name, other.name])
	assert_gt(Settlement.danger_of(TOWN, 0.5), Settlement.danger_of(HAMLET, 0.5), "size alone")
	assert_gt(Settlement.danger_of(CITY, 0.5), Settlement.danger_of(TOWN, 0.5), "size alone")


func test_every_settlement_has_its_own_name() -> void:
	for world in worlds:
		var names := {}
		for settlement in world.settlements:
			names[settlement.name] = true
		assert_false(names.has(""))
		assert_eq(names.size(), world.settlements.size(), "world %d" % world.world_seed)


# Room for buildings: hamlets and towns are wholly dry, a city may have some
# waterfront, and dry ground away from the water is level.
func test_settlement_ground_is_dry_and_level() -> void:
	for world in worlds:
		for settlement in world.settlements:
			var where := "world %d, %s (%s)" % [world.world_seed, settlement.name, settlement.size_name()]
			var wet := 0
			var all := 0
			var uneven := 0
			var unknown := 0
			for cell in world.cells_within(settlement.position, settlement.radius):
				all += 1
				if world.is_water(cell):
					wet += 1
				elif absf(world.heights[cell] - settlement.position.y) > 0.6:
					uneven += 1
				unknown += int(not world.is_water(cell) and world.settlement_of(cell) != settlement)
			assert_gt(all, 200, where)
			assert_eq(unknown, 0, where + ": known as its ground")
			assert_lte(wet / float(all), 0.15 if settlement.size == CITY else 0.0, where + ": wet")
			assert_lt(uneven / float(all), 0.2 if settlement.size == CITY else 0.05, where + ": uneven")


# Without the rule, a river cuts a city in two in these worlds.
func test_a_city_has_little_water_and_is_in_one_piece() -> void:
	var cities := 0
	for world: WorldMap in worlds + [43, 44, 54, 180].map(func(number: int) -> WorldMap: return WorldGenerator.generate(number)):
		for settlement in world.settlements:
			if settlement.size != CITY:
				continue
			cities += 1
			var where := "world %d, %s" % [world.world_seed, settlement.name]
			var cells := world.cells_within(settlement.position, settlement.radius + 8.0)
			var dry := {}
			for cell in cells:
				if not world.is_water(cell):
					dry[cell] = true
			assert_lte(1.0 - dry.size() / float(cells.size()), 0.08, where + ": wet")
			var reached: Array[int] = [world.cell_at(settlement.position.x, settlement.position.z)]
			dry.erase(reached[0])
			var next := 0
			while next < reached.size():
				var cell := reached[next]
				next += 1
				for near: int in [cell - 1, cell + 1, cell - world.side, cell + world.side]:
					if dry.erase(near):
						reached.append(near)
			assert_gte(reached.size() / float(cells.size()), 0.8, where + ": joined up")
	assert_gt(cities, 10)


func test_roads_reach_every_settlement() -> void:
	for world in worlds:
		var reached := {0: true}
		for pass_number in world.settlements.size():
			for road in world.roads:
				if reached.has(road.from) or reached.has(road.to):
					reached[road.from] = true
					reached[road.to] = true
		assert_eq(reached.size(), world.settlements.size(), "world %d" % world.world_seed)
		for road in world.roads:
			assert_almost_eq(_flat(road.points[0]), _flat(world.settlements[road.from].position), Vector2.ONE)
			assert_almost_eq(_flat(road.points[-1]), _flat(world.settlements[road.to].position), Vector2.ONE)


func _on_a_bridge(world: WorldMap, at: Vector2) -> bool:
	for bridge in world.bridges:
		var nearest := Geometry2D.get_closest_point_to_segment(at, _flat(bridge.from), _flat(bridge.to))
		if nearest.distance_to(at) < 0.5:
			return true
	return false


# Walked a metre at a time.
func test_roads_are_unbroken_dry_and_not_too_steep() -> void:
	for world in worlds:
		var wet := 0
		var gaps := 0
		var steep := 0
		var unmarked := 0
		for road in world.roads:
			for i in range(1, road.points.size()):
				var a := road.points[i - 1]
				var b := road.points[i]
				var length := _flat(a).distance_to(_flat(b))
				var bridged := _on_a_bridge(world, _flat(a).lerp(_flat(b), 0.5))
				gaps += int(length > 12.0 and not bridged)
				steep += int(absf(a.y - b.y) > maxf(length, 1.0) * 0.6)
				if bridged:
					continue
				for step in ceili(length):
					var at := a.lerp(b, step / length)
					wet += int(world.is_water(world.cell_at(at.x, at.z)))
				var nearest := world.cell_at(b.x, b.z)
				unmarked += int(minf(world.road_distance[nearest], world.overgrown_distance[nearest]) > 3.0 and not world.is_water(nearest))
		assert_gt(world.roads.size(), 5, "world %d has roads" % world.world_seed)
		assert_eq(gaps, 0, "world %d: gaps" % world.world_seed)
		assert_eq(wet, 0, "world %d: in water" % world.world_seed)
		assert_eq(steep, 0, "world %d: steep" % world.world_seed)
		assert_eq(unmarked, 0, "world %d: not on the ground" % world.world_seed)


func test_bridges_run_from_bank_to_bank_above_the_water() -> void:
	var number := 0
	for world in worlds:
		for bridge in world.bridges:
			number += 1
			var where := "world %d, bridge at %s" % [world.world_seed, bridge.from]
			assert_lt(bridge.from.distance_to(bridge.to), 45.0, where + ": short")
			for end: Vector3 in [bridge.from, bridge.to]:
				assert_false(world.is_water(world.cell_at(end.x, end.z)), where + ": ends on land")
				assert_almost_eq(end.y, world.height_at(end.x, end.z), 0.01, where + ": level with the bank")
			var buried := 0
			for i in 21:
				var at := bridge.from.lerp(bridge.to, i / 20.0)
				buried += int(world.height_at(at.x, at.z) > at.y + 0.05)
				buried += int(world.water[world.cell_at(at.x, at.z)] > at.y - 0.2)
			assert_eq(buried, 0, where + ": clear of ground and water")
	assert_gt(number, 5)


func test_some_roads_are_overgrown_and_most_are_not() -> void:
	for world in worlds:
		var overgrown := world.roads.filter(func(r: Road) -> bool: return r.overgrown).size()
		assert_between(overgrown, 1, world.roads.size() / 2, "world %d" % world.world_seed)


func test_a_world_too_small_for_a_city_is_still_made() -> void:
	var world := WorldGenerator.generate(7, 512)
	assert_eq(_count(world, CITY), 0)
	assert_false(world.is_water(world.spawn_cell))


func test_the_nearest_settlement() -> void:
	var world := worlds[0]
	var there := world.settlements[2]
	assert_eq(world.nearest_settlement(there.position + Vector3(20, 0, 0)), there)
	assert_null(WorldMap.new(0, 8).nearest_settlement(Vector3.ZERO))
