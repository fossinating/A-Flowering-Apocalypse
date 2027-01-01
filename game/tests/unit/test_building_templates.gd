extends GutTest
# The building, room and furniture files in data/, and how rooms are filled.

const PLAYER_RADIUS := 0.35
const STEP := 0.2 # metres between the places tried when walking a building
const TRIES := 6 # fillings of each building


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
		"walls": ["#ffffff"], "roofs": ["#ffffff"], "rooms": {"A": "shed"},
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
			gap = BuildingTemplate.TILE - BuildingTemplate.WALL
		var side := (BuildingTemplate.TILE - gap) / 2
		var spans: Array = [[0.0, BuildingTemplate.TILE]] if gap == 0.0 else [[0.0, side], [BuildingTemplate.TILE - side, BuildingTemplate.TILE]]
		for span: Array in spans:
			var a := template.corner(wall.at)
			var half := BuildingTemplate.WALL / 2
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


func test_furniture_stays_in_its_room_and_apart() -> void:
	for template in BuildingTemplate.all():
		for i in TRIES:
			for room in RoomFiller.fill(template, _rng(i)):
				var inside := room.rect.grow(-BuildingTemplate.WALL / 2 + 0.01)
				for a in room.furniture.size():
					var one := room.furniture[a].footprint()
					assert_true(inside.encloses(one), "%s: %s in the %s" % [template.id, room.furniture[a].kind, room.template])
					for b in a:
						assert_false(one.grow(-0.01).intersects(room.furniture[b].footprint()), "%s: %s" % [template.id, room.template])
