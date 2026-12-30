extends GutTest
# The tick loop: fixed steps whatever the frame rate, systems in order, seeded.


class Recorder extends SimSystem:
	var name: String
	var journal: Array

	func _init(p_name: String, p_journal: Array) -> void:
		name = p_name
		journal = p_journal

	func tick(sim: Simulation) -> void:
		journal.append([name, sim.tick_count])


class Roller extends SimSystem:
	var rolls: Array = []

	func tick(sim: Simulation) -> void:
		rolls.append(sim.rng.randf())

	func to_dict() -> Dictionary:
		return {"rolls": rolls}

	func from_dict(data: Dictionary) -> void:
		rolls = data["rolls"]


func test_one_second_is_ten_ticks_at_60_fps() -> void:
	var sim := Simulation.new()
	var ticks := 0
	for i in 60:
		ticks += sim.advance(1.0 / 60.0)
	assert_eq(ticks, 10, "advance reports the ticks it ran")
	assert_eq(sim.tick_count, 10)


func test_one_second_is_ten_ticks_in_uneven_frames() -> void:
	var sim := Simulation.new()
	for delta: float in [0.31, 0.02, 0.17, 0.05, 0.25, 0.01, 0.19]:
		sim.advance(delta)
	assert_eq(sim.tick_count, 10)


func test_no_drift_over_ten_minutes() -> void:
	var sim := Simulation.new()
	for i in 60 * 600:
		sim.advance(1.0 / 60.0)
	assert_eq(sim.tick_count, 6000)


func test_long_freeze_is_capped_and_the_rest_dropped() -> void:
	var sim := Simulation.new()
	assert_eq(sim.advance(60.0), Simulation.MAX_TICKS_PER_ADVANCE)
	assert_eq(sim.advance(0.01), 0, "the backlog is gone")
	assert_eq(sim.advance(0.1), 1, "and it carries on at the normal rate")


func test_systems_tick_in_the_order_added() -> void:
	var sim := Simulation.new()
	var journal := []
	sim.add_system("zebra", Recorder.new("zebra", journal))
	sim.add_system("ant", Recorder.new("ant", journal))
	sim.step()
	sim.step()
	assert_eq(journal, [["zebra", 0], ["ant", 0], ["zebra", 1], ["ant", 1]])


func test_a_second_system_with_the_same_id_is_refused() -> void:
	var sim := Simulation.new()
	var journal := []
	sim.add_system("a", Recorder.new("first", journal))
	sim.add_system("a", Recorder.new("second", journal))
	assert_push_error("already")
	sim.step()
	assert_eq(journal, [["first", 0]])


func test_same_seed_same_run_whatever_the_frame_rate() -> void:
	var a := _roller_sim(42)
	var b := _roller_sim(42)
	var c := _roller_sim(43)
	for i in 50:
		a.step()
		c.step()
	for i in 500: # bounded, so a sim that never ticks fails instead of hanging
		if b.tick_count < 50:
			b.advance(0.037)
	assert_eq(a.to_dict()["systems"]["roller"]["rolls"].size(), 50)
	assert_eq(a.to_dict(), b.to_dict())
	assert_ne(a.to_dict()["systems"], c.to_dict()["systems"], "another seed rolls differently")


func test_a_snapshot_is_independent_of_the_running_sim() -> void:
	var sim := _roller_sim(1)
	sim.step()
	var snapshot := sim.to_dict()
	var before := var_to_bytes(snapshot)
	sim.step()
	assert_eq(var_to_bytes(snapshot), before, "ticking on doesn't change it")
	var other := _roller_sim(9)
	assert_eq(other.from_dict(snapshot), OK)
	other.step()
	assert_eq(var_to_bytes(snapshot), before, "nor does ticking a sim loaded from it")
	assert_eq(var_to_bytes(other.to_dict()), var_to_bytes(sim.to_dict()))


func test_loading_drops_the_leftover_part_tick() -> void:
	var sim := _roller_sim(1)
	assert_eq(sim.advance(0.09), 0)
	assert_eq(sim.from_dict(_roller_sim(2).to_dict()), OK)
	assert_eq(sim.advance(0.02), 0, "0.09 s from before the load doesn't count")
	assert_eq(sim.advance(0.08), 1, "a full tick after the load does")


# [key, value]; a null value means the key is missing.
func test_state_that_does_not_fit_is_refused(params: Array = use_parameters([
	["tick_count", null], ["tick_count", 3.0],
	["world_seed", null], ["world_seed", "3"],
	["rng_state", null], ["rng_state", 3.0],
	["systems", null], ["systems", []],
	["systems", {"roller": [0.5]}],
])) -> void:
	var data := _roller_sim(1).to_dict()
	if params[1] == null:
		data.erase(params[0])
	else:
		data[params[0]] = params[1]
	var sim := _roller_sim(2)
	sim.step()
	var before := var_to_bytes(sim.to_dict())
	assert_eq(error_string(sim.from_dict(data)), error_string(ERR_INVALID_DATA))
	assert_push_error("Can't load simulation state")
	assert_eq(var_to_bytes(sim.to_dict()), before, "the running sim is untouched")


func _roller_sim(p_seed: int) -> Simulation:
	var sim := Simulation.new(p_seed)
	sim.add_system("roller", Roller.new())
	return sim
