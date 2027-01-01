extends GutTest
# A zombie's mind on its own, walked over empty ground by the test.

const PLAYER := Vector3(12, 0, 0)

var sim: Simulation
var field: ScentField
var zombies: Zombies
var mind: ZombieMind
var body: BodyScent


func before_each() -> void:
	sim = Simulation.new(7)
	field = ScentField.new()
	field.wind_drifts = false
	zombies = Zombies.new(field)
	sim.add_system("scent", field)
	sim.add_system("zombies", zombies)
	body = BodyScent.new()
	body.position = PLAYER
	field.add_body("player", body)
	mind = zombies.minds[zombies.add(Vector3.ZERO)]


# Runs the sim, moving every zombie straight at its target.
func _run(seconds: float) -> void:
	for i in roundi(seconds * Simulation.TICKS_PER_SECOND):
		sim.step()
		for each: ZombieMind in zombies.minds.values():
			each.position = each.position.move_toward(each.target, each.speed() / Simulation.TICKS_PER_SECOND)


func _distance() -> float:
	return mind.position.distance_to(body.position)


func test_finds_a_sweaty_player_and_stops_in_front_of_them() -> void:
	body.sweat = 20.0
	_run(0.1)
	assert_eq(mind.state, ZombieMind.State.TRACK)
	assert_eq(mind.target, PLAYER)
	_run(6)
	assert_lt(_distance(), ZombieMind.STOP_AT + 0.01)
	assert_gt(_distance(), 0.5, "not on top of them")
	assert_eq(mind.speed(), 0.0)


func test_ignores_a_player_too_far_away_to_smell() -> void:
	body.sweat = 5.0
	_run(0.1)
	assert_eq(mind.state, ZombieMind.State.WANDER)


func test_smells_downwind_but_not_upwind() -> void:
	body.sweat = 12.5
	field.wind = Vector2.RIGHT # away from the zombie
	_run(0.1)
	assert_eq(mind.state, ZombieMind.State.WANDER)
	field.wind = Vector2.LEFT # towards it
	_run(0.1)
	assert_eq(mind.state, ZombieMind.State.TRACK)


func test_follows_a_moving_player() -> void:
	body.sweat = 20.0
	_run(1)
	body.position = Vector3(5, 0, 10)
	_run(0.1)
	assert_eq(mind.target, body.position)


func test_goes_for_the_strongest_smell() -> void:
	body.sweat = 14.0
	field.add_source("corpse", Vector3(-6, 0, 0))
	_run(0.1)
	assert_eq(mind.target, Vector3(-6, 0, 0))


func test_loses_a_masked_player_who_walks_off() -> void:
	body.sweat = 20.0
	_run(1)
	body.wear_perfume("strong")
	body.position = Vector3(12, 0, 30)
	_run(0.1)
	assert_eq(mind.state, ZombieMind.State.SEARCH)
	assert_eq(mind.target, PLAYER, "goes to where it last smelled them")
	_run(3)
	assert_lt(mind.position.distance_to(PLAYER), 3.0, "and gets there")
	for i in 8:
		_run(1)
		assert_eq(mind.state, ZombieMind.State.SEARCH)
		assert_lt(mind.position.distance_to(PLAYER), ZombieMind.SEARCH_RADIUS + 0.1, "looks around there")
	_run(6)
	assert_eq(mind.state, ZombieMind.State.WANDER, "gives up")
	assert_gt(_distance(), 15.0, "never found them")


func test_gives_up_on_a_spot_it_cannot_get_to() -> void:
	body.sweat = 20.0
	_run(0.1)
	body.wear_perfume("strong")
	for i in 60 * Simulation.TICKS_PER_SECOND:
		sim.step() # stuck: it never moves
	assert_eq(mind.state, ZombieMind.State.WANDER)


func test_picks_the_trail_up_again() -> void:
	body.sweat = 20.0
	_run(1)
	body.wear_perfume("strong")
	_run(2)
	assert_eq(mind.state, ZombieMind.State.SEARCH)
	body.sweat = 60.0 # more than the perfume hides
	_run(0.1)
	assert_eq(mind.state, ZombieMind.State.TRACK)


func test_wanders_slowly_and_not_on_the_spot() -> void:
	var visited: Array[Vector3] = []
	for i in 30:
		_run(1)
		assert_lte(mind.speed(), ZombieMind.WANDER_SPEED)
		visited.append(mind.position)
	var furthest := 0.0
	for spot in visited:
		furthest = maxf(furthest, spot.length())
	assert_gt(furthest, 2.0)


