extends GutTest
# What a nose standing somewhere can smell: sources, masks and wind.

const HOUR := 60 * 10 # ticks in an in-game hour
const EAST := Vector3.RIGHT
const WEST := Vector3.LEFT

var sim: Simulation
var field: ScentField
var body: BodyScent


func before_each() -> void:
	sim = Simulation.new(7)
	field = ScentField.new()
	field.wind_drifts = false
	sim.add_system("scent", field)
	body = BodyScent.new()
	field.add_body("player", body)


func _run(ticks: int) -> void:
	for i in ticks:
		sim.step()


# How far from the origin a nose still smells something, found by walking away.
func _smelled_from(direction := EAST) -> float:
	var far := 0.0
	for i in range(1, 1000):
		var distance := i * 0.1
		if field.smell_at(direction * distance).total > 0.0:
			far = distance
	return far


func test_an_empty_field_smells_of_nothing() -> void:
	var smelled := field.smell_at(Vector3.ZERO)
	assert_eq(smelled.total, 0.0)
	assert_eq(smelled.strongest, "")


# The evidence: every source, mask and wind effect, and how far away the scent
# at the origin is smelled from before and after it.
func test_every_effect_changes_how_far_away_it_is_smelled() -> void:
	var sweaty := func() -> void: body.sweat = 40.0
	var fire := func() -> void: field.add_source("cooking_fire", Vector3.ZERO)
	var nothing := func() -> void: pass
	var rows: Array = [
		# effect, set up, change, before, after, which way the nose is
		["SOURCES"],
		["Sweat", nothing, func() -> void: body.exert(8.0), 0.0, 8.0, EAST],
		["Sweat, heavy load", nothing, func() -> void: body.heavy_load = true; body.exert(8.0), 0.0, 12.0, EAST],
		["Sweat, summer heat", nothing, func() -> void: body.hot = true; body.exert(8.0), 0.0, 12.0, EAST],
		["Blood, 10 s bleeding", nothing, func() -> void: body.bleeding = true; _tick_body(100), 0.0, 10.0, EAST],
		["Fighting, 10 swings", nothing, func() -> void: _swing(10), 0.0, 5.0, EAST],
		["Cooking fire lit", nothing, fire, 0.0, 30.0, EAST],
		["Cooking fire put out", fire, func() -> void: field.set_lit("cooking_fire_1", false), 30.0, 0.0, EAST],
		["Fresh corpse", nothing, func() -> void: field.add_source("corpse", Vector3.ZERO), 0.0, 20.0, EAST],
		["Corpse after 2 days", func() -> void: field.add_source("corpse", Vector3.ZERO), func() -> void: _run(48 * HOUR), 20.0, 40.0, EAST],
		["Spoiled food", nothing, func() -> void: field.add_source("spoiled_food", Vector3.ZERO), 0.0, 5.0, EAST],
		["Waste", nothing, func() -> void: field.add_source("waste", Vector3.ZERO), 0.0, 10.0, EAST],
		["MASKS AND REMOVAL, on 40 m of sweat"],
		["1 flower worn", sweaty, func() -> void: body.flowers = 1, 40.0, 35.0, EAST],
		["3 flowers worn", sweaty, func() -> void: body.flowers = 3, 40.0, 25.0, EAST],
		["Light perfume", sweaty, func() -> void: body.wear_perfume("light"), 40.0, 30.0, EAST],
		["Strong perfume", sweaty, func() -> void: body.wear_perfume("strong"), 40.0, 10.0, EAST],
		["Strong perfume worn off", func() -> void: body.sweat = 40.0; body.wear_perfume("strong"), func() -> void: _tick_body(2 * HOUR), 10.0, 40.0, EAST],
		["Bloomed dead 7 m away", sweaty, func() -> void: field.add_source("bloomed_dead", Vector3(0, 0, 7)), 40.0, 0.0, EAST],
		["Washing for 15 s", sweaty, func() -> void: body.washing = true; _tick_body(150), 40.0, 25.0, EAST],
		["WIND, full strength blowing east, on 40 m of sweat"],
		["Nose downwind", sweaty, func() -> void: field.wind = Vector2(1, 0), 40.0, 60.0, EAST],
		["Nose upwind", sweaty, func() -> void: field.wind = Vector2(1, 0), 40.0, 20.0, WEST],
		["Nose across the wind", sweaty, func() -> void: field.wind = Vector2(1, 0), 40.0, 40.0, Vector3.BACK],
		["Nose downwind, half strength", sweaty, func() -> void: field.wind = Vector2(0.5, 0), 40.0, 50.0, EAST],
		["WALLS, one 4 m east of a cooking fire"],
		["Metal sheet, 5 cm", fire, _wall_east.bind("metal", 0.05), 30.0, 24.0, EAST],
		["Wood, 10 cm", fire, _wall_east.bind("wood", 0.1), 30.0, 23.2, EAST],
		["Plaster, 20 cm", fire, _wall_east.bind("plaster", 0.2), 30.0, 17.1, EAST],
		["Concrete, 25 cm", fire, _wall_east.bind("concrete", 0.25), 30.0, 12.2, EAST],
		["Brick, 30 cm", fire, _wall_east.bind("brick", 0.3), 30.0, 11.8, EAST],
		["Stone, 50 cm", fire, _wall_east.bind("stone", 0.5), 30.0, 8.7, EAST],
		["Sealed, 20 cm", fire, _wall_east.bind("sealed", 0.2), 30.0, 6.6, EAST],
		["Behind the nose", fire, _wall_east.bind("stone", 0.5), 30.0, 30.0, WEST],
	]
	print("\n  %-32s %8s %8s" % ["Smelled from (metres)", "before", "after"])
	for row: Array in rows:
		if row.size() == 1:
			print("\n  " + row[0])
			continue
		before_each()
		row[1].call()
		var before := _smelled_from(row[5])
		row[2].call()
		var after := _smelled_from(row[5])
		print("  %-32s %8.1f %8.1f" % [row[0], before, after])
		assert_almost_eq(before, row[3], 0.11, row[0] + ", before")
		assert_almost_eq(after, row[4], 0.11, row[0] + ", after")


