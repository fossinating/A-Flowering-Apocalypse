extends GutTest
# The building, room and furniture files in data/, and how rooms are filled.

const PLAYER_RADIUS := 0.35
const STEP := 0.2 # metres between the places tried when walking a building
const TRIES := 6 # fillings of each building
const BATHROOM_TRIES := 20 # enough to put the bath on each wall


func _rng(number: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = number
	return rng


func test_there_are_buildings_for_every_kind_of_place() -> void:
	var kinds := {}
	for template in BuildingTemplate.all():
		kinds[template.kind] = true
	assert_gt(BuildingTemplate.all().size(), 12)
	for kind: String in ["home", "farm", "church", "shop", "office", "flats", "warehouse", "factory", "hospital", "mall", "boathouse"]:
		assert_has(kinds, kind)


func test_every_plan_is_drawn_right() -> void:
	for template in BuildingTemplate.all():
		assert_eq(template.faults(), PackedStringArray(), template.id)


func test_a_plan_drawn_wrong_is_reported() -> void:
	var good := {
		"id": "x", "name": "X", "kind": "home", "storeys": [1, 1], "height": 3.0, "roof": "flat", "setback": 1,
		"walls": ["#ffffff"], "roofs": ["#ffffff"], "rooms": {"A": "shed"}, "material": "wood", "thickness": 0.1,
		"plan": ["+-+-+", "|A A|", "+ + +", "|A A|", "+D+-+"],
	}
	assert_eq(BuildingTemplate.new(good).faults().size(), 0)
	for wrong: Array in [
		["+-+-+", "|A A|", "+ + +", "|A A|", "+-+-+"], # no way in
		["+-+-+", "|A A|", "+ + +", "|A A ", "+D+-+"], # a hole in the wall
		["+-+-+", "|A A|", "+ +-+", "|A|B|", "+D+-+"], # B isn't a room
		["+-+-+", "|A A|", "+ + +", "|A A|"], # cut short
	]:
		var bad := good.duplicate(true)
		bad.plan = wrong
		assert_gt(BuildingTemplate.new(bad).faults().size(), 0, str(wrong))


func test_every_slot_has_a_room_that_fits() -> void:
	for template in BuildingTemplate.all():
		for slot in template.slots:
			assert_gt(RoomTemplate.fitting(slot.type, slot.rect.size).size(), 0, "%s: %s %s" % [template.id, slot.type, slot.rect.size])


func test_all_furniture_is_known_and_every_room_template_is_used() -> void:
	var used := {}
	for template in BuildingTemplate.all():
		for slot in template.slots:
			for room in RoomTemplate.fitting(slot.type, slot.rect.size):
				used[room.id] = true
	for room in RoomTemplate.all():
		assert_has(used, room.id)
		for item: Dictionary in room.furniture:
			assert_has(Furniture.kinds(), item.kind, room.id)


func test_the_same_building_can_be_filled_differently() -> void:
	var house := BuildingTemplate.of("house")
	var seen := {}
	for i in 20:
		var rooms := PackedStringArray()
		for room in RoomFiller.fill(house, _rng(i)):
			rooms.append(room.template)
		seen[",".join(rooms)] = true
	assert_gt(seen.size(), 3)


func test_the_same_numbers_fill_it_the_same() -> void:
	var house := BuildingTemplate.of("house")
	assert_eq(_list(RoomFiller.fill(house, _rng(3))), _list(RoomFiller.fill(house, _rng(3))))


func _list(rooms: Array[Room]) -> Array:
	return rooms.map(func(room: Room) -> Array: return room.to_array())


func test_rooms_have_furniture() -> void:
	for template in BuildingTemplate.all():
		for i in TRIES:
			for room in RoomFiller.fill(template, _rng(i)):
				if room.type != "hall":
					assert_gt(room.furniture.size(), 0, "%s: %s" % [template.id, room.template])


func _walls(template: BuildingTemplate) -> Array[Rect2]:
	var rects: Array[Rect2] = []
	for wall in template.walls:
		var gap := 0.0
		if wall.opening == BuildingTemplate.Opening.DOOR:
			gap = BuildingTemplate.DOOR_WIDTH
		elif wall.opening == BuildingTemplate.Opening.GATE:
			gap = 1.8
		var side := (BuildingTemplate.TILE - gap) / 2
		var spans: Array = [[0.0, BuildingTemplate.TILE]] if gap == 0.0 else [[0.0, side], [BuildingTemplate.TILE - side, BuildingTemplate.TILE]]
		for span: Array in spans:
			var a := template.corner(wall.at)
			var half := template.thickness / 2 if wall.outside else ScentField.INSIDE_THICKNESS / 2
			if wall.along_x:
				rects.append(Rect2(a.x + span[0], a.y - half, span[1] - span[0], 2 * half))
			else:
				rects.append(Rect2(a.x - half, a.y + span[0], 2 * half, span[1] - span[0]))
	return rects


# Walks outwards from in front of the building, with room for the player's body.
func test_you_can_walk_into_every_room_past_the_furniture() -> void:
	for template in BuildingTemplate.all():
		for i in TRIES:
			var solid := _walls(template)
			var rooms := RoomFiller.fill(template, _rng(i))
			for room in rooms:
				for item in room.furniture:
					solid.append(item.footprint())
			var area := Rect2(-template.extent() / 2, template.extent()).grow(1.6)
			var start := Vector2i(0, int(area.size.y / STEP) - 1)
			var seen := {start: true}
			var front: Array[Vector2i] = [start]
			while not front.is_empty():
				var spot: Vector2i = front.pop_back()
				for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
					var near := spot + step
					var at := area.position + Vector2(near) * STEP
					if seen.has(near) or not area.has_point(at):
						continue
					var body := Rect2(at - Vector2.ONE * PLAYER_RADIUS, Vector2.ONE * 2 * PLAYER_RADIUS)
					if not solid.any(func(r: Rect2) -> bool: return r.intersects(body)):
						seen[near] = true
						front.append(near)
			for room in rooms:
				var reached := 0
				for spot: Vector2i in seen:
					reached += int(room.rect.has_point(area.position + Vector2(spot) * STEP))
				assert_gt(reached * STEP * STEP, 0.4, "%s, filling %d: into the %s" % [template.id, i, room.template])


# A room's floor between the faces of its walls.
func _between_walls(template: BuildingTemplate, room: Room) -> Rect2:
	var half := template.extent() / 2
	var area := room.rect
	for side in 4: # left, top, right, bottom
		var at: float = [area.position.x, area.position.y, area.end.x, area.end.y][side]
		var outside := is_equal_approx(absf(at), half.x if side % 2 == 0 else half.y)
		area = area.grow_side(side, -(template.thickness if outside else ScentField.INSIDE_THICKNESS) / 2)
	return area


func test_furniture_stays_in_its_room_and_apart() -> void:
	for template in BuildingTemplate.all():
		for i in TRIES:
			for room in RoomFiller.fill(template, _rng(i)):
				var inside := _between_walls(template, room).grow(0.01)
				for a in room.furniture.size():
					var one := room.furniture[a].footprint()
					assert_true(inside.encloses(one), "%s: %s in the %s" % [template.id, room.furniture[a].kind, room.template])
					for b in a:
						assert_false(one.grow(-0.01).intersects(room.furniture[b].footprint()), "%s: %s" % [template.id, room.template])


# The floor just inside each door of a room: as wide as the player, 1 m long.
func _ways_in(building: BuildingTemplate, room: Room) -> Array[Rect2]:
	var ways: Array[Rect2] = []
	for wall in building.walls:
		if wall.opening != BuildingTemplate.Opening.DOOR:
			continue
		var along := Vector2(1, 0) if wall.along_x else Vector2(0, 1)
		var door := building.corner(wall.at) + along * BuildingTemplate.TILE / 2
		for inward: Vector2 in [Vector2(along.y, along.x), -Vector2(along.y, along.x)]:
			if room.rect.has_point(door + inward * 0.5):
				ways.append(Rect2(door - along * PLAYER_RADIUS, Vector2.ZERO).expand(door + along * PLAYER_RADIUS + inward))
	return ways


func test_home_bathrooms_have_a_bath_a_basin_and_a_toilet_clear_of_the_door() -> void:
	for id: String in ["house", "bungalow", "flats"]:
		var building := BuildingTemplate.of(id)
		for number in BATHROOM_TRIES:
			for room in RoomFiller.fill(building, _rng(number)):
				if room.type != "bathroom":
					continue
				var where := "%s, filling %d" % [id, number]
				var kinds := room.furniture.map(func(f: Furniture) -> String: return f.kind)
				for kind: String in ["bath", "basin", "toilet"]:
					assert_eq(kinds.count(kind), 1, "%s: one %s" % [where, kind])
				var ways := _ways_in(building, room)
				assert_gt(ways.size(), 0, where + ": a door")
				for item in room.furniture:
					for way in ways:
						assert_false(item.footprint().intersects(way), "%s: the %s is in the way" % [where, item.kind])
					if item.kind == "toilet":
						_assert_room_in_front(building, room, item, where)


# Half a metre of clear floor before a piece, to stand or sit at it.
func _assert_room_in_front(building: BuildingTemplate, room: Room, item: Furniture, where: String) -> void:
	var back := Vector2.UP.rotated(-item.turns * PI / 2)
	var front := item.footprint()
	front.position -= back * 0.5
	front = front.grow(-0.01)
	assert_true(_between_walls(building, room).encloses(front), "%s: a wall is just before the %s" % [where, item.kind])
	for other in room.furniture:
		if other != item:
			assert_false(front.intersects(other.footprint()), "%s: the %s is just before the %s" % [where, other.kind, item.kind])


# Calls check(building template, room, furniture, where its template says it goes)
# for each piece of furniture in many fillings.
func _each_piece(check: Callable) -> void:
	for building in BuildingTemplate.all():
		for number in TRIES:
			for room in RoomFiller.fill(building, _rng(number)):
				var goes := {} # by kind
				for template in RoomTemplate.all():
					if template.id == room.template:
						for item: Dictionary in template.furniture:
							goes[item.kind] = goes.get(item.kind, []) + [item.at]
				for item in room.furniture:
					check.call(building, room, item, goes[item.kind])


func test_pieces_in_rows_or_the_middle_stand_clear_of_the_walls() -> void:
	var seen := {}
	_each_piece(func(building: BuildingTemplate, room: Room, item: Furniture, goes: Array) -> void:
		if goes != ["rows"] and goes != ["middle"]:
			return
		seen[item.kind] = true
		var where := "%s, %s, %s" % [building.id, room.type, item.kind]
		assert_true(room.rect.grow(-BuildingTemplate.TILE).encloses(item.footprint()), where + ": a tile from every wall")
		if goes == ["middle"]:
			assert_lt(item.position.distance_to(room.rect.get_center()), BuildingTemplate.TILE, where + ": in the middle"))
	for kind: String in ["pew", "shelf", "car", "boat"]:
		assert_has(seen, kind)


func test_pieces_by_a_wall_back_onto_it_and_tall_ones_never_hide_a_window() -> void:
	var tall := [0]
	_each_piece(func(building: BuildingTemplate, room: Room, item: Furniture, goes: Array) -> void:
		if goes != ["wall"] and goes != ["end"] and goes != ["doorway"] and goes != ["wall_or_beside"]:
			return
		var back := Vector2.UP.rotated(-item.turns * PI / 2)
		var deep: float = Furniture.kinds()[item.kind].size.z
		var where := "%s, %s, %s" % [building.id, room.type, item.kind]
		var nearest: BuildingTemplate.Wall = null
		var gap := INF
		for wall in building.walls:
			if wall.along_x != (absf(back.y) > 0.5):
				continue
			var middle := building.corner(wall.at) + (Vector2(1, 0) if wall.along_x else Vector2(0, 1)) * BuildingTemplate.TILE / 2
			var off := middle - item.position
			var half := (building.thickness if wall.outside else ScentField.INSIDE_THICKNESS) / 2
			var behind := off.dot(back) - half - deep / 2
			if absf(off.dot(back.orthogonal())) < BuildingTemplate.TILE / 2 and behind > -0.01 and behind < gap:
				gap = behind
				nearest = wall
		assert_between(gap, 0.0, 0.05, where + ": against a wall")
		if nearest == null:
			return
		if item.size().y > 0.95:
			tall[0] += 1
			assert_eq(nearest.opening, BuildingTemplate.Opening.NONE, where + ": not at a window"))
	assert_gt(tall[0], 50)


func test_the_altar_is_at_the_far_end_from_the_church_door() -> void:
	for number in 30:
		var altars := 0
		for room in RoomFiller.fill(BuildingTemplate.of("church"), _rng(number)):
			for item in room.furniture:
				if item.kind == "altar":
					altars += 1
					assert_lt(item.position.y, room.rect.position.y + BuildingTemplate.TILE, "the front is at the other end")
		assert_eq(altars, 1)
