class_name BuildingMesh
extends RefCounted
## Turns a Building into one drawn mesh and one solid shape, in metres from its
## middle on the ground floor.

const TILE := BuildingTemplate.TILE
const EAVES := 0.4 # metres the roof sticks out
const DOOR_TOP := 2.2
const GATE_TOP := 2.6
const SILL := 0.9
const WINDOW_TOP := 2.1
const TALL := 4.0 # a room this high has taller windows and gates
const FOUNDATION := 0.8 # metres below the floor
const RAMP := Vector2(1.6, 0.45) # out from a door, and down: more than the ground can drop
const PARAPET := 0.5
const PAINTED := 0.02 # what's painted on a wall stands out this far
const TOWER := Vector3(4, 7, 4)
const SPIRE := 4.0
const CHIMNEY := Vector3(1.6, 9, 1.6)

const DARK_GLASS := Color(0.20, 0.27, 0.34)
const GLASS := Color(0.65, 0.82, 0.90, 0.28)
const FOUNDATION_COLOUR := Color(0.45, 0.44, 0.42)
const RAMP_COLOUR := Color(0.56, 0.55, 0.52)
const CEILING := Color(0.80, 0.79, 0.75)
const INSIDE := Color(0.84, 0.81, 0.73)
const BARE_INSIDE := Color(0.62, 0.60, 0.56)
const BARE: Array[String] = ["farm", "workshop", "warehouse", "factory", "boathouse"] # not plastered
const FRAME := Color(0.90, 0.89, 0.85)
const WOODEN := Color(0.55, 0.40, 0.26)
const CONCRETE := Color(0.52, 0.52, 0.50)
const CARPET := Color(0.38, 0.43, 0.50)
const TILES := Color(0.78, 0.80, 0.79)
const DIRT := Color(0.47, 0.38, 0.27)
const FLOORS: Dictionary[String, Color] = {
	"bathroom": TILES, "kitchen": Color(0.70, 0.64, 0.54), "ward": Color(0.66, 0.76, 0.74), "surgery": Color(0.62, 0.74, 0.76),
	"pharmacy": TILES, "grocery": TILES, "mall_hall": Color(0.82, 0.77, 0.68), "office": CARPET, "meeting": CARPET,
	"reception": Color(0.68, 0.66, 0.62), "hall": Color(0.60, 0.50, 0.38), "barn": DIRT, "shed": DIRT, "warehouse": CONCRETE, "factory": CONCRETE,
	"workshop": CONCRETE, "storeroom": CONCRETE, "boathouse": CONCRETE, "nave": Color(0.60, 0.58, 0.54),
}

static var _paint: StandardMaterial3D
static var _glass: StandardMaterial3D

var _plan: BuildingTemplate
var _building: Building
var _half := Vector2.ZERO # of the building, to the middle of its outer walls
var _edge := Vector2.ZERO # to their outer faces
var _inside := INSIDE
var _points := PackedVector3Array()
var _normals := PackedVector3Array()
var _colours := PackedColorArray()
var _panes := PackedVector3Array()
var _solid := PackedVector3Array()


## A body to put at Building.transform().
static func build(building: Building) -> StaticBody3D:
	var own := BuildingMesh.new()
	own._building = building
	own._plan = building.plan()
	own._half = own._plan.extent() / 2
	own._edge = own._half + Vector2.ONE * own._plan.thickness / 2
	if own._plan.kind in BARE:
		own._inside = BARE_INSIDE
	own._add_ground_floor()
	own._add_upstairs()
	own._add_roof()
	for room in building.rooms:
		for item in room.furniture:
			own._add_furniture(item)
	return own._body()


func _body() -> StaticBody3D:
	if _paint == null:
		_paint = StandardMaterial3D.new()
		_paint.vertex_color_use_as_albedo = true
		_paint.vertex_color_is_srgb = true
		_paint.roughness = 1.0
		_glass = StandardMaterial3D.new()
		_glass.albedo_color = GLASS
		_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_glass.cull_mode = BaseMaterial3D.CULL_DISABLED
		_glass.roughness = 0.2
	var mesh := ArrayMesh.new()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colours
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _paint)
	if not _panes.is_empty():
		arrays = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = _panes
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(1, _glass)
	var drawn := MeshInstance3D.new()
	drawn.name = "Drawn"
	drawn.mesh = mesh
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(_solid)
	var solid := CollisionShape3D.new()
	solid.shape = shape
	var body := StaticBody3D.new()
	body.add_child(drawn)
	body.add_child(solid)
	return body


