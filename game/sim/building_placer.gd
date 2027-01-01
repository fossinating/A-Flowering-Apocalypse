class_name BuildingPlacer
extends RefCounted
## Puts up the buildings of every settlement along its streets, facing them, on dry
## level ground that no road runs over, and fills their rooms.

const HAMLET_BUILDINGS := Vector2i(4, 7)
const TOWN_BUILDINGS := Vector2i(20, 30)
const TOWN_SHOPS := Vector2i(3, 6)
const TOWN_HOUSES := 10 # at least

# How often each template is picked, against the others.
const HAMLET_HOMES := {"cottage": 3, "bungalow": 2, "house": 2, "farmhouse": 2}
const HAMLET_FARM := {"barn": 1, "shed": 1}
const HOUSES := {"house": 5, "bungalow": 3, "cottage": 3}
const TOWN_HOMES := {"house": 5, "bungalow": 3, "cottage": 3, "shed": 1, "garage": 1}
const SHOPS := {"shop": 3, "grocer": 2, "pharmacy": 2, "pub": 2}
const DISTRICTS: Dictionary[District.Kind, Dictionary] = {
	District.Kind.DOWNTOWN: {"office": 4, "flats": 2, "row_shop": 4},
	District.Kind.SUBURBS: {"house": 5, "bungalow": 4, "cottage": 2, "shop": 1},
	District.Kind.INDUSTRIAL: {"factory": 3, "warehouse": 3, "garage": 2},
	District.Kind.HOSPITAL: {"pharmacy": 2, "flats": 3, "office": 1},
	District.Kind.MALL: {"row_shop": 3, "flats": 1, "grocer": 1},
	District.Kind.PORT: {"boathouse": 4, "warehouse": 2, "pub": 1},
}
# What a district always has, placed first.
const MUST_HAVE: Dictionary[District.Kind, String] = {
	District.Kind.HOSPITAL: "hospital", District.Kind.MALL: "mall", District.Kind.PORT: "harbour_office",
}
# Metres between one building and the next, least and most.
const GAPS: Dictionary[District.Kind, Vector2] = {
	District.Kind.DOWNTOWN: Vector2(3, 7), District.Kind.SUBURBS: Vector2(6, 16), District.Kind.INDUSTRIAL: Vector2(5, 11),
	District.Kind.HOSPITAL: Vector2(4, 12), District.Kind.MALL: Vector2(4, 12), District.Kind.PORT: Vector2(4, 10),
}

const APART := 2.5 # metres, at least
const AROUND := 0.1 # metres of level, dry ground outside the walls
const OFF_ROAD := 1.0 # from its edge, at least
const UNEVEN := 0.25 # metres the ground under one may rise and fall
const FLOOR_ABOVE := 0.05 # the highest ground under it
const STEP := 2.0 # metres between the places tried along a street


## A place to build: a point on a street's middle line, and the side to build on.
class Lot:
	var at := Vector2.ZERO
	var out := Vector2.ZERO # away from the street


var _map: WorldMap
var _rng := RandomNumberGenerator.new()
var _number := 0
var _settlement: Settlement
var _own: Array[Building] = []


static func place(map: WorldMap) -> void:
	var placer := BuildingPlacer.new()
	placer._map = map
	placer._rng.seed = map.world_seed ^ 0xb111d
	for number in map.settlements.size():
		placer._number = number
		placer._settlement = map.settlements[number]
		placer._own = []
		var streets := map.streets.filter(func(s: Street) -> bool: return s.settlement == number)
		match placer._settlement.size:
			Settlement.Size.HAMLET:
				placer._fill_hamlet(streets)
			Settlement.Size.TOWN:
				placer._fill_town(streets)
			Settlement.Size.CITY:
				placer._fill_city(streets)
		map.buildings.append_array(placer._own)


func _fill_hamlet(streets: Array) -> void:
	var lots := _lots(streets)
	_shuffle(lots)
	var wanted := _rng.randi_range(HAMLET_BUILDINGS.x, HAMLET_BUILDINGS.y)
	_put_up(lots, HAMLET_FARM, 1)
	_put_up(lots, HAMLET_HOMES, 2)
	while _own.size() < wanted:
		if not _put_up(lots, HAMLET_HOMES if _rng.randf() < 0.65 else HAMLET_FARM, 1):
			break


# The main street is the first.
func _fill_town(streets: Array) -> void:
	var main := _lots(streets.slice(0, 1))
	var middle := Vector2(_settlement.position.x, _settlement.position.z)
	_shuffle(main)
	main.sort_custom(func(a: Lot, b: Lot) -> bool: # nearest the middle first, roughly
		return roundi(a.at.distance_to(middle) / 12) < roundi(b.at.distance_to(middle) / 12))
	_put_up(main, {"church": 1}, 1)
	_put_up(main, SHOPS, _rng.randi_range(TOWN_SHOPS.x, TOWN_SHOPS.y))
	var lots := _lots(streets)
	_shuffle(lots)
	var wanted := _rng.randi_range(TOWN_BUILDINGS.x, TOWN_BUILDINGS.y)
	_put_up(lots, HOUSES, TOWN_HOUSES)
	_put_up(lots, TOWN_HOMES, wanted - _own.size())


