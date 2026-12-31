class_name Road
extends RefCounted
## A road between two settlements, as plain data.

## Their numbers in WorldMap.settlements.
var from := 0
var to := 0
## Down the middle, on the ground, from one settlement's middle to the other's.
## Two points further apart than the rest are the ends of a bridge.
var points := PackedVector3Array()
var overgrown := false


func to_array() -> Array:
	return [from, to, points, overgrown]
