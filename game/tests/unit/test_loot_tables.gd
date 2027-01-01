extends GutTest
# What can be in a container: it depends on the room, the district, the size of
# the settlement and the piece of furniture.

const ROLLS := 3000
const NONE := District.Kind.NONE
const HAMLET := Settlement.Size.HAMLET
const TOWN := Settlement.Size.TOWN
const CITY := Settlement.Size.CITY


# Every [furniture kind, room type] that stands in a building.
func _used() -> Array:
	var used := {}
	for template in RoomTemplate.all():
		for item: Dictionary in template.furniture:
			if LootTable.is_container(item.kind):
				used[[item.kind, template.type]] = true
	return used.keys()


# Rolls many containers: {category: things, "all": things, "empty": times, rarity: things}.
func _sample(kind: String, room: String, district: District.Kind, size: Settlement.Size, danger := -1.0) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	if danger < 0:
		danger = Settlement.SIZE_DANGER[size]
	var found := {"all": 0, "empty": 0}
	for i in ROLLS:
		var inside := LootTable.roll(kind, room, district, size, danger, rng)
		found.empty += int(inside.is_empty())
		for id in inside:
			var item: Dictionary = Item.kinds()[id]
			for what: String in ["all", item.category, item.rarity]:
				found[what] = found.get(what, 0) + inside[id]
	return found


func _share(found: Dictionary, what: String) -> float:
	return found.get(what, 0) / maxf(found.all, 1.0)


func test_the_data_files_agree() -> void:
	var categories := {}
	for id: String in Item.kinds():
		var item: Dictionary = Item.kinds()[id]
		categories[item.category] = true
		assert_has(["common", "uncommon", "rare"], item.rarity, id)
		assert_ne(item.name, "", id)
	var data := LootTable.data()
	for kind: String in data.get("containers", {}):
		assert_has(Furniture.kinds(), kind)
		for category: String in data.containers[kind].holds:
			assert_has(categories, category, kind)
	for group: String in ["rooms", "districts"]:
		for id: String in data.get(group, {}):
			for category: String in data[group][id]:
				assert_has(categories, category, id)
	for district: String in data.get("districts", {}):
		assert_has(District.Kind.keys(), district.to_upper())
	assert_gt(categories.size(), 5)


func test_every_container_standing_anywhere_can_hold_something() -> void:
	assert_gt(_used().size(), 30)
	for pair: Array in _used():
		assert_false(LootTable.odds(pair[0], pair[1], NONE).is_empty(), "%s in a %s" % pair)


func test_every_room_in_the_tables_has_something_to_search() -> void:
	var searched := _used().map(func(pair: Array) -> String: return pair[1])
	for room: String in LootTable.data().rooms:
		assert_has(searched, room)
	assert_has(LootTable.data().rooms, "bathroom")


func test_every_item_turns_up_somewhere() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var seen := {}
	for pair: Array in _used():
		for i in 500:
			seen.merge(LootTable.roll(pair[0], pair[1], NONE, CITY, 1.0, rng))
	for id: String in Item.kinds():
		assert_has(seen, id)
	assert_gt(seen.size(), 20)


func test_odds_add_up_to_one() -> void:
	for pair: Array in _used():
		var total := 0.0
		for share: float in LootTable.odds(pair[0], pair[1], District.Kind.PORT).values():
			total += share
		assert_almost_eq(total, 1.0, 0.001, "%s in a %s" % pair)


func test_furniture_you_cannot_search_is_no_container() -> void:
	for kind: String in ["bed", "toilet", "pew", "altar", "bench"]:
		assert_false(LootTable.is_container(kind), kind)
	assert_true(LootTable.is_container("fridge"))


func test_loot_depends_on_the_room() -> void:
	var kitchen := _sample("shelf", "grocery", NONE, TOWN)
	var workshop := _sample("shelf", "workshop", NONE, TOWN)
	assert_gt(_share(kitchen, "food"), 0.4)
	assert_lt(_share(workshop, "food"), 0.05)
	assert_gt(_share(workshop, "metal") + _share(workshop, "tools"), 0.4)
	assert_gt(_share(_sample("drawers", "bedroom", NONE, TOWN), "cloth"), _share(_sample("drawers", "meeting", NONE, TOWN), "cloth") + 0.2)


func test_loot_depends_on_the_furniture() -> void:
	var fridge := _sample("fridge", "kitchen", NONE, TOWN)
	assert_gt(fridge.all, 0)
	assert_eq(fridge.get("food", 0) + fridge.get("drink", 0), fridge.all, "only food and drink in a fridge")
	assert_gt(_share(_sample("medicine_cabinet", "pharmacy", NONE, TOWN), "medicine"), 0.6)


func test_loot_depends_on_the_district() -> void:
	# The same desk in the same kind of room.
	var downtown := _sample("desk", "office", District.Kind.DOWNTOWN, CITY)
	var hospital := _sample("desk", "office", District.Kind.HOSPITAL, CITY)
	var industrial := _sample("desk", "office", District.Kind.INDUSTRIAL, CITY)
	assert_gt(_share(hospital, "medicine"), 2 * _share(downtown, "medicine"))
	assert_gt(_share(industrial, "tools"), 1.5 * _share(downtown, "tools"))
	assert_gt(_share(downtown, "electronics"), _share(hospital, "electronics"))


func test_loot_depends_on_the_settlement() -> void:
	var hamlet := _sample("drawers", "bedroom", NONE, HAMLET)
	var town := _sample("drawers", "bedroom", NONE, TOWN)
	var city := _sample("drawers", "bedroom", NONE, CITY)
	assert_gt(town.all, hamlet.all * 1.2, "more in a town")
	assert_gt(city.all, town.all * 1.2, "most in a city")
	assert_gt(hamlet.empty, town.empty)
	assert_gt(town.empty, city.empty)
	assert_gt(_share(town, "rare"), _share(hamlet, "rare"))
	assert_gt(_share(city, "rare"), _share(town, "rare"))


func test_a_settlement_further_out_has_more_rare_things() -> void:
	var near := Settlement.danger_of(TOWN, 0.0)
	var far := Settlement.danger_of(TOWN, 1.0)
	assert_gt(_share(_sample("drawers", "bedroom", NONE, TOWN, far), "rare"), _share(_sample("drawers", "bedroom", NONE, TOWN, near), "rare") * 1.1)


func test_planks_turn_up_where_people_work_with_wood() -> void:
	assert_eq(Item.kinds()["planks"].category, "wood")
	for room: String in ["shed", "barn", "workshop", "warehouse", "factory", "boathouse"]:
		assert_gt(LootTable.odds("crate", room, District.Kind.NONE).get("wood", 0.0), 0.0, room)
	assert_false(LootTable.odds("crate", "kitchen", District.Kind.NONE).has("wood"))
