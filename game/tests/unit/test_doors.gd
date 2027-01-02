extends GutTest
# The doors and barricades of a generated world: where they start, opening,
# breaking and building them, what they do to scent, and saving.

const SAVE := "user://test_doors.save"

var world: WorldMap
var doors: Doors
var pack: Pack


func before_all() -> void:
	world = WorldGenerator.generate(1)


func before_each() -> void:
	doors = Doors.new()
	doors.world = world
	pack = Pack.new()


func after_all() -> void:
	DirAccess.remove_absolute(SAVE)


# The first of a template's openings of one kind.
func _find(template: String, opening := BuildingTemplate.Opening.DOOR, outside := true) -> Vector2i:
	for key in doors.all_keys():
		var wall := doors.wall(key)
		if doors.building(key).template == template and wall.opening == opening and wall.outside == outside:
			return key
	fail_test("no such opening in a %s" % template)
	return Doors.NOWHERE


# What gets through an opening, on a straight line through its middle.
func _through(key: Vector2i) -> float:
	var building := doors.building(key)
	var middle := doors.middle(key)
	var out := doors.facing(key)
	var crossings := building.crossings(middle + out * 0.5, middle - out * 0.5)
	assert_eq(crossings.size(), 1, "one wall")
	return crossings[0].through


func test_every_doorway_and_wide_opening_is_there_and_no_window() -> void:
	var expected := 0
	for building in world.buildings:
		for wall in building.plan().walls:
			expected += int(wall.opening >= BuildingTemplate.Opening.DOOR)
	assert_eq(doors.all_keys().size(), expected)
	assert_gt(expected, 1000)
	for key in doors.all_keys():
		if doors.wall(key).opening == BuildingTemplate.Opening.GATE:
			assert_eq(doors.leaf(key), Doors.Leaf.NONE, "a wide opening has no door")


func test_doors_start_as_a_mix_that_is_the_same_each_time() -> void:
	var other := Doors.new()
	other.world = WorldGenerator.generate(1)
	var count := {true: {}, false: {}}
	var different := 0
	for key in doors.all_keys():
		different += int(doors.leaf(key) != other.leaf(key))
		assert_false(doors.barricaded(key))
		if doors.wall(key).opening == BuildingTemplate.Opening.DOOR:
			var outside := doors.wall(key).outside
			count[outside][doors.leaf(key)] = count[outside].get(doors.leaf(key), 0) + 1
	assert_eq(different, 0)
	assert_gt(count[true][Doors.Leaf.SHUT], count[true][Doors.Leaf.OPEN], "outside mostly shut")
	assert_gt(count[false][Doors.Leaf.OPEN], count[false][Doors.Leaf.SHUT], "inside mostly open")
	for outside: bool in count:
		assert_gt(count[outside][Doors.Leaf.NONE], 0, "a few broken")
		assert_lt(count[outside][Doors.Leaf.NONE], count[outside][Doors.Leaf.SHUT] + count[outside][Doors.Leaf.OPEN])


func test_a_shut_door_holds_scent_in_until_it_is_opened() -> void:
	var key := _find("cottage")
	doors.put(key, Doors.Leaf.OPEN)
	assert_eq(_through(key), 1.0)
	assert_true(doors.toggle(key))
	assert_true(doors.blocks(key))
	assert_almost_eq(_through(key), ScentField.through("wood", 0.1), 0.001)
	assert_true(doors.toggle(key))
	assert_false(doors.blocks(key))
	assert_eq(_through(key), 1.0)


func test_a_barricade_holds_scent_in_and_more_with_a_shut_door() -> void:
	var key := _find("cottage")
	doors.put(key, Doors.Leaf.OPEN, true)
	var boards := _through(key)
	assert_lt(boards, 1.0)
	doors.put(key, Doors.Leaf.SHUT)
	var door := _through(key)
	assert_gt(boards, door, "boards have gaps")
	doors.put(key, Doors.Leaf.SHUT, true)
	assert_almost_eq(_through(key), door * boards, 0.001)


func test_a_barricaded_gate_holds_scent_in() -> void:
	var key := _find("barn", BuildingTemplate.Opening.GATE)
	assert_eq(_through(key), 1.0)
	assert_false(doors.blocks(key))
	doors.put(key, Doors.Leaf.NONE, true)
	assert_lt(_through(key), 1.0)
	assert_true(doors.blocks(key))


