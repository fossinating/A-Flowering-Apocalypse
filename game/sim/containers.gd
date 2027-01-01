class_name Containers
extends SimSystem
## What's in every piece of furniture you can search. Nothing is rolled until it's
## looked at, and each container has its own random numbers from the world's seed,
## so it holds the same whenever that is. Only what you emptied or took from is saved.
##
## A container's key is its building's number in WorldMap.buildings, its room's in
## the building, and its own in the room's furniture.

const NOWHERE := Vector3i(-1, -1, -1)

## Whoever makes the world sets it, also after a load.
var world: WorldMap:
	set(value):
		world = value
		_rolled.clear()

var _rolled: Dictionary[Vector3i, Dictionary] = {} # looked at, never touched
var _left: Dictionary[Vector3i, Dictionary] = {} # what remains where you took something


func all_keys() -> Array[Vector3i]:
	var keys: Array[Vector3i] = []
	for b in world.buildings.size():
		for r in world.buildings[b].rooms.size():
			for f in world.buildings[b].rooms[r].furniture.size():
				var key := Vector3i(b, r, f)
				if LootTable.is_container(furniture(key).kind):
					keys.append(key)
	return keys


func furniture(key: Vector3i) -> Furniture:
	return room(key).furniture[key.z]


func room(key: Vector3i) -> Room:
	return world.buildings[key.x].rooms[key.y]


## The container at a place on or in a building's furniture, or NOWHERE.
func key_at(building: Building, place: Vector3) -> Vector3i:
	var found := building.furniture_at(place)
	if found.x == -1 or not LootTable.is_container(building.rooms[found.x].furniture[found.y].kind):
		return NOWHERE
	return Vector3i(world.buildings.find(building), found.x, found.y)


## How many of each item are in it now. Don't change it: use take().
func contents(key: Vector3i) -> Dictionary[String, int]:
	if _left.has(key):
		return _left[key]
	if not _rolled.has(key):
		var building := world.buildings[key.x]
		var settlement := world.settlements[building.settlement]
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([world.world_seed, key])
		_rolled[key] = LootTable.roll(furniture(key).kind, room(key).type, building.district, settlement.size, settlement.danger, rng)
	return _rolled[key]


## Whether someone took the last thing out. One that was empty all along isn't
## until it's been opened, so this doesn't give that away.
func emptied(key: Vector3i) -> bool:
	return _left.has(key) and _left[key].is_empty()


## Takes one. False if there's none.
func take(key: Vector3i, id: String) -> bool:
	if not contents(key).has(id):
		return false
	var left := contents(key).duplicate()
	left[id] -= 1
	if left[id] == 0:
		left.erase(id)
	_left[key] = left
	return true


## Empties it, and returns what was in it.
func take_all(key: Vector3i) -> Dictionary[String, int]:
	var taken := contents(key)
	_left[key] = {} as Dictionary[String, int]
	return taken


func to_dict() -> Dictionary:
	return {"left": _left}


func from_dict(data: Dictionary) -> void:
	_left.clear()
	for key: Vector3i in data["left"]:
		var left: Dictionary[String, int] = {}
		left.assign(data["left"][key])
		_left[key] = left
