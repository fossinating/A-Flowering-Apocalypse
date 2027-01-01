extends GutTest
# Saving and loading: exact after N ticks, and a bad file or a failed save never
# costs you the running game or the previous save.

const DIR := "user://test_saves"
const PATH := DIR + "/world.save"
const TMP := PATH + ".tmp"


# State that is easy to lose in a save: awkward floats, ints beyond 2^53, nested
# and typed containers, all moved on by the sim's own random numbers.
class Awkward extends SimSystem:
	var level := 0.1
	var tiny := 5e-324
	var big := 9007199254740993
	var spot := Vector2(0.1, -0.2)
	var trail: Array = []
	var counts: Array[int] = [1, 2]
	var by_id: Dictionary = {7: {"name": "Rosé", "alive": true, "source": null}}

	func tick(sim: Simulation) -> void:
		level = level * 0.999 + sim.rng.randf() / 3.0
		big += sim.rng.randi_range(1, 1000)
		spot += Vector2(sim.rng.randf(), sim.rng.randf_range(-1.0, 1.0))
		counts[sim.tick_count % 2] += 1
		trail.append([sim.tick_count, [level, spot]])
		if trail.size() > 20:
			trail.pop_front()

	func to_dict() -> Dictionary:
		return {"level": level, "tiny": tiny, "big": big, "spot": spot,
			"trail": trail, "counts": counts, "by_id": by_id}

	func from_dict(data: Dictionary) -> void:
		level = data["level"]
		tiny = data["tiny"]
		big = data["big"]
		spot = data["spot"]
		trail = data["trail"]
		counts = data["counts"]
		by_id = data["by_id"]


func before_each() -> void:
	_clear()
	DirAccess.make_dir_recursive_absolute(DIR)


func after_all() -> void:
	_clear()


func test_state_is_identical_after_n_ticks_and_stays_in_step(ticks: int = use_parameters([0, 1, 100, 10000])) -> void:
	var original := _sim(1234, ticks)
	assert_eq(SaveFile.write(PATH, original), OK, "saves")
	var loaded := _sim(99, 3)
	assert_eq(SaveFile.read(PATH, loaded), OK, "loads")
	assert_eq(loaded.tick_count, ticks)
	assert_eq(_bytes(loaded), _bytes(original), "identical after %d ticks" % ticks)
	for i in 1000:
		original.step()
		loaded.step()
	assert_eq(_bytes(loaded), _bytes(original), "still identical 1,000 ticks later")
	assert_eq(loaded.rng.randi(), original.rng.randi(), "and the next roll matches")
	gut.p("saved at tick %d, both at tick %d, state hash %s = %s" % [ticks, loaded.tick_count,
		_bytes(original).hex_encode().sha256_text().left(16), _bytes(loaded).hex_encode().sha256_text().left(16)])


func test_values_and_types_are_kept() -> void:
	var original := _sim(5, 10)
	SaveFile.write(PATH, original)
	var loaded := _sim(0, 0)
	SaveFile.read(PATH, loaded)
	var before: Dictionary = original.to_dict()["systems"]["awkward"]
	var after: Dictionary = loaded.to_dict()["systems"]["awkward"]
	assert_gt(after["big"], 9007199254740993, "beyond what a float can count")
	for key: String in before:
		assert_eq(typeof(after[key]), typeof(before[key]), key + " keeps its type")
		assert_eq(after[key], before[key], key + " keeps its value")
	assert_true(after["counts"].is_typed(), "Array[int] stays typed")


func test_missing_file() -> void:
	_assert_refused(ERR_FILE_NOT_FOUND, "no save")


func test_garbage_and_empty_files(text: String = use_parameters(["this is not a save file", "FAP", ""])) -> void:
	_put(PATH, text.to_utf8_buffer())
	_assert_refused(ERR_FILE_UNRECOGNIZED, "not a save")


# Cut inside the version, the hash and the payload; negative counts from the end.
func test_truncated_files(length: int = use_parameters([4, 7, 8, 20, 40, 41, 300, -1])) -> void:
	_put(PATH, _saved_bytes().slice(0, length))
	_assert_refused(ERR_FILE_CORRUPT, "damaged")


func test_one_flipped_bit() -> void:
	var bytes := _saved_bytes()
	bytes[bytes.size() - 6] ^= 1
	_put(PATH, bytes)
	_assert_refused(ERR_FILE_CORRUPT, "damaged")


