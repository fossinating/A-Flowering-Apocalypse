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