func test_a_removed_zombie_is_gone() -> void:
	var id := zombies.add(Vector3(3, 0, 0))
	assert_eq(zombies.minds.size(), 2)
	zombies.remove(id)
	assert_eq(zombies.minds.size(), 1)
	assert_ne(zombies.add(Vector3.ZERO), id, "ids aren't used twice")


# Saved while searching, then both copies must live the same future.
func test_a_loaded_zombie_carries_on_exactly() -> void:
	body.sweat = 20.0
	_run(1)
	body.wear_perfume("strong")
	_run(5)
	assert_eq(mind.state, ZombieMind.State.SEARCH)
	var saved := sim.to_dict()
	_run(30)
	var expected := sim.to_dict()
	assert_eq(sim.from_dict(saved), OK)
	assert_eq_deep(sim.to_dict(), saved)
	_run(30)
	assert_eq_deep(sim.to_dict(), expected)


# A route round a wall is longer than the straight line through it.
func test_carries_on_while_the_way_round_is_long() -> void:
	body.sweat = 20.0
	body.position = Vector3(1, 0, 0)
	_run(0.1)
	mind.way_left = 6.0
	assert_eq(mind.speed(), ZombieMind.TRACK_SPEED)
	mind.way_left = 1.0
	assert_eq(mind.speed(), 0.0)


func test_has_not_arrived_at_a_spot_it_still_has_to_walk_round_to() -> void:
	body.sweat = 20.0
	body.position = Vector3(1, 0, 0)
	_run(0.1)
	body.wear_perfume("strong")
	body.position = Vector3(1, 0, 60)
	mind.way_left = 6.0
	_run(2)
	assert_eq(mind.state, ZombieMind.State.SEARCH)
	assert_eq(mind.speed(), ZombieMind.TRACK_SPEED, "still on the way")
	mind.way_left = 0.0
	_run(0.1)
	assert_ne(mind.target, Vector3(1, 0, 0), "looks around")


# The land of a small world, with the zombie and the player near its spawn.
func _on_land() -> WorldMap:
	var land := WorldGenerator.generate(1, 512)
	zombies.ground = land
	mind.position = land.spawn_point()
	mind.target = mind.position
	body.position = land.on_ground(mind.position + Vector3(12, 0, 0))
	return land


func test_without_a_body_it_walks_over_the_land_by_itself() -> void:
	var land := _on_land()
	body.sweat = 20.0
	for i in 6 * Simulation.TICKS_PER_SECOND:
		sim.step()
	var flat := Vector2(mind.position.x - body.position.x, mind.position.z - body.position.z)
	assert_lt(flat.length(), ZombieMind.STOP_AT + 0.01)
	assert_gt(flat.length(), 0.5, "not on top of them")
	assert_almost_eq(mind.position.y, land.height_at(mind.position.x, mind.position.z), 0.001)


func test_with_a_body_the_simulation_does_not_move_it() -> void:
	_on_land()
	mind.has_body = true
	var at := mind.position
	body.sweat = 20.0
	for i in Simulation.TICKS_PER_SECOND:
		sim.step()
	assert_eq(mind.state, ZombieMind.State.TRACK)
	assert_eq(mind.position, at)


func test_a_loaded_zombie_without_a_body_carries_on_exactly() -> void:
	_on_land()
	for i in 10 * Simulation.TICKS_PER_SECOND:
		sim.step()
	var saved := sim.to_dict()
	for i in 30 * Simulation.TICKS_PER_SECOND:
		sim.step()
	var expected := sim.to_dict()
	assert_eq(sim.from_dict(saved), OK)
	for i in 30 * Simulation.TICKS_PER_SECOND:
		sim.step()
	assert_eq_deep(sim.to_dict(), expected)
	assert_ne(expected["systems"]["zombies"], saved["systems"]["zombies"], "and it did move")


func test_without_a_body_it_cannot_leave_the_world() -> void:
	var land := _on_land()
	var last := land.size / 2.0 - WorldMap.EDGE - 1.0
	mind.position = land.on_ground(Vector3(last - 0.5, 0, 0))
	body.position = Vector3(land.size / 2.0, 0, 0)
	body.sweat = 40.0
	for i in 10 * Simulation.TICKS_PER_SECOND:
		sim.step()
	assert_almost_eq(mind.position.x, last, 0.001)