func _fill_city(streets: Array) -> void:
	var lots := _lots(streets)
	_shuffle(lots)
	for kind: District.Kind in MUST_HAVE:
		_put_up(lots, {MUST_HAVE[kind]: 1}, 1, kind)
	# Then along each side of each street, so they stand in rows.
	for street: Street in streets:
		for side in 2:
			var row := _lots([street], side)
			var clear_from := 0.0
			for lot: Lot in row:
				var along := lot.at.distance_to(row[0].at)
				if along < clear_from:
					continue
				var kind := _map.district_at(Vector3(lot.at.x + lot.out.x * 8, 0, lot.at.y + lot.out.y * 8))
				if kind == District.Kind.NONE:
					continue
				var building := _try(lot, _pick(DISTRICTS[kind]), kind)
				if building:
					var gap := _rng.randf_range(GAPS[kind].x, GAPS[kind].y)
					var wide := building.plan().extent().x
					# The next lot's middle is half of its own width further on; 4 m is the least that is.
					clear_from = along + wide / 2 + gap + 4.0
	_drop_empty_districts()


# A sliver of shore can have no room for any building: it's no port, then.
func _drop_empty_districts() -> void:
	var used := {District.Kind.NONE: true}
	for building in _own:
		used[building.district] = true
	for cell in _map.cells_within(_settlement.position, _settlement.radius):
		if not used.has(_map.districts[cell]):
			_map.districts[cell] = District.Kind.SUBURBS


func _lots(streets: Array, only_side := -1) -> Array:
	var lots := []
	for street: Street in streets:
		var from := Vector2(street.from.x, street.from.z)
		var to := Vector2(street.to.x, street.to.z)
		var along := from.direction_to(to)
		for side in 2:
			if only_side != -1 and side != only_side:
				continue
			for i in int(from.distance_to(to) / STEP) + 1:
				var lot := Lot.new()
				lot.at = from + along * i * STEP
				lot.out = along.orthogonal() * (1 if side == 0 else -1)
				lots.append(lot)
	return lots


# Array.shuffle() would use the global random numbers.
func _shuffle(things: Array) -> void:
	for i in range(things.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var other: Variant = things[i]
		things[i] = things[j]
		things[j] = other


func _pick(weights: Dictionary) -> String:
	var total := 0
	for id: String in weights:
		total += weights[id]
	var left := _rng.randi_range(1, total)
	for id: String in weights:
		left -= weights[id]
		if left <= 0:
			return id
	return ""


# Builds on the first lots that have room. True if it put up as many as asked.
func _put_up(lots: Array, weights: Dictionary, wanted: int, kind := District.Kind.NONE) -> bool:
	var id := _pick(weights)
	for lot: Lot in lots:
		if wanted <= 0:
			break
		if _try(lot, id, kind):
			wanted -= 1
			id = _pick(weights)
	return wanted <= 0


func _try(lot: Lot, id: String, kind: District.Kind) -> Building:
	var template := BuildingTemplate.of(id)
	var deep := template.extent().y
	var middle := lot.at + lot.out * (WorldMap.ROAD_HALF_WIDTH + template.setback + deep / 2)
	var building := Building.new()
	building.template = id
	building.settlement = _number
	building.position = Vector3(middle.x, 0, middle.y)
	building.district = _map.district_at(building.position)
	if building.district != kind:
		return null
	# The front faces the street: +z at no turns, and +x after one.
	building.turns = [0, 1, 2, 3][[Vector2.UP, Vector2.LEFT, Vector2.DOWN, Vector2.RIGHT].find(lot.out.round())]
	var area := building.footprint()
	for other in _own:
		if area.grow(APART).intersects(other.footprint()):
			return null
	var floor_height := _floor_for(area.grow(template.thickness / 2 + AROUND))
	if floor_height == -INF:
		return null
	building.position.y = floor_height
	building.storeys = _rng.randi_range(template.storeys.x, template.storeys.y)
	building.wall_colour = template.wall_colours[_rng.randi_range(0, template.wall_colours.size() - 1)]
	building.roof_colour = template.roof_colours[_rng.randi_range(0, template.roof_colours.size() - 1)]
	building.rooms = RoomFiller.fill(template, _rng)
	_own.append(building)
	return building


# How high its floor should be, or -INF where it can't stand.
func _floor_for(edge: Rect2) -> float:
	var middle := Vector2(_settlement.position.x, _settlement.position.z)
	for corner: Vector2 in [edge.position, edge.end, Vector2(edge.position.x, edge.end.y), Vector2(edge.end.x, edge.position.y)]:
		if corner.distance_to(middle) > _settlement.radius:
			return -INF
	var low := INF
	var high := -INF
	var across := ceili(edge.size.x / STEP)
	var down := ceili(edge.size.y / STEP)
	for z in down + 1:
		for x in across + 1:
			var at := edge.position + edge.size * Vector2(x / float(across), z / float(down))
			if _map.is_water(_map.cell_at(at.x, at.y)) or _off_road(at) < WorldMap.ROAD_HALF_WIDTH + OFF_ROAD:
				return -INF
			var height := _map.height_at(at.x, at.y)
			low = minf(low, height)
			high = maxf(high, height)
			if high - low > UNEVEN:
				return -INF
	return high + FLOOR_ABOVE


# Metres to the nearest road or street, read between the grid's points.
func _off_road(at: Vector2) -> float:
	var x := (at.x + _map.size / 2.0) / WorldMap.CELL
	var z := (at.y + _map.size / 2.0) / WorldMap.CELL
	var cell := int(z) * _map.side + int(x)
	var fx := x - int(x)
	var fz := z - int(z)
	var near: Array[float] = []
	for corner: int in [cell, cell + 1, cell + _map.side, cell + _map.side + 1]:
		near.append(minf(_map.road_distance[corner], _map.overgrown_distance[corner]))
	return lerpf(lerpf(near[0], near[1], fx), lerpf(near[2], near[3], fx), fz)
