class_name Settlement
extends RefCounted
## A place where people used to live, as plain data. SettlementPlanner decides
## where they go.

enum Size { HAMLET, TOWN, CITY }

const RADIUS: Dictionary[Size, float] = {Size.HAMLET: 35.0, Size.TOWN: 75.0, Size.CITY: 150.0}
const SIZE_DANGER: Dictionary[Size, float] = {Size.HAMLET: 0.05, Size.TOWN: 0.3, Size.CITY: 0.6}
const DISTANCE_DANGER := 0.4 # added at the furthest

var name := ""
var size := Size.HAMLET
var position := Vector3.ZERO # the middle, on the ground
var radius := 0.0
## From 0 to 1: how dangerous, and how rewarding, the place is.
var danger := 0.0


## `distance` from the spawn is 1 at half the world's width or beyond.
static func danger_of(p_size: Size, distance: float) -> float:
	return SIZE_DANGER[p_size] + DISTANCE_DANGER * clampf(distance, 0.0, 1.0)


func size_name() -> String:
	return (Size.find_key(size) as String).to_lower()


func to_array() -> Array:
	return [name, size, position, radius, danger]