func _tick_body(ticks: int) -> void:
	for i in ticks:
		body.tick()


func _swing(times: int) -> void:
	for i in times:
		body.swing()


func test_a_corpse_stops_getting_stronger_once_rotted() -> void:
	var corpse := field.add_source("corpse", Vector3.ZERO)
	_run(72 * HOUR)
	assert_almost_eq(field.reach(corpse, EAST), 40.0, 0.001)


func test_a_scent_is_stronger_up_close() -> void:
	field.add_source("cooking_fire", Vector3.ZERO)
	assert_almost_eq(field.smell_at(EAST * 10).total, 3.0, 0.001)
	assert_almost_eq(field.smell_at(EAST * 20).total, 1.5, 0.001)
	assert_almost_eq(field.smell_at(Vector3.ZERO).total, 30.0, 0.001, "no blow-up on top of it")


func test_scents_add_up_and_the_strongest_one_leads() -> void:
	field.add_source("waste", Vector3(4, 0, 0)) # 10 / 4 = 2.5
	var fire := field.add_source("cooking_fire", Vector3(-10, 0, 0)) # 30 / 10 = 3
	var smelled := field.smell_at(Vector3.ZERO)
	assert_almost_eq(smelled.total, 5.5, 0.001)
	assert_eq(smelled.strongest, fire)
	assert_eq(smelled.position, Vector3(-10, 0, 0))
	assert_almost_eq(smelled.strength, 3.0, 0.001)


func test_faint_scents_do_not_add_up_beyond_their_own_reach() -> void:
	for i in 5:
		field.add_source("waste", Vector3.ZERO)
	assert_eq(field.smell_at(EAST * 10.5).total, 0.0)


