class_name Simulation
extends RefCounted
## The game's simulation core. It moves in fixed ticks whatever the frame rate,
## needs no scene tree, and its whole state goes through to_dict()/from_dict().

const TICKS_PER_SECOND := 10
## An in-game hour is a real minute, so a day is 24 minutes.
const TICKS_PER_HOUR := 60 * TICKS_PER_SECOND
## A frame catches up by this many ticks at most, so a freeze can't snowball.
const MAX_TICKS_PER_ADVANCE := 5
# 60 frames of 1/60 s add up to a hair under 1 s; this still makes it 10 ticks.
const _ROUNDING := 1e-6

## Ticks completed since the world began.
var tick_count := 0
var world_seed := 0
## The only source of randomness systems may use.
var rng := RandomNumberGenerator.new()

var _systems: Dictionary[String, SimSystem] = {}
var _pending := 0.0 # real time not simulated yet, in ticks; never saved


func _init(p_seed: int = 0) -> void:
	world_seed = p_seed
	rng.seed = p_seed


## Systems tick in the order they're added. The id names the system in saves.
func add_system(id: String, system: SimSystem) -> void:
	if _systems.has(id):
		push_error("Simulation already has a system '%s'" % id)
		return
	_systems[id] = system


## Run exactly one tick.
func step() -> void:
	for system: SimSystem in _systems.values():
		system.tick(self)
	tick_count += 1


## Call once per frame with the frame's delta. Returns the ticks it ran.
func advance(delta: float) -> int:
	_pending += delta * TICKS_PER_SECOND
	var due := floori(_pending + _ROUNDING)
	if due > MAX_TICKS_PER_ADVANCE:
		due = MAX_TICKS_PER_ADVANCE
		_pending = 0.0
	else:
		_pending -= due
	for i in due:
		step()
	return due


## A copy of the whole state, safe to keep while the simulation runs on.
func to_dict() -> Dictionary:
	var systems := {}
	for id: String in _systems:
		systems[id] = _systems[id].to_dict().duplicate(true)
	return {
		"tick_count": tick_count,
		"world_seed": world_seed,
		"rng_state": rng.state,
		"systems": systems,
	}


## Restore a to_dict() copy. The same systems must have been added. If the data
## doesn't fit, returns ERR_INVALID_DATA and changes nothing.
func from_dict(data: Dictionary) -> Error:
	var problem := _find_problem(data)
	if problem:
		push_error("Can't load simulation state: " + problem)
		return ERR_INVALID_DATA
	tick_count = data["tick_count"]
	world_seed = data["world_seed"]
	rng.seed = world_seed # setting the seed resets the state, so it goes first
	rng.state = data["rng_state"]
	_pending = 0.0
	for id: String in _systems:
		_systems[id].from_dict(data["systems"][id].duplicate(true))
	return OK


func _find_problem(data: Dictionary) -> String:
	for key: String in ["tick_count", "world_seed", "rng_state"]:
		if typeof(data.get(key)) != TYPE_INT:
			return "'%s' is missing or not an integer" % key
	if typeof(data.get("systems")) != TYPE_DICTIONARY:
		return "'systems' is missing or not a dictionary"
	var saved: Dictionary = data["systems"]
	for id: String in _systems:
		if typeof(saved.get(id)) != TYPE_DICTIONARY:
			return "nothing saved for system '%s'" % id
	for id: Variant in saved:
		if not _systems.has(id):
			return "unknown system '%s'" % id
	return ""
