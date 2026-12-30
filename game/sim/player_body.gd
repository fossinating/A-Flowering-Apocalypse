class_name PlayerBody
extends SimSystem
## The player's stamina and sweat. The player scene says what they're doing
## (moving, sprinting); this works out what it costs them.
##
## All numbers are starting values to tune (docs/design.md, section 4).

const MAX_STAMINA := 100.0
const SPRINT_DRAIN := 12.5 # per second, so a full bar lasts 8 s
const REFILL_STILL := 20.0 # per second
const REFILL_WALKING := 10.0
const REFILL_DELAY := 1.0 # seconds after the last sprint
const WINDED_UNTIL := 25.0

const WALK_SWEAT := 0.1 # scent per second
const SPRINT_SWEAT := 0.8

## What the player is doing now. Set by the player scene, never saved.
var moving := false
var sprinting := false

var stamina := MAX_STAMINA
## Scent from sweat. It doesn't fade: only washing will take it off.
var sweat := 0.0
## Ran out of stamina, and can't sprint until WINDED_UNTIL is back.
var winded := false

var _refill_wait := 0 # ticks left before stamina starts to refill


func can_sprint() -> bool:
	return not winded


## How far away the player can be smelled, in metres.
func scent() -> float:
	return sweat


func tick(_sim: Simulation) -> void:
	const PER_TICK := 1.0 / Simulation.TICKS_PER_SECOND
	if sprinting:
		sweat += SPRINT_SWEAT * PER_TICK
		stamina = maxf(stamina - SPRINT_DRAIN * PER_TICK, 0.0)
		_refill_wait = roundi(REFILL_DELAY * Simulation.TICKS_PER_SECOND)
		if stamina == 0.0:
			winded = true
		return
	if moving:
		sweat += WALK_SWEAT * PER_TICK
	if _refill_wait > 0:
		_refill_wait -= 1
		return
	stamina = minf(stamina + (REFILL_WALKING if moving else REFILL_STILL) * PER_TICK, MAX_STAMINA)
	if stamina >= WINDED_UNTIL:
		winded = false


func to_dict() -> Dictionary:
	return {
		"stamina": stamina,
		"sweat": sweat,
		"winded": winded,
		"refill_wait": _refill_wait,
	}


func from_dict(data: Dictionary) -> void:
	stamina = data["stamina"]
	sweat = data["sweat"]
	winded = data["winded"]
	_refill_wait = data["refill_wait"]
