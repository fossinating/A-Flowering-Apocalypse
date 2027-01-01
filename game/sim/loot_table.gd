class_name LootTable
extends RefCounted
## Decides what's in a container, from data/loot.json:
## - the room says which categories of item are likely,
## - the district multiplies some of them,
## - the piece of furniture leaves out what it can't hold, and says how much fits,
## - the size of the settlement says how often it's empty, how much there is, and
##   how rare. Further from the spawn, rare things are likelier still.

const PATH := "res://data/loot.json"

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		_data = TemplateFile.read(PATH)
	return _data


## Whether you can search this kind of furniture.
static func is_container(kind: String) -> bool:
	return data().containers.has(kind)


static func name_of(kind: String) -> String:
	return data().containers[kind].name


## Each category's chance to be picked for one thing; together they make 1.
static func odds(kind: String, room: String, district: District.Kind) -> Dictionary[String, float]:
	var holds: Array = data().containers[kind].holds
	var likely: Dictionary = data().rooms[room]
	var local: Dictionary = data().districts.get(District.name_of(district), {})
	var chances: Dictionary[String, float] = {}
	var total := 0.0
	for category: String in likely:
		if category in holds:
			chances[category] = likely[category] * local.get(category, 1.0)
			total += chances[category]
	for category in chances:
		chances[category] /= total
	return chances


## What's in one container: how many of each item. `danger` is the settlement's.
static func roll(kind: String, room: String, district: District.Kind, size: Settlement.Size, danger: float,
		rng: RandomNumberGenerator) -> Dictionary[String, int]:
	var inside: Dictionary[String, int] = {}
	var place: Dictionary = data().settlements[(Settlement.Size.find_key(size) as String).to_lower()]
	if rng.randf() < place.empty:
		return inside
	var rolls: Array = data().containers[kind].rolls
	# 2.3 things is 2, or 3 three times in ten.
	var things := floori(rng.randi_range(int(rolls[0]), int(rolls[1])) * float(place.amount) + rng.randf())
	var chances := odds(kind, room, district)
	var rarities: Dictionary = place.rarity.duplicate()
	rarities.rare *= 1.0 + danger - Settlement.SIZE_DANGER[size]
	for i in things:
		var category: String = _pick(chances, rng)
		var weights := {}
		for id: String in Item.kinds():
			if Item.kinds()[id].category == category:
				weights[id] = rarities[Item.kinds()[id].rarity]
		var id: String = _pick(weights, rng)
		inside[id] = inside.get(id, 0) + 1
	return inside


static func _pick(weights: Dictionary, rng: RandomNumberGenerator) -> String:
	var left := 0.0
	for key: String in weights:
		left += weights[key]
	left *= rng.randf()
	var last := ""
	for key: String in weights:
		last = key
		left -= weights[key]
		if left < 0.0:
			break
	return last
