class_name Furniture
extends RefCounted
## One piece of furniture in a building, as plain data. Its kinds are in
## data/furniture.json: a box's width, height and depth in metres, and a colour.

const PATH := "res://data/furniture.json"

var kind := ""
var position := Vector2.ZERO # the middle, in metres from the building's
var turns := 0 # quarter turns; at 0 its back is to the north

static var _kinds: Dictionary = {}


static func kinds() -> Dictionary:
	if _kinds.is_empty():
		_kinds = TemplateFile.read(PATH)
		for spec: Dictionary in _kinds.values():
			spec.size = Vector3(spec.size[0], spec.size[1], spec.size[2])
			spec.colour = Color(spec.colour as String)
	return _kinds


## Width, height and depth as it stands.
func size() -> Vector3:
	var own: Vector3 = kinds()[kind].size
	return own if turns % 2 == 0 else Vector3(own.z, own.y, own.x)


func footprint() -> Rect2:
	var flat := Vector2(size().x, size().z)
	return Rect2(position - flat / 2, flat)


func to_array() -> Array:
	return [kind, position, turns]
