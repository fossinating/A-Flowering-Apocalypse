extends GutTest
# Stamina and sweat: sprinting drains one and raises the other.

var sim: Simulation
var body: PlayerBody


func before_each() -> void:
	sim = Simulation.new()
	body = PlayerBody.new()
	sim.add_system("player_body", body)


func _run(seconds: float, moving: bool, sprinting: bool) -> void:
	body.moving = moving
	body.sprinting = sprinting
	for i in roundi(seconds * Simulation.TICKS_PER_SECOND):
		sim.step()


func test_starts_fresh() -> void:
	assert_eq(body.stamina, 100.0)
	assert_eq(body.scent(), 0.0)
	assert_true(body.can_sprint())


func test_sprinting_drains_stamina_and_raises_scent() -> void:
	_run(4.0, true, true)
	assert_almost_eq(body.stamina, 50.0, 0.001)
	assert_almost_eq(body.scent(), 3.2, 0.001)


func test_walking_raises_scent_a_little_and_costs_no_stamina() -> void:
	_run(10.0, true, false)
	assert_eq(body.stamina, 100.0)
	assert_almost_eq(body.scent(), 1.0, 0.001)


func test_standing_still_adds_no_scent_and_takes_none_away() -> void:
	_run(2.0, true, true)
	var before := body.scent()
	_run(60.0, false, false)
	assert_eq(body.scent(), before)


func test_a_heavy_load_makes_sprinting_smell_more() -> void:
	body.smell.heavy_load = true
	_run(4.0, true, true)
	assert_almost_eq(body.scent(), 4.8, 0.001)


func test_a_bleeding_player_smells_even_standing_still() -> void:
	body.smell.bleeding = true
	_run(3.0, false, false)
	assert_almost_eq(body.scent(), 3.0, 0.001)


func test_a_full_bar_lasts_eight_seconds() -> void:
	_run(7.9, true, true)
	assert_true(body.can_sprint())
	_run(0.1, true, true)
	assert_eq(body.stamina, 0.0)
	assert_false(body.can_sprint())


func test_stamina_never_goes_below_zero_or_above_full() -> void:
	_run(20.0, true, true)
	assert_eq(body.stamina, 0.0)
	_run(60.0, false, false)
	assert_eq(body.stamina, 100.0)


func test_stamina_waits_a_second_before_refilling() -> void:
	_run(4.0, true, true)
	_run(1.0, false, false)
	assert_almost_eq(body.stamina, 50.0, 0.001)
	_run(1.0, false, false)
	assert_almost_eq(body.stamina, 70.0, 0.001)


func test_walking_refills_half_as_fast() -> void:
	_run(4.0, true, true)
	_run(2.0, true, false)
	assert_almost_eq(body.stamina, 60.0, 0.001)


func test_winded_until_a_quarter_is_back() -> void:
	_run(8.0, true, true)
	_run(2.2, false, false)
	assert_almost_eq(body.stamina, 24.0, 0.001)
	assert_false(body.can_sprint(), "still winded at 24")
	_run(0.1, false, false)
	assert_true(body.can_sprint(), "recovered past 25")


func test_low_stamina_without_running_out_is_not_winded() -> void:
	_run(7.0, true, true)
	_run(0.5, false, false)
	assert_true(body.can_sprint())


func test_a_loaded_player_carries_on_exactly(p: Array = use_parameters([[4.0, 22.7], [8.5, 30.8]])) -> void:
	var seconds: float = p[0]
	body.smell.bleeding = true
	body.smell.flowers = 1
	body.smell.wear_perfume("strong")
	body.smell.wear_perfume("light")
	body.smell.sweat = 50.0
	_run(seconds, true, true)
	_run(0.5, false, false) # partway through the refill delay
	var path := "user://test_player_body.save"
	assert_eq(SaveFile.write(path, sim), OK)
	var loaded_sim := Simulation.new()
	var loaded := PlayerBody.new()
	loaded_sim.add_system("player_body", loaded)
	assert_eq(SaveFile.read(path, loaded_sim), OK)
	DirAccess.remove_absolute(path)
	assert_lt(loaded.stamina, 100.0)
	assert_almost_eq(loaded.scent(), p[1], 0.001, "50 + sweat + blood, less 35 of flower and perfume")
	assert_eq(loaded.to_dict(), body.to_dict())
	for i in 20:
		sim.step()
		loaded_sim.step()
		assert_eq(loaded.to_dict(), body.to_dict())


func test_a_swing_costs_stamina_and_sweat_until_winded() -> void:
	var body := PlayerBody.new()
	var swings := 0
	while swings < 100 and body.swing():
		swings += 1
	assert_eq(swings, ceili(PlayerBody.MAX_STAMINA / PlayerBody.SWING_DRAIN))
	assert_true(body.winded)
	assert_almost_eq(body.smell.sweat, swings * BodyScent.SWING_SWEAT, 0.001)