func test_wind_can_change_which_scent_leads() -> void:
	var west := field.add_source("waste", WEST * 5)
	var east := field.add_source("waste", EAST * 5)
	field.wind = Vector2(1, 0)
	assert_eq(field.smell_at(Vector3.ZERO).strongest, west, "blown over from the west")
	field.wind = Vector2(-1, 0)
	assert_eq(field.smell_at(Vector3.ZERO).strongest, east)


func test_wind_is_never_stronger_than_full() -> void:
	field.wind = Vector2(10, 0)
	body.sweat = 40.0
	assert_almost_eq(_smelled_from(), 60.0, 0.11)


func test_a_nose_does_not_smell_itself() -> void:
	body.sweat = 40.0
	assert_eq(field.smell_at(Vector3.ZERO, "player").total, 0.0)


func test_a_scent_follows_its_body() -> void:
	body.sweat = 5.0
	body.position = EAST * 50
	assert_eq(field.smell_at(Vector3.ZERO).total, 0.0)
	assert_eq(field.smell_at(EAST * 48).position, EAST * 50)


func test_removed_things_stop_smelling() -> void:
	var waste := field.add_source("waste", Vector3.ZERO)
	body.sweat = 40.0
	field.remove(waste)
	field.remove("player")
	assert_eq(field.smell_at(EAST).total, 0.0)


# It hides what's near the bloom, not what's near the nose.
func test_a_bloomed_dead_hides_only_what_is_within_eight_metres_of_it() -> void:
	var corpse := field.add_source("corpse", Vector3.ZERO)
	var bloom := field.add_source("bloomed_dead", EAST * 8)
	assert_eq(field.smell_at(WEST * 5).total, 0.0, "hides other scents too")
	field.remove(bloom)
	field.add_source("bloomed_dead", EAST * 8.1)
	assert_eq(field.smell_at(EAST * 8.1).strongest, corpse, "smelled from under the bloom")


func test_wind_drifts_slowly_by_itself() -> void:
	field.wind_drifts = true
	var seen: Array[Vector2] = []
	var biggest := 0.0
	for hour in 5:
		for i in HOUR:
			var last := field.wind
			sim.step()
			biggest = maxf(biggest, last.distance_to(field.wind))
		seen.append(field.wind)
	for i in range(1, seen.size()):
		assert_ne(seen[i], seen[i - 1], "changed in hour %d" % i)
	assert_lt(biggest, 0.01, "no gusts from one tick to the next")


func test_wind_holds_still_when_told_to() -> void:
	field.wind = Vector2(0.3, 0.4)
	_run(3 * HOUR)
	assert_eq(field.wind, Vector2(0.3, 0.4))


func test_a_loaded_field_carries_on_exactly() -> void:
	field.wind_drifts = true
	field.add_source("corpse", EAST * 3)
	field.set_lit(field.add_source("cooking_fire", WEST * 3), false)
	field.add_source("bloomed_dead", EAST * 100)
	_run(HOUR + 50)
	var path := "user://test_scent_field.save"
	assert_eq(SaveFile.write(path, sim), OK)
	var loaded_sim := Simulation.new()
	var loaded := ScentField.new()
	loaded_sim.add_system("scent", loaded)
	assert_eq(SaveFile.read(path, loaded_sim), OK)
	DirAccess.remove_absolute(path)
	for i in 3:
		assert_eq(loaded.to_dict(), field.to_dict())
		assert_eq(loaded.smell_at(Vector3.ZERO), field.smell_at(Vector3.ZERO))
		_run(HOUR)
		for j in HOUR:
			loaded_sim.step()
	assert_eq(loaded.add_source("waste", Vector3.ZERO), field.add_source("waste", Vector3.ZERO), "new ids don't clash")


func test_says_what_kind_of_thing_each_scent_is() -> void:
	assert_eq(field.kind_of(field.add_source("waste", Vector3.ZERO)), "waste")
	assert_eq(field.kind_of("player"), "body")


# A wall across the way east of the origin.
func _wall_east(material: String, thickness: float) -> void:
	field.add_wall("wall", ScentWall.new(Vector3(4, 0, -20), Vector3(4, 0, 20), material, thickness))


