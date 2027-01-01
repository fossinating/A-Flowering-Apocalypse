class_name Room
extends RefCounted
## One room of a building, as plain data: a slot filled from a RoomTemplate.

var type := ""
var template := "" # the RoomTemplate's id
var rect := Rect2() # metres from the building's middle, walls included
var furniture: Array[Furniture] = []


func to_array() -> Array:
	return [type, template, rect, furniture.map(func(item: Furniture) -> Array: return item.to_array())]