# Three corners in any order; `facing` says which side is the front.
func _triangle(a: Vector3, b: Vector3, c: Vector3, facing: Vector3, colour: Color, solid := true) -> void:
	var normal := (a - c).cross(a - b).normalized()
	if normal.dot(facing) < 0:
		normal = -normal
		var other := b
		b = c
		c = other
	for corner: Vector3 in [a, b, c]:
		_points.append(corner)
		_normals.append(normal)
		_colours.append(colour)
		if solid:
			_solid.append(corner)


# Four corners in order round the edge.
func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, facing: Vector3, colour: Color, solid := true) -> void:
	_triangle(a, b, c, facing, colour, solid)
	_triangle(a, c, d, facing, colour, solid)


# One side of a box: `axis` is the way it faces, `end` which of the two.
func _side(low: Vector3, high: Vector3, axis: int, end: int, colour: Color, solid := true) -> void:
	var across := (axis + 1) % 3
	var up := (axis + 2) % 3
	var a := low
	a[axis] = (high if end == 1 else low)[axis]
	var b := a
	b[across] = high[across]
	var c := b
	c[up] = high[up]
	var d := a
	d[up] = high[up]
	var facing := Vector3.ZERO
	facing[axis] = 1 if end == 1 else -1
	_quad(a, b, c, d, facing, colour, solid)


func _box(low: Vector3, high: Vector3, colour: Color, solid := true) -> void:
	for axis in 3:
		for end in 2:
			_side(low, high, axis, end, colour, solid)


# A piece of wall: its sides at the edge of the building have the outer colour.
func _wall_box(low: Vector3, high: Vector3, without_axis := -1) -> void:
	for axis in 3:
		if axis == without_axis:
			continue
		for end in 2:
			var out := axis != 1 and absf((high if end == 1 else low)[axis]) > (_half.x if axis == 0 else _half.y) + _plan.thickness / 4
			if out and signf(high[axis] + low[axis]) != (1.0 if end == 1 else -1.0):
				out = false
			_side(low, high, axis, end, _building.wall_colour if out else _inside)


func _add_ground_floor() -> void:
	var height := _plan.height
	for room in _building.rooms:
		var area := room.rect
		var from := area.position
		var to := area.end
		for axis in 2: # on under the outer walls
			if absf(from[axis] + _half[axis]) < 0.01:
				from[axis] = -_edge[axis]
			if absf(to[axis] - _half[axis]) < 0.01:
				to[axis] = _edge[axis]
		_side(Vector3(from.x, 0, from.y), Vector3(to.x, 0, to.y), 1, 1, FLOORS.get(room.type, WOODEN))
		_side(Vector3(from.x, height, from.y), Vector3(to.x, height, to.y), 1, 0, CEILING)
	var edge := _edge
	for axis: int in [0, 2]:
		for end in 2:
			_side(Vector3(-edge.x, -FOUNDATION, -edge.y), Vector3(edge.x, 0, edge.y), axis, end, FOUNDATION_COLOUR)

	var posts: Dictionary[Vector2i, bool] = {}
	for wall in _plan.walls:
		posts[wall.at] = true
		posts[wall.at + (Vector2i(1, 0) if wall.along_x else Vector2i(0, 1))] = true
		_add_wall(wall)
	for post in posts:
		var at := _plan.corner(post)
		var half := _plan.post_half(post)
		_wall_box(Vector3(at.x - half.x, 0, at.y - half.y), Vector3(at.x + half.x, height, at.y + half.y), 1)


# One tile's width, between the posts at its ends.
func _add_wall(wall: BuildingTemplate.Wall) -> void:
	var height := _plan.height
	var lift := height - 1.5 if height >= TALL else 0.0
	var at := _plan.corner(wall.at)
	var axis := 0 if wall.along_x else 1
	var start := _plan.post_half(wall.at)[axis]
	var end := TILE - _plan.post_half(wall.at + (Vector2i(1, 0) if wall.along_x else Vector2i(0, 1)))[axis]
	var gap := BuildingTemplate.GATE_WIDTH
	var low := 0.0
	var top := height
	match wall.opening:
		BuildingTemplate.Opening.NONE:
			_wall_piece(wall, at, start, end, 0, height)
			return
		BuildingTemplate.Opening.DOOR:
			gap = BuildingTemplate.DOOR_WIDTH
			top = DOOR_TOP
		BuildingTemplate.Opening.GATE:
			top = maxf(GATE_TOP, minf(lift, 3.6))
		BuildingTemplate.Opening.WINDOW:
			gap = 1.4
			low = SILL
			top = maxf(WINDOW_TOP, lift)
	var from := maxf(start, (TILE - gap) / 2)
	var to := minf(end, (TILE + gap) / 2)
	if from - start > 0.01:
		_wall_piece(wall, at, start, from, 0, height)
	if end - to > 0.01:
		_wall_piece(wall, at, to, end, 0, height)
	if low > 0:
		_wall_piece(wall, at, from, to, 0, low)
		_pane(_along(wall, at, from, 0, low), _along(wall, at, to, 0, top))
	_wall_piece(wall, at, from, to, top, height)
	if wall.outside and wall.opening != BuildingTemplate.Opening.WINDOW:
		_add_ramp(wall, at, from, to)