# A world with nothing in it but one building at the origin.
func _build(template: String, turns := 0) -> Building:
	var map := WorldMap.new(1, 200)
	var building := Building.new()
	building.template = template
	building.turns = turns
	map.buildings.append(building)
	field.world = map
	return building


func _thick_plaster() -> float:
	return ScentField.through("plaster", 0.2)


func test_a_smell_indoors_reaches_less_far_outside() -> void:
	var fire := field.add_source("cooking_fire", Vector3(0, 0, 1.5))
	assert_almost_eq(field.reach(fire, EAST), 30.0, 0.001, "nothing built")
	_build("cottage")
	assert_almost_eq(field.reach(fire, EAST), 4.0 + 26.0 * _thick_plaster(), 0.001)
	field.world = null
	assert_almost_eq(field.reach(fire, EAST), 30.0, 0.001)


func test_a_doorway_lets_it_out_and_a_window_does_not() -> void:
	_build("cottage")
	var fire := field.add_source("cooking_fire", Vector3(-1, 0, 1.5))
	assert_almost_eq(field.reach(fire, Vector3.BACK), 30.0, 0.001, "south, through the front door")
	assert_almost_eq(field.reach(fire, Vector3.FORWARD), 5.5 + 24.5 * _thick_plaster(), 0.001,
			"north, through the doorway inside and then a window")


func test_a_smell_outdoors_is_fainter_indoors() -> void:
	_build("cottage")
	var fire := field.add_source("cooking_fire", Vector3(22, 0, 1.5))
	var far := 18.0 + 12.0 * _thick_plaster() # ends inside the house
	assert_eq(field.smell_at(Vector3(22 - far + 0.1, 0, 1.5)).strongest, fire)
	assert_eq(field.smell_at(Vector3(22 - far - 0.1, 0, 1.5)).strongest, "")


func test_a_house_in_the_way_counts_both_its_walls() -> void:
	_build("cottage")
	var fire := field.add_source("cooking_fire", Vector3(5, 0, 1.5))
	field.wind = Vector2(-1, 0)
	var left := ((45.0 - 1.0) * _thick_plaster() - 8.0) * _thick_plaster()
	assert_almost_eq(field.reach(fire, WEST), 9.0 + left, 0.001)


func test_a_nose_indoors_smells_by_the_walls_between() -> void:
	_build("cottage")
	field.add_source("cooking_fire", Vector3(0, 0, 1.5))
	assert_almost_eq(field.smell_at(Vector3(2, 0, 1.5)).total, 15.0, 0.001, "in the same room")
	assert_almost_eq(field.smell_at(Vector3(8, 0, 1.5)).total, (4.0 + 26.0 * _thick_plaster()) / 8.0, 0.001, "outside")
	field.remove("cooking_fire_1")
	field.add_source("cooking_fire", Vector3(-3, 0, -2))
	var next_door := 3.0 + 27.0 * ScentField.through("plaster", 0.1)
	assert_almost_eq(field.smell_at(Vector3(3, 0, -2)).total, next_door / 6.0, 0.001, "in the next room")


func test_thicker_and_better_walls_hold_more_in() -> void:
	var fire := field.add_source("cooking_fire", Vector3(0, 0, 1.5))
	var reached: Array[float] = []
	for template: String in ["shed", "cottage", "church"]:
		_build(template)
		reached.append(field.reach(fire, EAST))
	assert_gt(reached[0], reached[1], "a shed and a cottage")
	assert_gt(reached[1], reached[2], "a cottage and a church")
	field.world = null
	_wall_east("wood", 0.1)
	var thin := field.reach(fire, EAST)
	_wall_east("wood", 0.3)
	assert_lt(field.reach(fire, EAST), thin)
	field.remove_wall("wall")
	assert_almost_eq(field.reach(fire, EAST), 30.0, 0.001, "taken down")


func test_a_body_indoors_is_hidden_the_same_way() -> void:
	_build("cottage")
	body.position = Vector3(0, 0, 1.5)
	body.sweat = 40.0
	assert_almost_eq(field.reach("player", EAST), 4.0 + 36.0 * _thick_plaster(), 0.001)


