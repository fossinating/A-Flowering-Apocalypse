class_name Doors
extends SimSystem
## The doors in every building's doorways, and the barricades nailed over doorways
## and wide openings. Each door starts shut, open or broken by the world's seed.
## Only the ones that changed since are saved.
##
## An opening's key is its building's number in WorldMap.buildings and its wall's
## in the template's walls.

enum Leaf { NONE, OPEN, SHUT } # NONE: broken, or a wide opening
enum Part { NOTHING, DOOR, BARRICADE }

const NOWHERE := Vector2i(-1, -1)
const DOOR_HEALTH := 100.0
const BOARDS_HEALTH := 200.0
const COSTS: Dictionary[Part, Dictionary] = {
	Part.DOOR: {"planks": 4, "nails": 1}, Part.BARRICADE: {"planks": 2, "nails": 1},
}
# Planks you get for breaking one, and for taking a barricade down.
const DOOR_PLANKS := 2
const BROKEN_BOARDS_PLANKS := 1
const BOARDS_PLANKS := 2
# How many doors of a new world are open and shut; the rest are broken.
const OUTSIDE_OPEN := 0.25
const OUTSIDE_SHUT := 0.6
const INSIDE_OPEN := 0.75
const INSIDE_SHUT := 0.15
# The wood a scent goes through, metres. Boards have gaps, so they count as thin.
const DOOR_THICKNESS := 0.1
const BOARDS_THICKNESS := 0.05

## One opening became something else: a door opened, something broke or was built.
signal changed(key: Vector2i)
## Something was hit and may still stand.
signal struck(key: Vector2i)
## Any of them may have: a new world, or a load.
signal replaced


class Opening:
	var leaf := Leaf.NONE
	var door_health := 0.0
	var boards_health := 0.0 # 0 is no barricade


## Whoever makes the world sets it, also after a load.
var world: WorldMap:
	set(value):
		world = value
		_numbers.clear()
		if world:
			for number in world.buildings.size():
				_numbers[world.buildings[number]] = number
		_start_over()

var _openings: Dictionary[Vector2i, Opening] = {}
var _numbers: Dictionary[Building, int] = {}
var _changed: Dictionary[Vector2i, Array] = {} # as saved


func all_keys() -> Array[Vector2i]:
	return _openings.keys()


func keys_of(of: Building) -> Array[Vector2i]:
	var keys: Array[Vector2i] = []
	var number: int = _numbers.get(of, -1)
	for i in of.plan().walls.size():
		if _openings.has(Vector2i(number, i)):
			keys.append(Vector2i(number, i))
	return keys


func building(key: Vector2i) -> Building:
	return world.buildings[key.x]


func wall(key: Vector2i) -> BuildingTemplate.Wall:
	return building(key).plan().walls[key.y]


## On the floor, in the world.
func middle(key: Vector2i) -> Vector3:
	return building(key).transform() * middle_of(building(key).plan(), wall(key))


## Straight through it, level: out of the building, if it's in an outside wall.
func facing(key: Vector2i) -> Vector3:
	var own := wall(key)
	var way := Vector3.BACK if own.along_x else Vector3.RIGHT
	if (own.at.y if own.along_x else own.at.x) == 0:
		way = -way
	return building(key).transform().basis * way


func leaf(key: Vector2i) -> Leaf:
	return _openings[key].leaf


func barricaded(key: Vector2i) -> bool:
	return _openings[key].boards_health > 0.0


## Whether it stops anyone walking through.
func blocks(key: Vector2i) -> bool:
	return leaf(key) == Leaf.SHUT or barricaded(key)


## Opens or shuts a door. False if there's none, or it's nailed up.
func toggle(key: Vector2i) -> bool:
	if leaf(key) == Leaf.NONE or barricaded(key):
		return false
	_openings[key].leaf = Leaf.OPEN if leaf(key) == Leaf.SHUT else Leaf.SHUT
	_change(key)
	return true


## Hits the barricade, or else the door. True if that broke it; what's left of it
## goes into `pack`, if there is one.
func hit(key: Vector2i, damage: float, pack: Pack = null) -> bool:
	var opening := _openings[key]
	var planks := 0
	if barricaded(key):
		opening.boards_health = maxf(opening.boards_health - damage, 0.0)
		planks = BROKEN_BOARDS_PLANKS if opening.boards_health == 0.0 else 0
	elif opening.leaf != Leaf.NONE:
		opening.door_health = maxf(opening.door_health - damage, 0.0)
		if opening.door_health == 0.0:
			opening.leaf = Leaf.NONE
			planks = DOOR_PLANKS
	else:
		return false
	struck.emit(key)
	if planks == 0:
		_keep(key)
		return false
	if pack:
		pack.add("planks", planks)
	_change(key)
	return true


## What can be built there with what's in the pack: a door in an empty doorway,
## and a barricade where that's too dear or there's a door already.
func buildable(key: Vector2i, pack: Pack) -> Part:
	for part in missing(key):
		if pack.has_all(COSTS[part]):
			return part
	return Part.NOTHING


