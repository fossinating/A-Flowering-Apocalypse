extends GutTest
# What walls are made of, and where a straight line crosses them.


func _template(material: String, thickness: float) -> Dictionary:
	return {
		"id": "x", "name": "X", "kind": "home", "storeys": [1, 1], "height": 3.0, "roof": "flat", "setback": 1,
		"walls": ["#ffffff"], "roofs": ["#ffffff"], "rooms": {"A": "shed"}, "material": material, "thickness": thickness,
		"plan": ["+-+-+", "|A A|", "+ + +", "|A A|", "+D+-+"],
	}


func test_every_building_is_made_of_something_known() -> void:
	for template in BuildingTemplate.all():
		assert_has(ScentField.MATERIALS, template.material, template.id)
		assert_gt(template.thickness, 0.0, template.id)


func test_a_wall_made_of_something_unknown_is_reported() -> void:
	assert_eq(BuildingTemplate.new(_template("wood", 0.1)).faults().size(), 0)
	assert_gt(BuildingTemplate.new(_template("cheese", 0.1)).faults().size(), 0)
	assert_gt(BuildingTemplate.new(_template("wood", 0.0)).faults().size(), 0)


func test_twice_as_thick_lets_through_the_square_as_much() -> void:
	assert_almost_eq(ScentField.through("plaster", 0.2), 0.5, 0.01)
	for material: String in ScentField.MATERIALS:
		var once := ScentField.through(material, 0.1)
		assert_almost_eq(ScentField.through(material, 0.2), once * once, 0.0001, material)


func test_the_walls_hold_in_more_from_metal_to_sealed() -> void:
	var order := [
		ScentField.through("metal", 0.05), ScentField.through("wood", 0.1), ScentField.through("plaster", 0.2),
		ScentField.through("brick", 0.3), ScentField.through("stone", 0.5), ScentField.through("sealed", 0.2),
	]
	for i in range(1, order.size()):
		assert_lt(order[i], order[i - 1], "number %d" % i)


func _building(id: String, turns := 0, position := Vector3.ZERO) -> Building:
	var building := Building.new()
	building.template = id
	building.turns = turns
	building.position = position
	return building


# What each wall on the way lets through, nearest first.
func _let_through(thing: RefCounted, from: Vector3, to: Vector3) -> Array:
	return thing.crossings(from, to).map(func(crossing: Crossing) -> float: return crossing.through)


func _assert_walls(thing: RefCounted, from: Vector3, to: Vector3, expected: Array, what: String) -> void:
	var got := _let_through(thing, from, to)
	assert_eq(got.size(), expected.size(), "%s: %s" % [what, got])
	for i in mini(got.size(), expected.size()):
		assert_almost_eq(got[i], expected[i], 0.001, "%s, wall %d" % [what, i])


# The cottage is 8 by 8 m. Its front door is in the middle of (-1, 4), beside it
# and at (3, 4) are windows or wall, and inside walls split the back half off.
func test_a_line_crosses_the_outside_walls_of_a_building() -> void:
	var cottage := _building("cottage")
	var plaster := ScentField.through("plaster", 0.2)
	_assert_walls(cottage, Vector3(-3, 0, 2), Vector3(-3, 0, 10), [plaster], "out")
	_assert_walls(cottage, Vector3(-3, 0, 10), Vector3(-3, 0, 2), [plaster], "in")
	_assert_walls(cottage, Vector3(-10, 0, 2), Vector3(10, 0, 2), [plaster, plaster], "right through")
	_assert_walls(cottage, Vector3(-10, 0, 8), Vector3(10, 0, 8), [], "past it")
	_assert_walls(cottage, Vector3(3, 0, 8), Vector3(8, 0, 3), [], "past a corner")
	_assert_walls(cottage, Vector3(2, 0, 2), Vector3(6, 0, 6), [plaster], "through a corner, once")
	_assert_walls(cottage, Vector3(-3, 0, 2), Vector3(3, 0, 2), [], "inside one room")
	assert_almost_eq(cottage.crossings(Vector3(-3, 0, 2), Vector3(-3, 0, 10))[0].at, 0.25, 0.001)


func test_doorways_leak_and_windows_do_not() -> void:
	var cottage := _building("cottage")
	var plaster := ScentField.through("plaster", 0.2)
	_assert_walls(cottage, Vector3(-1, 0, 2), Vector3(-1, 0, 8), [1.0], "the front door")
	_assert_walls(cottage, Vector3(-1.7, 0, 2), Vector3(-1.7, 0, 8), [plaster], "beside the door")
	_assert_walls(cottage, Vector3(3, 0, 2), Vector3(3, 0, 8), [plaster], "a window")
	var barn := _building("barn")
	_assert_walls(barn, Vector3(0, 0, 4), Vector3(0, 0, 20), [1.0], "a gate")
	_assert_walls(barn, Vector3(1, 0, 4), Vector3(1, 0, 20), [ScentField.through("wood", 0.1)], "beside the gate's tile")


func test_inside_walls_count_as_thin_plaster() -> void:
	var cottage := _building("cottage")
	var thin := ScentField.through("plaster", 0.1)
	_assert_walls(cottage, Vector3(-3, 0, -2), Vector3(3, 0, -2), [thin], "between two rooms")
	_assert_walls(cottage, Vector3(-1, 0, -2), Vector3(-1, 0, 2), [1.0], "a doorway inside")
	_assert_walls(cottage, Vector3(-1.7, 0, -2), Vector3(-1.7, 0, 2), [thin], "beside it")


func test_a_turned_building_has_its_walls_turned(turns: int = use_parameters([0, 1, 2, 3])) -> void:
	var cottage := _building("cottage", turns, Vector3(20, 3, -12))
	var front := cottage.transform().basis.z
	var side := cottage.transform().basis.x
	for outside in cottage.ways_in(true):
		_assert_walls(cottage, outside, outside - front * 2.0, [1.0], "in at the door")
		_assert_walls(cottage, outside + side * 0.7, outside + side * 0.7 - front * 2.0,
				[ScentField.through("plaster", 0.2)], "beside it")


func test_a_single_wall_is_crossed_only_where_it_stands() -> void:
	var wall := ScentWall.new(Vector3(4, 0, -6), Vector3(4, 0, 6), "wood", 0.1)
	_assert_walls(wall, Vector3.ZERO, Vector3(10, 0, 0), [ScentField.through("wood", 0.1)], "through it")
	assert_almost_eq(wall.crossings(Vector3.ZERO, Vector3(10, 0, 0))[0].at, 0.4, 0.001)
	_assert_walls(wall, Vector3.ZERO, Vector3(3, 0, 0), [], "short of it")
	_assert_walls(wall, Vector3(0, 0, 8), Vector3(10, 0, 8), [], "past its end")
	_assert_walls(wall, Vector3.ZERO, Vector3(0, 0, 5), [], "alongside")
	_assert_walls(wall, Vector3(4, 0, -2), Vector3(4, 0, 2), [], "along it")