func test_the_reach_is_where_a_nose_stops_smelling_it(turns: int = use_parameters([0, 1, 2, 3])) -> void:
	_build("cottage", turns)
	field.wind = Vector2(0.4, -0.3)
	_wall_east("brick", 0.3)
	for source: Vector3 in [Vector3(0.7, 0, 1.3), Vector3(-9, 0, -3)]:
		var fire := field.add_source("cooking_fire", source)
		var wrong := PackedInt32Array()
		for i in 72:
			var direction := Vector3.RIGHT.rotated(Vector3.UP, TAU * (i + 0.3) / 72)
			var far := field.reach(fire, direction)
			var inside: String = field.smell_at(source + direction * (far - 0.01), "player").strongest
			var outside: String = field.smell_at(source + direction * (far + 0.01), "player").strongest
			if inside != fire or outside != "":
				wrong.append(i)
		assert_eq(wrong, PackedInt32Array(), "from %s" % source)
		field.remove(fire)


func test_the_outline_is_the_reach_all_the_way_round(turns: int = use_parameters([0, 1, 2, 3])) -> void:
	var building := _build("cottage", turns)
	field.wind = Vector2(0.4, -0.3)
	_wall_east("brick", 0.3)
	var source := building.transform() * Vector3(0.7, 0, 1.3)
	var fire := field.add_source("cooking_fire", source)
	var outline := field.outline(fire)
	assert_gt(outline.size(), 96, "more where the walls are")
	var last := -1.0
	var wrong := 0
	var unordered := 0
	for offset in outline:
		var angle := fposmod(atan2(-offset.z, offset.x), TAU)
		unordered += int(angle < last - 0.000001)
		last = angle
		wrong += int(absf(field.reach(fire, offset) - offset.length()) > 0.01)
	assert_eq(unordered, 0, "in order of angle")
	assert_eq(wrong, 0, "each point is as far as it reaches that way")


func test_the_outline_does_not_miss_a_narrow_doorway() -> void:
	_build("cottage")
	var fire := field.add_source("cooking_fire", Vector3(-1, 0, 1.5))
	var longest := 0.0
	for offset in field.outline(fire, 5): # none of the five goes through the door
		if offset.z > 0.0 and offset.length() > longest:
			longest = offset.length()
	assert_almost_eq(longest, 30.0, 0.01)


func test_what_cannot_be_smelled_has_no_outline() -> void:
	var fire := field.add_source("cooking_fire", Vector3.ZERO)
	field.set_lit(fire, false)
	assert_eq(field.outline(fire).size(), 0)


func test_an_outline_is_kept_until_something_changes() -> void:
	_build("church")
	body.position = Vector3(0.5, 0, 1.5)
	body.sweat = 40.0
	var start := Time.get_ticks_usec()
	var first := field.outline("player")
	var once := Time.get_ticks_usec() - start
	start = Time.get_ticks_usec()
	for i in 50:
		assert_eq(field.outline("player").size(), first.size())
	assert_lt(Time.get_ticks_usec() - start, once * 10, "not worked out again each time")


func test_a_kept_outline_is_not_shown_once_it_is_wrong(change: String = use_parameters([
	"position", "scent", "wind", "wall added", "wall removed", "world", "bloom",
])) -> void:
	body.sweat = 20.0
	if change == "wall removed":
		_wall_east("stone", 0.5)
	if change == "position": # built beforehand, so only the move can tell
		field.add_wall("w", ScentWall.new(Vector3(-9, 0, 5), Vector3(9, 0, 5), "stone", 0.5))
	var before := field.outline("player")
	match change:
		"position": body.position = Vector3(0, 0, 3)
		"scent": body.sweat = 25.0
		"wind": field.wind = Vector2(0.5, 0)
		"wall added": _wall_east("stone", 0.5)
		"wall removed": field.remove_wall("wall")
		"world": _build("cottage")
		"bloom": field.add_source("bloomed_dead", Vector3(3, 0, 0))
	assert_ne(field.outline("player"), before)
