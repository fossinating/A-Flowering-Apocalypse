extends GutTest
# The streets inside settlements, and the districts of a city.

const SEEDS: Array[int] = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]
const CITY := Settlement.Size.CITY
const ALWAYS: Array[District.Kind] = [
	District.Kind.DOWNTOWN, District.Kind.SUBURBS, District.Kind.INDUSTRIAL, District.Kind.HOSPITAL, District.Kind.MALL,
]

var worlds: Array[WorldMap] = []


func before_all() -> void:
	for world_seed in SEEDS:
		worlds.append(WorldGenerator.generate(world_seed))


func _flat(at: Vector3) -> Vector2:
	return Vector2(at.x, at.z)


func _streets(world: WorldMap, number: int) -> Array[Street]:
	return world.streets.filter(func(s: Street) -> bool: return s.settlement == number)


func test_bigger_settlements_have_more_streets() -> void:
	for world in worlds:
		for number in world.settlements.size():
			var settlement := world.settlements[number]
			var streets := _streets(world, number).size()
			var where := "world %d, %s" % [world.world_seed, settlement.name]
			match settlement.size:
				Settlement.Size.HAMLET:
					assert_eq(streets, 1, where)
				Settlement.Size.TOWN:
					assert_between(streets, 3, 4, where)
				CITY:
					assert_gt(streets, 12, where)


# Walked a metre at a time.
func test_streets_are_dry_and_inside_their_settlement() -> void:
	for world in worlds:
		var wet := 0
		var outside := 0
		var unmarked := 0
		for street in world.streets:
			var settlement := world.settlements[street.settlement]
			var long := _flat(street.from).distance_to(_flat(street.to))
			assert_true(street.from.x == street.to.x or street.from.z == street.to.z, "straight")
			for i in ceili(long) + 1:
				var at := street.from.lerp(street.to, minf(i / long, 1.0))
				var cell := world.cell_at(at.x, at.z)
				wet += int(world.is_water(cell))
				outside += int(_flat(at).distance_to(_flat(settlement.position)) > settlement.radius)
				unmarked += int(world.road_distance[cell] > WorldMap.ROAD_HALF_WIDTH)
		assert_eq(wet, 0, "world %d: wet" % world.world_seed)
		assert_eq(outside, 0, "world %d: outside" % world.world_seed)
		assert_eq(unmarked, 0, "world %d: not on the ground" % world.world_seed)


func _touch(a: Street, b: Street) -> bool:
	var points := Geometry2D.get_closest_points_between_segments(_flat(a.from), _flat(a.to), _flat(b.from), _flat(b.to))
	return points[0].distance_to(points[1]) < 0.1


func test_the_streets_of_a_settlement_all_join_up() -> void:
	for world in worlds:
		for number in world.settlements.size():
			var streets := _streets(world, number)
			if streets.is_empty():
				continue
			var joined: Array[Street] = [streets.pop_back()]
			var next := 0
			while next < joined.size():
				for other: Street in streets.duplicate():
					if _touch(joined[next], other):
						joined.append(other)
						streets.erase(other)
				next += 1
			assert_eq(streets.size(), 0, "world %d, %s" % [world.world_seed, world.settlements[number].name])


# A road comes in along the streets instead of cutting across the lots.
func test_roads_use_the_streets() -> void:
	var on := 0
	var off := 0
	for world in worlds:
		for road in world.roads:
			for number: int in [road.from, road.to]:
				var settlement := world.settlements[number]
				var streets := _streets(world, number)
				for point in road.points:
					if _flat(point).distance_to(_flat(settlement.position)) > settlement.radius * 0.6:
						continue
					var near := INF
					for street in streets:
						near = minf(near, Geometry2D.get_closest_point_to_segment(_flat(point), _flat(street.from), _flat(street.to)).distance_to(_flat(point)))
					if near < 4.0:
						on += 1
					else:
						off += 1
	gut.p("road points on streets %d, off them %d" % [on, off])
	assert_gt(on, 100)
	assert_lt(off / float(maxi(on + off, 1)), 0.12)


func test_a_city_has_every_district_and_nothing_else_has_any() -> void:
	var ports := 0
	for world in worlds:
		var found := {}
		var unknown := 0
		for cell in world.districts.size():
			var settlement := world.settlement_of(cell)
			if world.is_water(cell): # no settlement's ground, but a port has some
				continue
			if settlement and settlement.size == CITY:
				unknown += int(world.districts[cell] == District.Kind.NONE)
				var key := [settlement, world.districts[cell]]
				found[key] = found.get(key, 0) + 1
			else:
				unknown += int(world.districts[cell] != District.Kind.NONE)
		assert_eq(unknown, 0, "world %d" % world.world_seed)
		for settlement in world.settlements:
			if settlement.size == CITY:
				for kind in ALWAYS:
					assert_gt(found.get([settlement, kind], 0), 80, "world %d, %s: %s" % [world.world_seed, settlement.name, District.name_of(kind)])
				ports += int(found.has([settlement, District.Kind.PORT]))
	gut.p("%d ports" % ports)
	assert_gt(ports, 0)


func test_a_city_has_a_port_just_when_it_is_on_water() -> void:
	for world in worlds:
		for settlement in world.settlements:
			if settlement.size != CITY:
				continue
			var wet := 0
			var port := 0
			var at_water := 0
			for cell in world.cells_within(settlement.position, settlement.radius):
				wet += int(world.is_water(cell))
				if world.districts[cell] == District.Kind.PORT:
					port += 1
					at_water += int(world.is_water(cell))
			var where := "world %d, %s: %d wet" % [world.world_seed, settlement.name, wet]
			if wet == 0:
				assert_eq(port, 0, where)
			elif wet > 120:
				assert_gt(port, 0, where)
				assert_gt(at_water, 0, where)
