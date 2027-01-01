class_name ScentField
extends SimSystem
## Everything that smells, the wind, and what a nose can smell from where it is.
##
## Things lying in the world (KINDS) are kept and saved here. Bodies are only
## looked at: their owners tick and save them, and add them again after a load.
## So are walls, both the world's buildings and single ones: whoever builds a
## wall saves it and adds it again.
##
## A scent goes straight out from where it is. Each wall on the way lets through
## only part of the distance it has left, and openings in OPEN let all of it.

## Metres of smell radius for each kind of thing. A corpse goes from the first
## number to the second as it rots.
const KINDS: Dictionary[String, Vector2] = {
	"cooking_fire": Vector2(30, 30),
	"corpse": Vector2(20, 40),
	"spoiled_food": Vector2(5, 5),
	"waste": Vector2(10, 10),
	"bloomed_dead": Vector2.ZERO, # hides scents instead
}
const ROT_HOURS := 48
const BLOOM_RADIUS := 8.0 # nothing this close to a bloomed dead can be smelled
const WIND_EFFECT := 0.5 # up to this much further downwind, or less far upwind
const CLOSEST := 1.0 # metres; nearer than this smells no stronger
const OUTLINE_EDGE := 0.001 # radians either side of where an outline can jump
## How much of the distance a scent has left gets through 10 cm of each material.
## A wall twice as thick lets through that share of that share.
const MATERIALS: Dictionary[String, float] = {
	"metal": 0.59, "wood": 0.74, "plaster": 0.71, "brick": 0.67, "concrete": 0.63, "stone": 0.71,
	"sealed": 0.32, # only for walls players build
}
## How much gets through an opening in a wall with nothing shut in it. One that isn't here, such as a
## window, counts as the wall it's in.
const OPEN: Dictionary[BuildingTemplate.Opening, float] = {
	BuildingTemplate.Opening.DOOR: 1.0, BuildingTemplate.Opening.GATE: 1.0,
}
# What the walls between a building's rooms count as.
const INSIDE_MATERIAL := "plaster"
const INSIDE_THICKNESS := 0.1

## Where the wind blows to (x and z), from still (length 0) to full strength (1).
var wind := Vector2.ZERO:
	set(value):
		wind = value.limit_length(1.0)
## Off holds the wind as it is.
var wind_drifts := true
## Whose buildings hold scent in. Null where there are none.
var world: WorldMap:
	set(value):
		world = value
		_built += 1
		_buildings.clear()
		_footprints.clear()
		if world:
			# Kept because working a footprint out is too slow to do for every scent.
			for building in world.buildings:
				_buildings.append(building)
				_footprints.append(building.footprint())
## Single walls standing outside any building, by id.
var walls: Dictionary[String, ScentWall] = {}

var _wind_target := Vector2.ZERO
var _sources: Dictionary[String, Dictionary] = {}
var _next_id := 1
var _bodies: Dictionary[String, BodyScent] = {}
var _buildings: Array[Building] = []
var _footprints: Array[Rect2] = [] # of _buildings, in the same order
var _built := 0 # counts changes to what's built
var _outlines: Dictionary[String, Array] = {} # id: [what it was made from, outline]


## How much of the distance a scent has left gets through a wall.
static func through(material: String, thickness: float) -> float:
	return pow(MATERIALS[material], thickness / 0.1)


## Put something that smells in the world. Returns the id it goes by.
func add_source(kind: String, position: Vector3) -> String:
	var id := "%s_%d" % [kind, _next_id]
	_next_id += 1
	_sources[id] = {"kind": kind, "position": position, "age": 0, "lit": true}
	return id


## Light a fire or put it out.
func set_lit(id: String, lit: bool) -> void:
	_sources[id]["lit"] = lit


func add_wall(id: String, wall: ScentWall) -> void:
	walls[id] = wall
	_built += 1


func remove_wall(id: String) -> void:
	walls.erase(id)
	_built += 1


## Call it when a door or anything else in a building opens, shuts or breaks.
func rebuilt() -> void:
	_built += 1