func test_other_versions() -> void:
	for version: int in [SaveFile.VERSION + 1, 0, 1]:
		var bytes := _saved_bytes()
		if bytes.size() > 8:
			bytes.encode_u32(4, version)
		_put(PATH, bytes)
		_assert_refused(ERR_FILE_UNRECOGNIZED, "save version %d," % version) # the comma so 1 isn't found in 10


func test_a_save_with_different_systems() -> void:
	SaveFile.write(PATH, Simulation.new(1))
	_assert_refused(ERR_INVALID_DATA, "awkward")
	var extra := _sim(1, 1)
	extra.add_system("extra", SimSystem.new())
	SaveFile.write(PATH, extra)
	_assert_refused(ERR_INVALID_DATA, "extra")


func test_an_intact_file_that_does_not_hold_a_dictionary() -> void:
	var payload := var_to_bytes([1, 2, 3])
	var hashing := HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	hashing.update(payload)
	var header := _saved_bytes().slice(0, 8) # a real magic and version
	_put(PATH, header + hashing.finish() + payload)
	_assert_refused(ERR_INVALID_DATA, "doesn't hold simulation state")


func test_saving_replaces_the_old_save_and_leaves_no_temporary_file() -> void:
	SaveFile.write(PATH, _sim(1, 1))
	var newer := _sim(2, 50)
	assert_eq(SaveFile.write(PATH, newer), OK)
	var loaded := _sim(0, 0)
	SaveFile.read(PATH, loaded)
	assert_eq(_bytes(loaded), _bytes(newer))
	assert_false(FileAccess.file_exists(TMP), "no .tmp left behind")


func test_a_save_that_cannot_be_opened_keeps_the_old_one() -> void:
	var old := _saved_bytes()
	DirAccess.make_dir_absolute(TMP) # a folder in the way
	assert_ne(SaveFile.write(PATH, _sim(2, 50)), OK)
	assert_push_error("Can't save")
	assert_gt(old.size(), 0)
	assert_eq(FileAccess.get_file_as_bytes(PATH), old)


func test_a_save_that_cannot_be_moved_into_place() -> void:
	DirAccess.make_dir_absolute(PATH) # a folder where the save should go
	assert_ne(SaveFile.write(PATH, _sim(1, 1)), OK)
	assert_push_error("can't replace the old save")
	assert_true(DirAccess.dir_exists_absolute(PATH), "the folder is still there")
	assert_false(FileAccess.file_exists(TMP), "no .tmp left behind")


# /proc/self/comm opens and accepts any write but keeps 15 bytes: what a full
# disk looks like, since Godot doesn't report the short write.
func test_a_save_that_does_not_write_fully_keeps_the_old_one() -> void:
	if OS.get_name() != "Linux":
		pending("needs /proc/self/comm, which only Linux has")
		return
	var old := _saved_bytes()
	assert_eq(DirAccess.open(DIR).create_link("/proc/self/comm", ProjectSettings.globalize_path(TMP)), OK)
	assert_ne(SaveFile.write(PATH, _sim(2, 50)), OK)
	assert_push_error("didn't write fully")
	assert_gt(old.size(), 0)
	assert_eq(FileAccess.get_file_as_bytes(PATH), old)
	assert_false(FileAccess.file_exists(TMP), "no .tmp left behind")


func _sim(p_seed: int, ticks: int) -> Simulation:
	var sim := Simulation.new(p_seed)
	sim.add_system("awkward", Awkward.new())
	for i in ticks:
		sim.step()
	return sim


# Byte for byte is stricter than ==: it also tells types and the last float bit apart.
func _bytes(sim: Simulation) -> PackedByteArray:
	return var_to_bytes(sim.to_dict())


func _assert_refused(error: Error, message: String) -> void:
	var sim := _sim(77, 7)
	var before := _bytes(sim)
	assert_eq(error_string(SaveFile.read(PATH, sim)), error_string(error))
	assert_push_error(message)
	assert_eq(_bytes(sim), before, "the running sim is untouched")


func _saved_bytes() -> PackedByteArray:
	SaveFile.write(PATH, _sim(1, 20))
	return FileAccess.get_file_as_bytes(PATH)


func _put(path: String, bytes: PackedByteArray) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()


func _clear() -> void:
	for path: String in [TMP, PATH, DIR]:
		DirAccess.remove_absolute(path)
