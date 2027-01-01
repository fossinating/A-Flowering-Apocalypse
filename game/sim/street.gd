class_name Street
extends RefCounted
## A straight street inside a settlement, as plain data. It runs along x or z.

var settlement := 0 # its number in WorldMap.settlements
var from := Vector3.ZERO
var to := Vector3.ZERO


func to_array() -> Array:
	return [settlement, from, to]
