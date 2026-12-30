class_name BodyScent
extends RefCounted
## What a living body smells of, and what hides it: the player now, settlers
## later. Whoever owns it calls tick() and saves it with their own state.
##
## One unit of scent is one metre of smell radius. All numbers are starting
## values to tune (docs/design.md, section 4).

const SWEAT_LOADED := 1.5 # times the sweat, near the carry limit
const SWEAT_HOT := 1.5 # times the sweat, in summer heat
const SWING_SWEAT := 0.5 # per melee swing
const BLEEDING := 1.0 # per second
const WASHING := 1.0 # per second

const FLOWER_MASK := 5.0 # each
const MAX_FLOWERS := 3 # more than this hide nothing extra
const PERFUME_MASK: Dictionary[String, float] = {"strong": 30.0, "light": 10.0}
const PERFUME_HOURS: Dictionary[String, int] = {"strong": 2, "light": 12}

## What is happening to the body now. Set from outside, never saved.
var position := Vector3.ZERO
var heavy_load := false
var hot := false
var washing := false

var bleeding := false
## Flowers worn.
var flowers := 0
## These don't fade: only washing takes them off.
var sweat := 0.0
var blood := 0.0

var _perfume: Dictionary[String, int] = {} # kind to ticks left


## Work up a sweat. The amount is for a light load on a mild day.
func exert(amount: float) -> void:
	sweat += amount * (SWEAT_LOADED if heavy_load else 1.0) * (SWEAT_HOT if hot else 1.0)


## One swing of a melee weapon.
func swing() -> void:
	exert(SWING_SWEAT)


## Put on "strong" or "light" perfume. More of the same restarts its time.
func wear_perfume(kind: String) -> void:
	_perfume[kind] = PERFUME_HOURS[kind] * Simulation.TICKS_PER_HOUR


## Metres of scent hidden now. Of the perfumes, only the strongest counts.
func mask() -> float:
	var perfume := 0.0
	for kind: String in _perfume:
		perfume = maxf(perfume, PERFUME_MASK[kind])
	return perfume + FLOWER_MASK * clampi(flowers, 0, MAX_FLOWERS)


## How far away the body is smelled in still air, in metres.
func scent() -> float:
	return maxf(sweat + blood - mask(), 0.0)


func tick() -> void:
	const PER_TICK := 1.0 / Simulation.TICKS_PER_SECOND
	if bleeding:
		blood += BLEEDING * PER_TICK
	if washing:
		var off := minf(sweat, WASHING * PER_TICK)
		sweat -= off
		blood = maxf(blood - (WASHING * PER_TICK - off), 0.0)
	for kind: String in _perfume.keys():
		_perfume[kind] -= 1
		if _perfume[kind] <= 0:
			_perfume.erase(kind)


func to_dict() -> Dictionary:
	return {
		"bleeding": bleeding,
		"flowers": flowers,
		"sweat": sweat,
		"blood": blood,
		"perfume": _perfume,
	}


func from_dict(data: Dictionary) -> void:
	bleeding = data["bleeding"]
	flowers = data["flowers"]
	sweat = data["sweat"]
	blood = data["blood"]
	_perfume.assign(data["perfume"])