# A place in a wall: `far` along it from its first corner, `out` to one side.
func _along(wall: BuildingTemplate.Wall, at: Vector2, far: float, out: float, y: float) -> Vector3:
	return Vector3(at.x + far, y, at.y + out) if wall.along_x else Vector3(at.x + out, y, at.y + far)


func _wall_piece(wall: BuildingTemplate.Wall, at: Vector2, from: float, to: float, low: float, high: float) -> void:
	var half := _plan.thickness_of(wall) / 2
	_wall_box(_along(wall, at, from, -half, low), _along(wall, at, to, half, high))


# Solid too, so you can't climb in.
func _pane(from: Vector3, to: Vector3) -> void:
	var across := Vector3(to.x - from.x, 0, to.z - from.z)
	var up := Vector3(0, to.y - from.y, 0)
	_panes.append_array([from, from + across, to, from, to, from + up])
	_solid.append_array([from, from + across, to, from, to, from + up, from, to, from + across, from, from + up, to])


# The player can't step up, and the floor is above the ground.
func _add_ramp(wall: BuildingTemplate.Wall, at: Vector2, from: float, to: float) -> void:
	var first := (at.y if wall.along_x else at.x) < 0
	var outward := (-1.0 if first else 1.0)
	var face := outward * _plan.thickness / 2
	var foot := face + outward * RAMP.x
	var a := _along(wall, at, from, face, 0)
	var b := _along(wall, at, to, face, 0)
	var c := _along(wall, at, to, foot, -RAMP.y)
	var d := _along(wall, at, from, foot, -RAMP.y)
	_quad(a, b, c, d, Vector3.UP, RAMP_COLOUR)
	_triangle(a, d, Vector3(a.x, -RAMP.y, a.z), a - b, RAMP_COLOUR)
	_triangle(b, c, Vector3(b.x, -RAMP.y, b.z), b - a, RAMP_COLOUR)


# Closed, with windows painted on.
func _add_upstairs() -> void:
	var height := _plan.height
	var edge := _edge
	var top := height * _building.storeys
	if _building.storeys > 1:
		for axis: int in [0, 2]:
			for end in 2:
				_side(Vector3(-edge.x, height, -edge.y), Vector3(edge.x, top, edge.y), axis, end, _building.wall_colour)
	var every := 1 if _plan.kind == "office" else 2
	for storey in range(1, _building.storeys):
		for axis: int in [0, 2]:
			var tiles := _plan.size.y if axis == 0 else _plan.size.x
			for tile in tiles:
				if tile % every != every - 1 and every > 1:
					continue
				for end in 2:
					var out := (edge.x if axis == 0 else edge.y) * (1 if end == 1 else -1)
					var middle := (tile + 0.5) * TILE - tiles * TILE / 2.0
					var wide := 0.85 if every == 1 else 0.65
					_painted(axis, end, out, middle, wide + 0.1, height * storey + SILL - 0.1, height * storey + WINDOW_TOP + 0.1, 1, FRAME)
					_painted(axis, end, out, middle, wide, height * storey + SILL, height * storey + WINDOW_TOP, 2, DARK_GLASS)
	if _plan.sign_colour != "":
		_box(Vector3(-_half.x, height - 0.5, edge.y - 0.02), Vector3(_half.x, height + 0.25, edge.y + 0.2), Color(_plan.sign_colour))


func _painted(axis: int, end: int, out: float, middle: float, wide: float, low: float, high: float, coats: int, colour: Color) -> void:
	out += PAINTED * coats * (1 if end == 1 else -1)
	var from := Vector3(out, low, middle - wide) if axis == 0 else Vector3(middle - wide, low, out)
	var to := Vector3(out, high, middle + wide) if axis == 0 else Vector3(middle + wide, high, out)
	_side(from, to, axis, end, colour, false)


