extends GutTest
# The containers of a generated world: what's in them, taking it, and saving.

const SAVE := "user://test_containers.save"
const SEEDS: Array[int] = [1, 2, 3, 4, 5]

var world: WorldMap
var containers: Containers
var keys: Array[Vector3i] = []


func before_all() -> void:
	world = WorldGenerator.generate(1)


func before_each() -> void:
	containers = Containers.new()
	containers.world = world
	keys = containers.all_keys()


func after_all() -> void:
	DirAccess.remove_absolute(SAVE)


# A container with at least two different things in it.
func _full_one() -> Vector3i:
	for key in keys:
		if containers.contents(key).size() > 1:
			return key
	fail_test("nothing anywhere")
	return Vector3i.ZERO


func _sum(contents: Dictionary) -> int:
	return contents.values().reduce(func(a: int, b: int) -> int: return a + b, 0)


func test_a_world_is_full_of_containers() -> void:
	assert_gt(keys.size(), 1000)
	for key in keys:
		assert_true(LootTable.is_container(containers.furniture(key).kind))


func test_what_is_inside_does_not_depend_on_the_order_you_look() -> void:
	var other := Containers.new()
	other.world = WorldGenerator.generate(1)
	var back := keys.duplicate()
	back.reverse()
	for key: Vector3i in back:
		other.contents(key)
	var different := 0
	for key in keys:
		different += int(containers.contents(key) != other.contents(key))
	assert_eq(different, 0)
	assert_gt(keys.size(), 0)


func test_another_seed_has_other_loot() -> void:
	var mine: Array = keys.slice(0, 50).map(func(k: Vector3i) -> Dictionary: return containers.contents(k).duplicate())
	var other := Containers.new()
	other.world = WorldGenerator.generate(2)
	assert_ne(other.all_keys().slice(0, 50).map(func(k: Vector3i) -> Dictionary: return other.contents(k)), mine)


func test_neighbours_differ() -> void:
	var seen := {}
	for key in keys.slice(0, 200):
		seen[str(containers.contents(key))] = true
	assert_gt(seen.size(), 40)


func test_taking_one_thing() -> void:
	var key := _full_one()
	var id: String = containers.contents(key).keys()[0]
	var before := _sum(containers.contents(key))
	assert_true(containers.take(key, id))
	assert_eq(_sum(containers.contents(key)), before - 1)
	assert_false(containers.take(key, "no_such_thing"))
	assert_eq(_sum(containers.contents(key)), before - 1)


func test_an_emptied_container_stays_empty() -> void:
	var key := _full_one()
	var inside := containers.contents(key).duplicate()
	assert_eq(containers.take_all(key), inside)
	assert_true(containers.contents(key).is_empty())
	assert_true(containers.take_all(key).is_empty())


func test_containers_and_pack_are_saved() -> void:
	var sims: Array[Simulation] = []
	var all: Array[Containers] = [containers, Containers.new()]
	var packs: Array[Pack] = [Pack.new(), Pack.new()]
	for i in 2:
		all[i].world = world
		sims.append(Simulation.new(1))
		sims[i].add_system("containers", all[i])
		sims[i].add_system("pack", packs[i])
	var emptied := _full_one()
	packs[0].add_all(containers.take_all(emptied))
	var started := Vector3i(-1, 0, 0)
	for key in keys:
		if containers.contents(key).size() > 1:
			started = key
			break
	assert_ne(started.x, -1)
	packs[0].add(containers.contents(started).keys()[0])
	containers.take(started, containers.contents(started).keys()[0])

	assert_eq(SaveFile.write(SAVE, sims[0]), OK)
	assert_eq(SaveFile.read(SAVE, sims[1]), OK)
	assert_true(all[1].contents(emptied).is_empty())
	assert_eq(all[1].contents(started), containers.contents(started))
	assert_gt(packs[1].items.size(), 0)
	assert_eq(packs[1].items, packs[0].items)
	for key in keys:
		if all[1].contents(key) != containers.contents(key):
			fail_test("%s differs after a load" % key)
			break


func test_only_what_you_changed_is_saved() -> void:
	for key in keys.slice(0, 100):
		containers.contents(key)
	assert_eq(containers.to_dict().left.size(), 0, "looking isn't taking")
	containers.take_all(_full_one())
	assert_eq(containers.to_dict().left.size(), 1)


func test_most_home_bathrooms_have_something_to_search() -> void:
	var bathrooms := 0
	var searchable := 0
	for world_seed in SEEDS:
		for building in WorldGenerator.generate(world_seed).buildings:
			if building.template not in ["house", "bungalow", "flats"]:
				continue
			for room in building.rooms:
				if room.type == "bathroom":
					bathrooms += 1
					searchable += int(room.furniture.any(func(f: Furniture) -> bool: return LootTable.is_container(f.kind)))
	gut.p("%d of %d home bathrooms can be searched" % [searchable, bathrooms])
	assert_gt(bathrooms, 100)
	assert_gt(searchable / float(bathrooms), 0.5)


# The real thing: every container of five worlds, by where it stands.
func test_loot_follows_settlement_district_and_room() -> void:
	var tallies := {} # "group: name" -> {"n": containers, "all": things, category: things, rarity: things}
	for world_seed in SEEDS:
		var here := Containers.new()
		here.world = WorldGenerator.generate(world_seed)
		for key in here.all_keys():
			var building := here.world.buildings[key.x]
			var names := ["size: " + here.world.settlements[building.settlement].size_name(), "room: " + building.rooms[key.y].type]
			if building.district != District.Kind.NONE:
				names.append("district: " + District.name_of(building.district))
			for name: String in names:
				var tally: Dictionary = tallies.get_or_add(name, {"n": 0, "all": 0})
				tally.n += 1
				var inside := here.contents(key)
				for id in inside:
					for what: String in ["all", Item.kinds()[id].category, Item.kinds()[id].rarity]:
						tally[what] = tally.get(what, 0) + inside[id]
	var rows := tallies.keys()
	rows.sort()
	for name: String in rows:
		var tally: Dictionary = tallies[name]
		var shares: Array = tally.keys().filter(func(k: String) -> bool: return k not in ["n", "all", "common", "uncommon", "rare"])
		shares.sort_custom(func(a: String, b: String) -> bool: return tally[a] > tally[b])
		gut.p("%-22s %5d containers, %.2f things each, %2d%% rare; mostly %s" % [name, tally.n, tally.all / float(tally.n),
			roundi(100.0 * tally.get("rare", 0) / maxf(tally.all, 1)),
			", ".join(shares.slice(0, 3).map(func(k: String) -> String: return "%s %d%%" % [k, roundi(100.0 * tally[k] / tally.all)]))])

	var each := func(name: String, what := "all") -> float: return tallies[name].get(what, 0) / float(tallies[name].n)
	var share := func(name: String, what: String) -> float: return tallies[name].get(what, 0) / maxf(tallies[name].all, 1)
	assert_gt(each.call("size: town"), each.call("size: hamlet"))
	assert_gt(each.call("size: city"), each.call("size: town"))
	assert_gt(share.call("size: city", "rare"), share.call("size: hamlet", "rare"))
	for name: String in rows:
		if name.begins_with("district") and name != "district: hospital":
			assert_gt(share.call("district: hospital", "medicine"), share.call(name, "medicine"), name)
	assert_gt(share.call("district: industrial", "metal"), share.call("district: suburbs", "metal"))
	assert_gt(share.call("room: kitchen", "food"), 0.3)
	assert_gt(share.call("room: surgery", "medicine"), 0.5)
	assert_gt(share.call("room: bedroom", "cloth"), 0.3)