## What could still be built there, whatever it costs.
func missing(key: Vector2i) -> Array[Part]:
	if barricaded(key):
		return []
	if leaf(key) == Leaf.NONE and wall(key).opening == BuildingTemplate.Opening.DOOR:
		return [Part.DOOR, Part.BARRICADE]
	return [Part.BARRICADE]


## Builds that, from what's in the pack, and returns what it was.
func build(key: Vector2i, pack: Pack) -> Part:
	var part := buildable(key, pack)
	if part == Part.NOTHING:
		return part
	pack.remove_all(COSTS[part])
	if part == Part.DOOR:
		_openings[key].leaf = Leaf.SHUT
		_openings[key].door_health = DOOR_HEALTH
	else:
		_openings[key].boards_health = BOARDS_HEALTH
	_change(key)
	return part


## Takes a barricade off. False if there's none.
func take_down(key: Vector2i, pack: Pack) -> bool:
	if not barricaded(key):
		return false
	_openings[key].boards_health = 0.0
	pack.add("planks", BOARDS_PLANKS)
	_change(key)
	return true


## Makes one whole and as asked, for tests and recordings.
func put(key: Vector2i, as_leaf: Leaf, with_boards := false) -> void:
	_openings[key].leaf = as_leaf
	_openings[key].door_health = DOOR_HEALTH if as_leaf != Leaf.NONE else 0.0
	_openings[key].boards_health = BOARDS_HEALTH if with_boards else 0.0
	_change(key)


## The nearest opening a look goes through within `reach` metres, or NOWHERE. It
## doesn't know what's in the way.
func looked_at(eyes: Vector3, ahead: Vector3, reach: float) -> Vector2i:
	var found := NOWHERE
	var nearest := reach
	for of in _numbers:
		var away := Vector2(of.position.x - eyes.x, of.position.z - eyes.z)
		if away.length() > of.plan().extent().length() / 2 + reach:
			continue
		for key in keys_of(of):
			var far := distance_through(key, eyes, ahead)
			if far <= nearest:
				nearest = far
				found = key
	return found


## How far along a look goes through an opening, or INF.
func distance_through(key: Vector2i, eyes: Vector3, ahead: Vector3) -> float:
	var own := wall(key)
	var plan := building(key).plan()
	var inverse := building(key).transform().affine_inverse()
	var start := inverse * eyes - middle_of(plan, own)
	var way := inverse.basis * ahead
	var across := 2 if own.along_x else 0
	if is_zero_approx(way[across]):
		return INF
	var far := -start[across] / way[across]
	var at := start + way * far
	if far < 0.0 or at.y < 0.0 or at.y > plan.opening_top(own.opening) or absf(at[2 - across]) > plan.opening_width(own.opening) / 2:
		return INF
	return far


## Of a template's opening, on the floor, in metres from the building's middle.
static func middle_of(plan: BuildingTemplate, own: BuildingTemplate.Wall) -> Vector3:
	var corner := plan.corner(own.at)
	var half := BuildingTemplate.TILE / 2
	return Vector3(corner.x + half, 0, corner.y) if own.along_x else Vector3(corner.x, 0, corner.y + half)


func _start_over() -> void:
	_openings.clear()
	if world == null:
		return
	for number in world.buildings.size():
		var walls := world.buildings[number].plan().walls
		for i in walls.size():
			if walls[i].opening >= BuildingTemplate.Opening.DOOR:
				var key := Vector2i(number, i)
				_openings[key] = _first(key, walls[i])
				_hold(key)
	replaced.emit()


# As the world had it, or as it was saved.
func _first(key: Vector2i, own: BuildingTemplate.Wall) -> Opening:
	var opening := Opening.new()
	if _changed.has(key):
		opening.leaf = _changed[key][0]
		opening.door_health = _changed[key][1]
		opening.boards_health = _changed[key][2]
		return opening
	if own.opening != BuildingTemplate.Opening.DOOR:
		return opening
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([world.world_seed, "door", key])
	var luck := rng.randf()
	var open := OUTSIDE_OPEN if own.outside else INSIDE_OPEN
	if luck < open:
		opening.leaf = Leaf.OPEN
	elif luck < open + (OUTSIDE_SHUT if own.outside else INSIDE_SHUT):
		opening.leaf = Leaf.SHUT
	opening.door_health = DOOR_HEALTH if opening.leaf != Leaf.NONE else 0.0
	return opening


func _change(key: Vector2i) -> void:
	_keep(key)
	_hold(key)
	changed.emit(key)


func _keep(key: Vector2i) -> void:
	var opening := _openings[key]
	_changed[key] = [opening.leaf, opening.door_health, opening.boards_health]


# Tells the building how much scent gets through now.
func _hold(key: Vector2i) -> void:
	var through := 1.0
	if leaf(key) == Leaf.SHUT:
		through *= ScentField.through("wood", DOOR_THICKNESS)
	if barricaded(key):
		through *= ScentField.through("wood", BOARDS_THICKNESS)
	building(key).held[wall(key)] = through


func to_dict() -> Dictionary:
	return {"changed": _changed}


func from_dict(data: Dictionary) -> void:
	_changed.assign(data["changed"])
	_start_over()
