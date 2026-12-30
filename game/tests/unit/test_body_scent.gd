extends GutTest
# What a body smells of, and what hides it or washes it off.

const HOUR := 60 * 10 # ticks in an in-game hour

var smell: BodyScent


func before_each() -> void:
	smell = BodyScent.new()


func _run(ticks: int) -> void:
	for i in ticks:
		smell.tick()


func test_starts_clean() -> void:
	assert_eq(smell.scent(), 0.0)


func test_a_heavy_load_and_heat_each_add_half_again_to_sweat(p: Array = use_parameters([
	[false, false, 2.0], [true, false, 3.0], [false, true, 3.0], [true, true, 4.5],
])) -> void:
	smell.heavy_load = p[0]
	smell.hot = p[1]
	smell.exert(2.0)
	assert_almost_eq(smell.scent(), p[2], 0.001)


func test_each_melee_swing_adds_half_a_metre() -> void:
	smell.swing()
	smell.swing()
	assert_almost_eq(smell.scent(), 1.0, 0.001)


func test_bleeding_adds_a_metre_a_second_and_the_blood_stays() -> void:
	smell.bleeding = true
	_run(50)
	assert_almost_eq(smell.scent(), 5.0, 0.001)
	smell.bleeding = false
	_run(50)
	assert_almost_eq(smell.scent(), 5.0, 0.001)


func test_washing_takes_off_sweat_and_blood_a_metre_a_second_down_to_nothing() -> void:
	smell.sweat = 2.0
	smell.blood = 3.0
	smell.washing = true
	_run(30)
	assert_almost_eq(smell.scent(), 2.0, 0.001)
	_run(40)
	assert_eq(smell.scent(), 0.0)
	assert_eq(smell.sweat, 0.0)
	assert_eq(smell.blood, 0.0)


func test_flowers_hide_five_metres_each_up_to_three(p: Array = use_parameters([
	[0, 40.0], [1, 35.0], [3, 25.0], [4, 25.0],
])) -> void:
	smell.sweat = 40.0
	smell.flowers = p[0]
	assert_almost_eq(smell.scent(), p[1], 0.001)


func test_a_mask_stronger_than_the_scent_leaves_nothing_and_removes_nothing() -> void:
	smell.sweat = 3.0
	smell.flowers = 1
	assert_eq(smell.scent(), 0.0)
	smell.flowers = 0
	assert_almost_eq(smell.scent(), 3.0, 0.001)


func test_perfume_hides_scent_until_it_wears_off(p: Array = use_parameters([
	["strong", 10.0, 2], ["light", 30.0, 12],
])) -> void:
	smell.sweat = 40.0
	smell.wear_perfume(p[0])
	assert_almost_eq(smell.scent(), p[1], 0.001)
	_run(p[2] * HOUR - 1)
	assert_almost_eq(smell.scent(), p[1], 0.001, "still on just before")
	_run(1)
	assert_almost_eq(smell.scent(), 40.0, 0.001, "worn off")


func test_only_the_strongest_perfume_counts_and_flowers_add_to_it() -> void:
	smell.sweat = 50.0
	smell.flowers = 1
	smell.wear_perfume("strong")
	smell.wear_perfume("light")
	assert_almost_eq(smell.scent(), 15.0, 0.001)
	_run(2 * HOUR)
	assert_almost_eq(smell.scent(), 35.0, 0.001, "the light one is still on")


func test_putting_perfume_on_again_starts_its_time_over() -> void:
	smell.sweat = 40.0
	smell.wear_perfume("strong")
	_run(HOUR)
	smell.wear_perfume("strong")
	_run(2 * HOUR - 1)
	assert_almost_eq(smell.scent(), 10.0, 0.001)
	_run(1)
	assert_almost_eq(smell.scent(), 40.0, 0.001, "not two doses long")


func test_washing_leaves_perfume_on() -> void:
	smell.wear_perfume("strong")
	smell.washing = true
	_run(100)
	smell.sweat = 40.0
	assert_almost_eq(smell.scent(), 10.0, 0.001)