func add_body(id: String, body: BodyScent) -> void:
	_bodies[id] = body


## Remove a source or a body.
func remove(id: String) -> void:
	_sources.erase(id)
	_bodies.erase(id)
	_outlines.erase(id)


func ids() -> Array[String]:
	return _sources.keys() + _bodies.keys()


## One of KINDS, or "body".
func kind_of(id: String) -> String:
	return "body" if _bodies.has(id) else _sources[id]["kind"]


func position_of(id: String) -> Vector3:
	return _bodies[id].position if _bodies.has(id) else _sources[id]["position"]


## How far away this can be smelled by a nose in that direction from it, in
## metres, after masks, wind and walls.
func reach(id: String, direction: Vector3) -> float:
	var flat := Vector3(direction.x, 0, direction.z).normalized()
	var left := _open_reach(id, flat)
	if left <= 0.0:
		return 0.0
	var from := position_of(id)
	var to := from + flat * left
	return _ends_at(from, to, left, _things_near(_box(from, to)))


## Where a smell ends, as offsets from it on the level, in order of angle (anti-
## clockwise from +x, seen from above). Empty if it can't be smelled. There are
## `points` of them evenly round, and more wherever walls make the shape jump.
##
## In a city one takes about 10 ms, so it's kept until the smell has moved, or
## its scent, the wind or what's built has changed enough to see.
func outline(id: String, points := 96) -> PackedVector3Array:
	var scent := _scent_of(id)
	if scent <= 0.0:
		return PackedVector3Array()
	var made_from := [position_of(id).snappedf(0.05), snappedf(scent, 0.1), wind.snappedf(0.01), points, _built]
	if not _outlines.has(id) or _outlines[id][0] != made_from:
		_outlines[id] = [made_from, _work_out_outline(id, scent, points)]
	return _outlines[id][1]


func _work_out_outline(id: String, scent: float, points: int) -> PackedVector3Array:
	var edge := PackedVector3Array()
	var from := position_of(id)
	var most := scent * (1.0 + WIND_EFFECT * wind.length())
	var things := _things_near(Rect2(from.x, from.z, 0, 0).grow(most))

	var angles := PackedFloat64Array()
	for i in points:
		angles.append(TAU * i / points)
	var boxes: Array[Rect2] = []
	for thing in things:
		var places := PackedVector3Array()
		if thing is Building:
			var transform: Transform3D = thing.transform()
			for at: Vector2 in thing.plan().breaks():
				places.append(transform * Vector3(at.x, 0, at.y))
			boxes.append(thing.footprint().grow(0.1))
		else:
			places = PackedVector3Array([thing.from, thing.to])
			boxes.append(_box(thing.from, thing.to))
		for place in places:
			var way := Vector2(place.x - from.x, place.z - from.z)
			if way.length() > most:
				continue
			var angle := atan2(-way.y, way.x)
			angles.append(fposmod(angle - OUTLINE_EDGE, TAU))
			angles.append(fposmod(angle + OUTLINE_EDGE, TAU))
	angles.sort()

	var on_the_way: Array[RefCounted] = []
	for angle in angles:
		var direction := Vector3(cos(angle), 0, -sin(angle))
		var left := _blown(scent, direction)
		var to := from + direction * left
		var line := _box(from, to)
		on_the_way.clear()
		for i in things.size():
			if line.intersects(boxes[i]):
				on_the_way.append(things[i])
		var offset := direction * _ends_at(from, to, left, on_the_way)
		if edge.is_empty() or offset.distance_to(edge[-1]) >= 0.01:
			edge.append(offset)
	return edge