func test_beside_a_shut_door_is_still_the_wall() -> void:
	var key := _find("cottage")
	doors.put(key, Doors.Leaf.SHUT, true)
	var side := Vector3.UP.cross(doors.facing(key)) * 0.8
	var middle := doors.middle(key) + side
	var crossings := doors.building(key).crossings(middle + doors.facing(key) * 0.5, middle - doors.facing(key) * 0.5)
	assert_almost_eq(crossings[0].through, ScentField.through("plaster", 0.2), 0.001)


func test_one_door_changes_only_its_own_building() -> void:
	var key := _find("cottage")
	var others := doors.all_keys().filter(func(k: Vector2i) -> bool:
		return k.y == key.y and k.x != key.x and doors.building(k).template == "cottage")
	assert_gt(others.size(), 0)
	for other: Vector2i in others:
		doors.put(other, Doors.Leaf.OPEN)
	doors.put(key, Doors.Leaf.SHUT)
	for other: Vector2i in others:
		assert_eq(_through(other), 1.0)


func test_a_door_breaks_after_enough_hits_and_leaves_planks() -> void:
	var key := _find("cottage")
	doors.put(key, Doors.Leaf.SHUT)
	assert_false(doors.hit(key, Doors.DOOR_HEALTH - 1.0, pack))
	assert_true(doors.blocks(key), "damaged, not broken")
	assert_eq(pack.items.size(), 0)
	assert_true(doors.hit(key, 1.0, pack))
	assert_eq(doors.leaf(key), Doors.Leaf.NONE)
	assert_eq(_through(key), 1.0)
	assert_eq(pack.items, {"planks": 2} as Dictionary[String, int])
	assert_false(doors.hit(key, 50.0, pack), "nothing left to hit")
	assert_false(doors.toggle(key), "nor to shut")


func test_a_barricade_breaks_before_the_door_behind_it() -> void:
	var key := _find("cottage")
	doors.put(key, Doors.Leaf.SHUT, true)
	assert_false(doors.toggle(key), "nailed shut")
	assert_true(doors.hit(key, Doors.BOARDS_HEALTH, pack))
	assert_false(doors.barricaded(key))
	assert_eq(doors.leaf(key), Doors.Leaf.SHUT)
	assert_eq(pack.items, {"planks": 1} as Dictionary[String, int])
	assert_true(doors.hit(key, Doors.DOOR_HEALTH))
	assert_false(doors.blocks(key))


func test_building_uses_planks_and_nails() -> void:
	var key := _find("cottage")
	doors.put(key, Doors.Leaf.NONE)
	assert_eq(doors.build(key, pack), Doors.Part.NOTHING, "with nothing to build from")
	pack.add("planks", 6)
	pack.add("nails", 2)
	assert_eq(doors.build(key, pack), Doors.Part.DOOR)
	assert_eq(doors.leaf(key), Doors.Leaf.SHUT)
	assert_eq(pack.items, {"planks": 2, "nails": 1} as Dictionary[String, int])
	assert_eq(doors.build(key, pack), Doors.Part.BARRICADE)
	assert_true(doors.barricaded(key))
	assert_eq(pack.items.size(), 0)
	pack.add("planks", 9)
	pack.add("nails", 9)
	assert_eq(doors.build(key, pack), Doors.Part.NOTHING, "nothing left to build")
	assert_eq(pack.items["planks"], 9)


func test_an_empty_doorway_gets_a_barricade_when_a_door_costs_too_much() -> void:
	var key := _find("cottage")
	doors.put(key, Doors.Leaf.NONE)
	pack.add("planks", 2)
	pack.add("nails")
	assert_eq(doors.build(key, pack), Doors.Part.BARRICADE)
	assert_true(doors.blocks(key))


func test_a_wide_opening_only_gets_a_barricade() -> void:
	var key := _find("barn", BuildingTemplate.Opening.GATE)
	pack.add("planks", 20)
	pack.add("nails", 20)
	assert_eq(doors.build(key, pack), Doors.Part.BARRICADE)
	assert_eq(doors.build(key, pack), Doors.Part.NOTHING)
	assert_eq(doors.leaf(key), Doors.Leaf.NONE)


