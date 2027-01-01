class_name Building
extends RefCounted
## A building standing in a settlement, as plain data: a BuildingTemplate with its
## rooms filled. BuildingPlacer decides where they go.

var template := "" # the BuildingTemplate's id
var settlement := 0 # its number in WorldMap.settlements
var district := District.Kind.NONE
var position := Vector3.ZERO # the middle, on the ground floor
var turns := 0 # quarter turns; at 0 its front is to the south (+z)
var storeys := 1
var wall_colour := Color.WHITE
var roof_colour := Color.WHITE
var rooms: Array[Room] = []


func plan() -> BuildingTemplate:
	return BuildingTemplate.of(template)


func transform() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, turns * PI / 2), position)


## From above, in world metres.
func footprint() -> Rect2:
	var flat := plan().extent()
	if turns % 2 == 1:
		flat = Vector2(flat.y, flat.x)
	return Rect2(Vector2(position.x, position.z) - flat / 2, flat)


## Just outside each way in, in world metres: [front ones only, or all].
func ways_in(front_only := false) -> PackedVector3Array:
	var places := PackedVector3Array()
	var own := plan()
	for wall in own.walls:
		if not wall.outside or wall.opening < BuildingTemplate.Opening.DOOR:
			continue
		var front := wall.along_x and wall.at.y == own.size.y
		if front_only and not front:
			continue
		var at := own.corner(wall.at)
		var half := BuildingTemplate.TILE / 2
		if wall.along_x:
			at += Vector2(half, 1.0 if front else -1.0)
		else:
			at += Vector2(1.0 if wall.at.x == own.size.x else -1.0, half)
		places.append(transform() * Vector3(at.x, 0, at.y))
	return places


## The room a place is in, height aside, or null.
func room_at(place: Vector3) -> Room:
	var inside := transform().affine_inverse() * place
	for room in rooms:
		if room.rect.has_point(Vector2(inside.x, inside.z)):
			return room
	return null


## The furniture at a place, as [its room's number, its own], or (-1, -1).
func furniture_at(place: Vector3) -> Vector2i:
	var inside := transform().affine_inverse() * place
	var flat := Vector2(inside.x, inside.z)
	for r in rooms.size():
		for f in rooms[r].furniture.size():
			var item := rooms[r].furniture[f]
			if inside.y >= 0 and inside.y <= item.size().y + 0.01 and item.footprint().grow(0.01).has_point(flat):
				return Vector2i(r, f)
	return Vector2i(-1, -1)


func to_array() -> Array:
	return [template, settlement, district, position, turns, storeys, wall_colour, roof_colour,
		rooms.map(func(room: Room) -> Array: return room.to_array())]
