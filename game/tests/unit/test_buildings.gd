extends GutTest
# What stands in hamlets, towns and cities, all made from templates.

const SEEDS: Array[int] = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]
const HAMLET := Settlement.Size.HAMLET
const TOWN := Settlement.Size.TOWN
const CITY := Settlement.Size.CITY
const SHOPS: Array[String] = ["shop", "grocer", "pharmacy", "pub"]

var worlds: Array[WorldMap] = []


func before_all() -> void:
	for world_seed in SEEDS:
		worlds.append(WorldGenerator.generate(world_seed))


func _flat(at: Vector3) -> Vector2:
	return Vector2(at.x, at.z)


func _of(world: WorldMap, number: int) -> Array[Building]:
	return world.buildings.filter(func(b: Building) -> bool: return b.settlement == number)


func _count(buildings: Array[Building], templates: Array) -> int:
	return buildings.filter(func(b: Building) -> bool: return b.template in templates).size()


# Calls check(world, settlement, its buildings, a name for it).
func _each(size: Settlement.Size, check: Callable) -> void:
	for world in worlds:
		for number in world.settlements.size():
			var settlement := world.settlements[number]
			if settlement.size == size:
				check.call(world, settlement, _of(world, number), "world %d, %s" % [world.world_seed, settlement.name])


func test_a_hamlet_has_a_few_homes_and_farm_buildings() -> void:
	_each(HAMLET, func(_w: WorldMap, _s: Settlement, all: Array[Building], where: String) -> void:
		assert_between(all.size(), 4, 7, where)
		assert_gt(_count(all, ["cottage", "house", "bungalow", "farmhouse"]), 1, where)
		assert_gt(_count(all, ["barn", "shed"]), 0, where)
		assert_eq(_count(all, ["office", "flats", "hospital", "mall", "factory"] + SHOPS), 0, where))


func test_a_town_has_a_church_shops_on_the_main_street_and_houses() -> void:
	_each(TOWN, func(world: WorldMap, _s: Settlement, all: Array[Building], where: String) -> void:
		gut.p("%s: %d buildings" % [where, all.size()])
		assert_between(all.size(), 20, 30, where)
		assert_eq(_count(all, ["church"]), 1, where)
		assert_between(_count(all, SHOPS), 3, 7, where)
		assert_gt(_count(all, ["cottage", "house", "bungalow"]), 9, where)
		assert_eq(_count(all, ["office", "hospital", "mall", "factory"]), 0, where)
		var main: Street = null
		for street in world.streets:
			if street.settlement == all[0].settlement and (main == null or street.from.distance_to(street.to) > main.from.distance_to(main.to)):
				main = street
		for building in all:
			if building.template in SHOPS:
				assert_lt(_to_street(building, [main]), 6.0, where + ": on the main street"))


func test_a_city_has_many_buildings_that_suit_their_district() -> void:
	var wanted := {
		District.Kind.DOWNTOWN: ["office", "flats", "row_shop"],
		District.Kind.SUBURBS: ["house", "bungalow", "cottage"],
		District.Kind.INDUSTRIAL: ["factory", "warehouse"],
		District.Kind.HOSPITAL: ["hospital"],
		District.Kind.MALL: ["mall"],
		District.Kind.PORT: ["boathouse", "warehouse", "harbour_office"],
	}
	_each(CITY, func(world: WorldMap, settlement: Settlement, all: Array[Building], where: String) -> void:
		gut.p("%s: %d buildings" % [where, all.size()])
		assert_between(all.size(), 75, 130, where)
		assert_eq(_count(all, ["hospital"]), 1, where)
		assert_eq(_count(all, ["mall"]), 1, where)
		for kind: District.Kind in wanted:
			var here: Array[Building] = all.filter(func(b: Building) -> bool: return b.district == kind)
			var has_it := false
			for cell in world.cells_within(settlement.position, settlement.radius):
				has_it = has_it or world.districts[cell] == kind
			if has_it:
				assert_gt(_count(here, wanted[kind]), 0, "%s: %s" % [where, District.name_of(kind)]))


func test_buildings_know_their_district() -> void:
	for world in worlds:
		for building in world.buildings:
			assert_eq(building.district, world.district_at(building.position))


func test_buildings_do_not_overlap() -> void:
	for world in worlds:
		for number in world.settlements.size():
			var all := _of(world, number)
			var overlaps := 0
			for a in all.size():
				for b in a:
					overlaps += int(all[a].footprint().grow(1.0).intersects(all[b].footprint()))
			assert_eq(overlaps, 0, "world %d, %s" % [world.world_seed, world.settlements[number].name])