## What a nose at this point smells: the "total" of every scent that reaches it,
## and the "strongest" one's id ("" for none), "strength" and "position".
## Strength is reach over distance. Pass the nose's own id to ignore itself.
func smell_at(point: Vector3, ignore := "") -> Dictionary:
	var smelled := {"total": 0.0, "strongest": "", "strength": 0.0, "position": Vector3.ZERO}
	for id in ids():
		if id == ignore:
			continue
		var from := position_of(id)
		var offset := point - from
		var distance := offset.length()
		var far := _open_reach(id, offset)
		if far <= 0.0 or distance > far: # walls only make it less
			continue
		# Only the walls between the scent and the nose count.
		far = _ends_at(from, point, far, _things_near(_box(from, point)))
		if distance > far:
			continue
		var strength := far / maxf(distance, CLOSEST)
		smelled.total += strength
		if strength > smelled.strength:
			smelled.strongest = id
			smelled.strength = strength
			smelled.position = from
	return smelled


# The reach if nothing were built.
func _open_reach(id: String, direction: Vector3) -> float:
	return _blown(_scent_of(id), direction)


# Metres of smell in still air with nothing built, after masks.
func _scent_of(id: String) -> float:
	var scent := _bodies[id].scent() if _bodies.has(id) else _source_scent(_sources[id])
	return 0.0 if scent <= 0.0 or _is_near_bloom(position_of(id)) else scent


func _blown(scent: float, direction: Vector3) -> float:
	var flat := Vector2(direction.x, direction.z).normalized()
	return scent * (1.0 + WIND_EFFECT * wind.dot(flat))


# How far a scent with `left` metres to go gets towards `to`, crossing the walls
# of these buildings and single walls on the way, nearest first.
func _ends_at(from: Vector3, to: Vector3, left: float, things: Array[RefCounted]) -> float:
	var crossed: Array[Crossing] = []
	for thing in things:
		crossed.append_array(thing.crossings(from, to))
	crossed.sort_custom(func(a: Crossing, b: Crossing) -> bool: return a.at < b.at)
	var length := from.distance_to(to)
	var gone := 0.0
	for crossing in crossed:
		var there := crossing.at * length
		if there >= gone + left:
			break
		left = (left - (there - gone)) * crossing.through
		gone = there
	return gone + left


# The buildings and single walls in an area seen from above.
func _things_near(box: Rect2) -> Array[RefCounted]:
	var near: Array[RefCounted] = []
	for i in _footprints.size():
		if box.intersects(_footprints[i]):
			near.append(_buildings[i])
	for wall: ScentWall in walls.values():
		if box.intersects(_box(wall.from, wall.to)):
			near.append(wall)
	return near


# Around two places seen from above, with some width even for a straight line.
func _box(a: Vector3, b: Vector3) -> Rect2:
	return Rect2(a.x, a.z, 0, 0).expand(Vector2(b.x, b.z)).grow(0.1)


func tick(sim: Simulation) -> void:
	for source: Dictionary in _sources.values():
		source["age"] += 1
	if wind_drifts:
		if sim.tick_count % Simulation.TICKS_PER_HOUR == 0:
			_wind_target = Vector2.from_angle(sim.rng.randf() * TAU) * sim.rng.randf()
		# Full strength one way to full strength the other takes an hour.
		wind = wind.move_toward(_wind_target, 2.0 / Simulation.TICKS_PER_HOUR)


func _source_scent(source: Dictionary) -> float:
	if not source["lit"]:
		return 0.0
	var fresh_to_old := KINDS[source["kind"]]
	var rot := minf(float(source["age"]) / (ROT_HOURS * Simulation.TICKS_PER_HOUR), 1.0)
	return lerpf(fresh_to_old.x, fresh_to_old.y, rot)


func _is_near_bloom(position: Vector3) -> bool:
	for source: Dictionary in _sources.values():
		if source["kind"] == "bloomed_dead" and position.distance_to(source["position"]) <= BLOOM_RADIUS:
			return true
	return false


func to_dict() -> Dictionary:
	return {
		"wind": wind,
		"wind_target": _wind_target,
		"wind_drifts": wind_drifts,
		"sources": _sources,
		"next_id": _next_id,
	}


func from_dict(data: Dictionary) -> void:
	wind = data["wind"]
	_wind_target = data["wind_target"]
	wind_drifts = data["wind_drifts"]
	_sources.assign(data["sources"])
	_next_id = data["next_id"]
	_outlines.clear()