func _add_roof() -> void:
	var top := _plan.height * _building.storeys
	var edge := _edge
	var colour := _building.roof_colour
	if _plan.roof == "gable":
		_add_gable(top, edge)
	else:
		_side(Vector3(-edge.x, top, -edge.y), Vector3(edge.x, top, edge.y), 1, 1, colour)
		for end: float in [-1.0, 1.0]:
			for along_x: bool in [true, false]:
				var middle := Vector3(0, top + PARAPET / 2, end * _half.y) if along_x else Vector3(end * _half.x, top + PARAPET / 2, 0)
				var size := Vector3(edge.x * 2, PARAPET, _plan.thickness) if along_x else Vector3(_plan.thickness, PARAPET, _half.y * 2 - _plan.thickness)
				_box(middle - size / 2, middle + size / 2, _building.wall_colour.darkened(0.12))
	if _plan.tower:
		var middle := Vector3(0, top, _half.y - TOWER.z / 2 + _plan.thickness / 2 + 0.05)
		_box(middle - Vector3(TOWER.x, 0, TOWER.z) / 2, middle + Vector3(TOWER.x / 2, TOWER.y, TOWER.z / 2), _building.wall_colour)
		_painted(2, 1, middle.z + TOWER.z / 2, 0, 0.6, top + 4, top + 6, 1, DARK_GLASS)
		_add_spire(middle + Vector3.UP * TOWER.y)
	if _plan.chimney:
		var middle := Vector3(_half.x - 2, top, -_half.y + 2)
		_box(middle - Vector3(CHIMNEY.x, 0, CHIMNEY.z) / 2, middle + Vector3(CHIMNEY.x / 2, CHIMNEY.y, CHIMNEY.z / 2), _building.wall_colour.darkened(0.2))


# The ridge runs the long way.
func _add_gable(top: float, edge: Vector2) -> void:
	var along_x := edge.x >= edge.y
	var half_width := minf(edge.x, edge.y)
	var half_long := maxf(edge.x, edge.y)
	var rise := minf(half_width * 0.65, 4.0)
	var place := func(long: float, wide: float, y: float) -> Vector3:
		return Vector3(long, y, wide) if along_x else Vector3(wide, y, long)
	var drop := rise * EAVES / half_width
	var out := half_long + EAVES
	for side: float in [-1.0, 1.0]:
		var eave := side * (half_width + EAVES)
		for facing: Vector3 in [Vector3.UP, Vector3.DOWN]:
			_quad(place.call(-out, 0.0, top + rise), place.call(out, 0.0, top + rise), place.call(out, eave, top - drop), place.call(-out, eave, top - drop),
				facing, _building.roof_colour if facing.y > 0 else _building.roof_colour.darkened(0.3))
		var end := side * half_long
		_triangle(place.call(end, -half_width, top), place.call(end, half_width, top), place.call(end, 0.0, top + rise), place.call(side, 0.0, 0.0), _building.wall_colour)


func _add_spire(base: Vector3) -> void:
	var tip := base + Vector3.UP * SPIRE
	var out := TOWER.x / 2 + 0.2
	var corners: Array[Vector3] = [Vector3(-out, 0, -out), Vector3(out, 0, -out), Vector3(out, 0, out), Vector3(-out, 0, out)]
	for i in 4:
		var a := corners[i]
		var b := corners[(i + 1) % 4]
		_triangle(base + a, base + b, tip, a + b, _building.roof_colour)
	_quad(base + corners[0], base + corners[1], base + corners[2], base + corners[3], Vector3.DOWN, _building.roof_colour)


# Drawn from its parts, solid as one box.
func _add_furniture(item: Furniture) -> void:
	var spec: Dictionary = Furniture.kinds()[item.kind]
	var own: Vector3 = spec.size
	var facing := Basis(Vector3.UP, item.turns * PI / 2)
	var at := Vector3(item.position.x, 0, item.position.y)
	var colour: Color = spec.colour
	var drawn := _points.size()
	for part: Array in spec.get("parts", [[0, 1, 0, 1, 0, 1]]):
		var low := Vector3(part[0] - 0.5, part[2], part[4] - 0.5) * own
		var high := Vector3(part[1] - 0.5, part[3], part[5] - 0.5) * own
		_turned_box(low, high, facing, at, Color(part[6] as String) if part.size() > 6 else colour)
	_turned_box(Vector3(-own.x / 2, 0, -own.z / 2), Vector3(own.x / 2, own.y, own.z / 2), facing, at, colour, true)
	assert(_points.size() > drawn)


func _turned_box(low: Vector3, high: Vector3, facing: Basis, at: Vector3, colour: Color, only_solid := false) -> void:
	var a := facing * low
	var b := facing * high
	low = a.min(b) + at
	high = a.max(b) + at
	if not only_solid:
		_box(low, high, colour, false)
		return
	var before := _points.size()
	_box(low, high, colour)
	_points.resize(before)
	_normals.resize(before)
	_colours.resize(before)
