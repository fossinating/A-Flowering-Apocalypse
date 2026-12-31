class_name ScentField
extends SimSystem
## Everything that smells, the wind, and what a nose can smell from where it is.
##
## Things lying in the world (KINDS) are kept and saved here. Bodies are only
## looked at: their owners tick and save them, and add them again after a load.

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

## Where the wind blows to (x and z), from still (length 0) to full strength (1).
var wind := Vector2.ZERO:
	set(value):
		wind = value.limit_length(1.0)
## Off holds the wind as it is.
var wind_drifts := true

var _wind_target := Vector2.ZERO
var _sources: Dictionary[String, Dictionary] = {}
var _next_id := 1
var _bodies: Dictionary[String, BodyScent] = {}


## Put something that smells in the world. Returns the id it goes by.
func add_source(kind: String, position: Vector3) -> String:
	var id := "%s_%d" % [kind, _next_id]
	_next_id += 1
	_sources[id] = {"kind": kind, "position": position, "age": 0, "lit": true}
	return id


## Light a fire or put it out.
func set_lit(id: String, lit: bool) -> void:
	_sources[id]["lit"] = lit


func add_body(id: String, body: BodyScent) -> void:
	_bodies[id] = body


## Remove a source or a body.
func remove(id: String) -> void:
	_sources.erase(id)
	_bodies.erase(id)


func ids() -> Array[String]:
	return _sources.keys() + _bodies.keys()


## One of KINDS, or "body".
func kind_of(id: String) -> String:
	return "body" if _bodies.has(id) else _sources[id]["kind"]


func position_of(id: String) -> Vector3:
	return _bodies[id].position if _bodies.has(id) else _sources[id]["position"]


## How far away this can be smelled by a nose in that direction from it, in
## metres, after masks and wind.
func reach(id: String, direction: Vector3) -> float:
	var scent := _bodies[id].scent() if _bodies.has(id) else _source_scent(_sources[id])
	if scent <= 0.0 or _is_near_bloom(position_of(id)):
		return 0.0
	var flat := Vector2(direction.x, direction.z).normalized()
	return scent * (1.0 + WIND_EFFECT * wind.dot(flat))


## What a nose at this point smells: the "total" of every scent that reaches it,
## and the "strongest" one's id ("" for none), "strength" and "position".
## Strength is reach over distance. Pass the nose's own id to ignore itself.
func smell_at(point: Vector3, ignore := "") -> Dictionary:
	var smelled := {"total": 0.0, "strongest": "", "strength": 0.0, "position": Vector3.ZERO}
	for id in ids():
		if id == ignore:
			continue
		var offset := point - position_of(id)
		var distance := offset.length()
		var far := reach(id, offset)
		if far <= 0.0 or distance > far:
			continue
		var strength := far / maxf(distance, CLOSEST)
		smelled.total += strength
		if strength > smelled.strength:
			smelled.strongest = id
			smelled.strength = strength
			smelled.position = position_of(id)
	return smelled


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