# Looked at every metre, with the wall's own thickness.
func test_buildings_stand_on_dry_level_ground_off_the_road() -> void:
	for world in worlds:
		var ways: Array = [] # of [a, b]
		for road in world.roads:
			for i in range(1, road.points.size()):
				ways.append([_flat(road.points[i - 1]), _flat(road.points[i])])
		for street in world.streets:
			ways.append([_flat(street.from), _flat(street.to)])
		for building in world.buildings:
			var where := "world %d, %s at %s" % [world.world_seed, building.template, building.position]
			var area := building.footprint().grow(building.plan().thickness / 2)
			var near := ways.filter(func(way: Array) -> bool:
				return Geometry2D.get_closest_point_to_segment(area.get_center(), way[0], way[1]).distance_to(area.get_center()) < 40.0)
			var wet := 0
			var on_road := 0
			var low := INF
			var high := -INF
			for z in ceili(area.size.y) + 1:
				for x in ceili(area.size.x) + 1:
					var at := (area.position + Vector2(x, z)).min(area.end)
					wet += int(world.is_water(world.cell_at(at.x, at.y)))
					var height := world.height_at(at.x, at.y)
					low = minf(low, height)
					high = maxf(high, height)
					if x % 2 == 0 or z % 2 == 0:
						for way: Array in near:
							on_road += int(Geometry2D.get_closest_point_to_segment(at, way[0], way[1]).distance_to(at) < WorldMap.ROAD_HALF_WIDTH)
			assert_eq(wet, 0, where + ": in water")
			assert_eq(on_road, 0, where + ": on a road")
			assert_lt(high, building.position.y, where + ": ground through the floor")
			assert_gt(low, building.position.y - 0.4, where + ": floor in the air")


func _to_street(building: Building, streets: Array) -> float:
	var nearest := INF
	for street: Street in streets:
		for way_in in building.ways_in(true):
			nearest = minf(nearest, Geometry2D.get_closest_point_to_segment(_flat(way_in), _flat(street.from), _flat(street.to)).distance_to(_flat(way_in)))
	return nearest


func test_every_front_door_is_by_a_street_and_clear() -> void:
	for world in worlds:
		for building in world.buildings:
			var own := world.streets.filter(func(s: Street) -> bool: return s.settlement == building.settlement)
			var where := "world %d, %s at %s" % [world.world_seed, building.template, building.position]
			assert_lt(_to_street(building, own), 13.0, where)
			for way_in in building.ways_in():
				var blocked := false
				for other in world.buildings:
					blocked = blocked or other.footprint().has_point(_flat(way_in))
				assert_false(blocked, where + ": a way in is blocked")


func test_you_can_ask_what_is_where() -> void:
	var world := worlds[0]
	var building: Building = null
	for other in world.buildings:
		if other.template == "house" and other.turns % 2 == 1:
			building = other
	assert_not_null(building, "a house on its side")
	if building == null:
		return
	assert_eq(world.building_at(building.position), building)
	for room in building.rooms:
		var middle := room.rect.get_center()
		assert_eq(building.room_at(building.transform() * Vector3(middle.x, 1, middle.y)), room)
	for way_in in building.ways_in():
		assert_null(building.room_at(way_in), "outside")
	assert_null(world.building_at(world.spawn_point()))


func test_the_same_seed_gives_the_same_buildings() -> void:
	var again := WorldGenerator.generate(SEEDS[0])
	assert_gt(again.buildings.size(), 0)
	assert_eq(again.fingerprint(), worlds[0].fingerprint())


func test_the_fingerprint_covers_streets_districts_and_rooms() -> void:
	var world := WorldGenerator.generate(7, 512)
	assert_gt(world.buildings.size(), 0)
	if world.buildings.is_empty():
		return
	var whole := world.fingerprint()
	world.buildings[0].rooms[0].furniture.pop_back()
	assert_ne(world.fingerprint(), whole, "furniture")
	whole = world.fingerprint()
	world.streets[0].to.x += 4
	assert_ne(world.fingerprint(), whole, "streets")
	whole = world.fingerprint()
	world.districts[9] = District.Kind.PORT
	assert_ne(world.fingerprint(), whole, "districts")


# Two houses from the same template needn't be the same inside.
func test_buildings_from_one_template_differ() -> void:
	var insides := {}
	for building in worlds[0].buildings:
		if building.template == "house":
			insides[",".join(building.rooms.map(func(r: Room) -> String: return r.template))] = true
	assert_gt(insides.size(), 3)