func test_taking_a_barricade_down_gives_the_planks_back() -> void:
	var key := _find("barn", BuildingTemplate.Opening.GATE)
	assert_false(doors.take_down(key, pack))
	pack.add("planks", 2)
	pack.add("nails", 1)
	doors.build(key, pack)
	assert_true(doors.take_down(key, pack))
	assert_false(doors.blocks(key))
	assert_eq(pack.items, {"planks": 2} as Dictionary[String, int])


func test_a_new_door_is_whole() -> void:
	var key := _find("cottage")
	doors.put(key, Doors.Leaf.SHUT)
	doors.hit(key, Doors.DOOR_HEALTH)
	pack.add("planks", 4)
	pack.add("nails")
	doors.build(key, pack)
	assert_false(doors.hit(key, Doors.DOOR_HEALTH - 1.0))
	assert_true(doors.blocks(key))


func test_a_ray_finds_the_opening_it_goes_through() -> void:
	var key := _find("cottage")
	var from := doors.middle(key) + doors.facing(key) * 1.5 + Vector3.UP * 1.6
	assert_eq(doors.looked_at(from, -doors.facing(key), 2.2), key)
	assert_eq(doors.looked_at(from, doors.facing(key), 2.2), Doors.NOWHERE, "looking away")
	assert_eq(doors.looked_at(from, -doors.facing(key), 1.0), Doors.NOWHERE, "too far")
	assert_eq(doors.looked_at(from + Vector3.UP * 2.0, -doors.facing(key), 2.2), Doors.NOWHERE, "over it")
	var side := Vector3.UP.cross(doors.facing(key)) * 0.8
	assert_eq(doors.looked_at(from + side, -doors.facing(key), 2.2), Doors.NOWHERE, "beside it")


func test_outlines_change_as_soon_as_a_door_does() -> void:
	var scent := ScentField.new()
	scent.wind_drifts = false
	scent.world = world
	doors.changed.connect(func(_key: Vector2i) -> void: scent.rebuilt())
	var key := _find("cottage")
	doors.put(key, Doors.Leaf.OPEN)
	var out := doors.facing(key)
	var fire := scent.add_source("cooking_fire", doors.middle(key) - out * 1.0)
	var far := scent.outline(fire)
	doors.toggle(key)
	var near := scent.outline(fire)
	assert_ne(far, near)
	var nose := doors.middle(key) + out * 24.0
	assert_eq(scent.smell_at(nose).strongest, "", "not through the shut door")
	doors.toggle(key)
	assert_eq(scent.smell_at(nose).strongest, fire)
	assert_eq(scent.outline(fire), far)


func _simulation(of: Doors) -> Simulation:
	var sim := Simulation.new(1)
	sim.add_system("doors", of)
	return sim


# As main.gd does it: the world may be made before or after the load.
func test_a_load_brings_changed_doors_back(world_first: bool = use_parameters([true, false])) -> void:
	var opened := _find("cottage")
	var nailed := _find("barn", BuildingTemplate.Opening.GATE)
	doors.put(opened, Doors.Leaf.SHUT)
	doors.hit(opened, Doors.DOOR_HEALTH - 5.0)
	doors.put(nailed, Doors.Leaf.NONE, true)
	assert_eq(SaveFile.write(SAVE, _simulation(doors)), OK)
	doors = Doors.new()
	if world_first:
		doors.world = world
		doors.put(_find("pub"), Doors.Leaf.NONE, true)
	assert_eq(SaveFile.read(SAVE, _simulation(doors)), OK)
	if not world_first:
		doors.world = world
	assert_true(doors.barricaded(nailed))
	assert_lt(_through(nailed), 1.0)
	assert_lt(_through(opened), 1.0)
	assert_true(doors.hit(opened, 5.0), "the damage too")
	assert_false(doors.barricaded(_find("pub")), "what the save hasn't changed is as it was")


func test_only_changed_doors_are_saved() -> void:
	assert_eq(doors.to_dict()["changed"].size(), 0)
	doors.put(_find("cottage"), Doors.Leaf.NONE)
	assert_eq(doors.to_dict()["changed"].size(), 1)
