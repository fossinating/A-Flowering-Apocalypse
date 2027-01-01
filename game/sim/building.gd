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
## What gets through each way through that can be shut (Doors sets it). Ones that
## aren't here are open.
var held: Dictionary[BuildingTemplate.Wall, float] = {}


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


## Where a straight line from one place to another crosses its walls, height
## aside, nearest first. A corner of the tile grid counts once.
func crossings(from: Vector3, to: Vector3) -> Array[Crossing]:
	var own := plan()
	var inverse := transform().affine_inverse()
	var start := inverse * from
	var end := inverse * to
	# In metres from the plan's back left corner.
	var a := Vector2(start.x, start.z) + own.extent() / 2
	var b := Vector2(end.x, end.z) + own.extent() / 2
	var found: Array[Crossing] = []
	_cross_grid(found, own, a, b, false)
	_cross_grid(found, own, a, b, true)
	found.sort_custom(func(x: Crossing, y: Crossing) -> bool: return x.at < y.at)
	# Two walls met within 2 mm are the same corner.
	var together := 0.002 / maxf(a.distance_to(b), 0.002)
	var once: Array[Crossing] = []
	for crossing in found:
		if once.is_empty() or crossing.at - once[-1].at > together:
			once.append(crossing)
		else:
			once[-1].through = minf(once[-1].through, crossing.through)
	return once


# The walls along the grid lines of one direction: along x (lines of one z) or not.
func _cross_grid(found: Array[Crossing], own: BuildingTemplate, a: Vector2, b: Vector2, along_x: bool) -> void:
	var across := 1 if along_x else 0 # the axis the line has to move along to cross
	var along := 1 - across
	var run := b[across] - a[across]
	if is_zero_approx(run):
		return
	var tile_size := BuildingTemplate.TILE
	var first := maxi(0, ceili(minf(a[across], b[across]) / tile_size - 0.001))
	var last := mini(own.size[across], floori(maxf(a[across], b[across]) / tile_size + 0.001))
	for line in range(first, last + 1):
		var t := (line * tile_size - a[across]) / run
		if t <= 0.0 or t > 1.0:
			continue
		var place := lerpf(a[along], b[along], t)
		if place < -0.0005 or place > own.size[along] * tile_size + 0.0005:
			continue
		var tile := clampi(floori(place / tile_size), 0, own.size[along] - 1)
		var corner_at := Vector2i(tile, line) if along_x else Vector2i(line, tile)
		var wall := own.wall_at(corner_at, along_x)
		if wall:
			found.append(Crossing.new(t, _through(own, wall, place - tile * tile_size)))


# What gets through one tile's wall, this many metres along it.
func _through(own: BuildingTemplate, wall: BuildingTemplate.Wall, along: float) -> float:
	var in_doorway := absf(along - BuildingTemplate.TILE / 2) <= BuildingTemplate.DOOR_WIDTH / 2
	if ScentField.OPEN.has(wall.opening) and (wall.opening != BuildingTemplate.Opening.DOOR or in_doorway):
		return ScentField.OPEN[wall.opening] * held.get(wall, 1.0)
	if wall.outside:
		return ScentField.through(own.material, own.thickness)
	return ScentField.through(ScentField.INSIDE_MATERIAL, ScentField.INSIDE_THICKNESS)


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
