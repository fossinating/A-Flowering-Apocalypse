class_name ZombieMind
extends RefCounted
## What one zombie wants, by smell alone. It heads for whatever smells strongest
## where it stands. When that stops, it searches where it last smelled it, then
## goes back to wandering.
##
## It only says where to go and how fast. Whoever walks it there sets `position`:
## its scene while it has a body, and `walk` while it hasn't.

enum State { WANDER, TRACK, SEARCH }

const TRACK_SPEED := 3.0 # the player walks at 4
const SEARCH_SPEED := 2.0
const WANDER_SPEED := 1.0
const STOP_AT := 1.2 # metres from what it's after
const SEARCH_RADIUS := 4.0 # around where the smell stopped
const WANDER_RADIUS := 8.0 # around where it is
const SEARCH_SECONDS := 10
const TRAVEL_SECONDS := 30 # to get to where the smell stopped, at most
const SEARCH_TURN_SECONDS := 2 # on one spot before trying another
const WANDER_TURN_SECONDS := 8

## Where it is. Set by its scene each frame, if it has one.
var position := Vector3.ZERO
## Whether a scene walks it. Not saved.
var has_body := false
## Metres still to walk, if its scene has a route there: more than the straight
## line when there's a wall to get round. Not saved.
var way_left := 0.0

var state := State.WANDER
## Where it's going.
var target := Vector3.ZERO

var _last_smelled := Vector3.ZERO
var _arrived := false # at _last_smelled, so it's looking around there
var _state_left := 0 # ticks until it gives up
var _turn_left := 0 # ticks until it picks another spot


func _init(at := Vector3.ZERO) -> void:
	position = at
	target = at


## How fast it wants to go now, in metres per second.
func speed() -> float:
	if state == State.WANDER:
		return WANDER_SPEED if _distance_to(target) > 0.2 else 0.0
	if maxf(_distance_to(target), way_left) <= STOP_AT:
		return 0.0
	return SEARCH_SPEED if _arrived else TRACK_SPEED


## Straight towards its target over the land, for a zombie without a body.
func walk(ground: WorldMap, seconds: float) -> void:
	var flat := Vector2(position.x, position.z).move_toward(Vector2(target.x, target.z), speed() * seconds)
	position = ground.on_ground(Vector3(flat.x, 0, flat.y))


func tick(field: ScentField, rng: RandomNumberGenerator) -> void:
	var smelled := field.smell_at(position)
	if smelled.strongest != "":
		state = State.TRACK
		_arrived = false
		_last_smelled = smelled.position
		target = _last_smelled
		return
	match state:
		State.TRACK:
			state = State.SEARCH
			_state_left = TRAVEL_SECONDS * Simulation.TICKS_PER_SECOND
		State.SEARCH:
			_search(rng)
		State.WANDER:
			_turn_left -= 1
			if _turn_left <= 0:
				_turn_left = WANDER_TURN_SECONDS * Simulation.TICKS_PER_SECOND
				target = _near(position, WANDER_RADIUS, rng)


func _search(rng: RandomNumberGenerator) -> void:
	_state_left -= 1
	if _state_left <= 0:
		state = State.WANDER
		_arrived = false
		_turn_left = 0
		return
	if not _arrived:
		if maxf(_distance_to(_last_smelled), way_left) > STOP_AT:
			return
		_arrived = true
		_state_left = SEARCH_SECONDS * Simulation.TICKS_PER_SECOND
		_turn_left = 0
	_turn_left -= 1
	if _turn_left <= 0:
		_turn_left = SEARCH_TURN_SECONDS * Simulation.TICKS_PER_SECOND
		target = _near(_last_smelled, SEARCH_RADIUS, rng)


func _near(middle: Vector3, radius: float, rng: RandomNumberGenerator) -> Vector3:
	return middle + Vector3.RIGHT.rotated(Vector3.UP, rng.randf() * TAU) * rng.randf_range(0.5, 1.0) * radius


func _distance_to(point: Vector3) -> float:
	return Vector2(point.x - position.x, point.z - position.z).length()


func to_dict() -> Dictionary:
	return {
		"position": position,
		"state": state,
		"target": target,
		"last_smelled": _last_smelled,
		"arrived": _arrived,
		"state_left": _state_left,
		"turn_left": _turn_left,
	}


func from_dict(data: Dictionary) -> void:
	position = data["position"]
	state = data["state"]
	target = data["target"]
	_last_smelled = data["last_smelled"]
	_arrived = data["arrived"]
	_state_left = data["state_left"]
	_turn_left = data["turn_left"]
