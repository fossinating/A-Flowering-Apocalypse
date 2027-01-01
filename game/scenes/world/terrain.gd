class_name Terrain
extends Node3D
## Draws a WorldMap and makes it solid, in chunks around a point, and its
## buildings (BuildingsView).

const CHUNK_CELLS := 16
const CHUNK := CHUNK_CELLS * WorldMap.CELL # metres
const LOAD_WITHIN := 320.0 # metres; the fog in main.tscn hides where it ends
const UNLOAD_BEYOND := 384.0
const CHUNKS_PER_FRAME := 2
const WALL_INSIDE_EDGE := WorldMap.EDGE # metres of sea left beyond the wall
const SEA_DRAWN := 6000.0 # metres across, so it reaches the horizon
const SEA_DROP := 0.03 # so it doesn't flicker against a river running into it

const RAIL_HEIGHT := 0.9
const RAIL_WIDTH := 0.2
const DECK_THICKNESS := 0.3
const WOOD := Color(0.42, 0.31, 0.21)

const GROUND_SHADER := preload("res://scenes/world/ground.gdshader")

## Setting it drops everything drawn for the last one.
var map: WorldMap:
	set(value):
		map = value
		_start_over()
var chunks: Dictionary[Vector2i, Node3D] = {}
var buildings := BuildingsView.new()
var paths := ZombiePaths.new()

var _ground := ShaderMaterial.new()
var _wood := StandardMaterial3D.new()
var _water := StandardMaterial3D.new()
var _loaded_around := Vector2i.MAX # all of its surroundings are there
var _parent := Node3D.new()
var _walls := StaticBody3D.new()


func _init() -> void:
	_ground.shader = GROUND_SHADER
	for colour: Array in [["road_colour", WorldColours.ROAD], ["overgrown_colour", WorldColours.OVERGROWN]]:
		_ground.set_shader_parameter(colour[0], Vector3(colour[1].r, colour[1].g, colour[1].b))
	_ground.set_shader_parameter("half_width", WorldMap.ROAD_HALF_WIDTH)
	_wood.albedo_color = WOOD
	_water.vertex_color_use_as_albedo = true
	_water.vertex_color_is_srgb = true
	_water.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_water.roughness = 0.25
	_parent.name = "Chunks"
	add_child(_parent)
	add_child(_walls)
	buildings.name = "Buildings"
	add_child(buildings)
	paths.name = "Paths"
	add_child(paths)
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * SEA_DRAWN
	var material := _water.duplicate()
	material.vertex_color_use_as_albedo = false
	material.albedo_color = _water_colour(WorldMap.Biome.SEA)
	plane.material = material
	var sea := MeshInstance3D.new()
	sea.mesh = plane
	sea.position.y = -SEA_DROP
	add_child(sea)


func _start_over() -> void:
	for chunk: Node3D in chunks.values():
		_parent.remove_child(chunk)
		chunk.queue_free()
	chunks.clear()
	_loaded_around = Vector2i.MAX
	buildings.map = map
	paths.map = map
	for wall in _walls.get_children():
		_walls.remove_child(wall)
		wall.queue_free()
	for inward: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
		var wall := CollisionShape3D.new()
		var shape := WorldBoundaryShape3D.new()
		shape.plane = Plane(inward, WALL_INSIDE_EDGE - map.size / 2.0)
		wall.shape = shape
		_walls.add_child(wall)


func chunk_at(point: Vector3) -> Vector2i:
	return Vector2i(floori((point.x + map.size / 2.0) / CHUNK), floori((point.z + map.size / 2.0) / CHUNK))


## Call every physics frame with where the player is. The ground right around it
## is there when this returns; the rest follows a few chunks at a time.
func load_around(point: Vector3) -> void:
	buildings.load_around(point)
	paths.load_around(point)
	var here := chunk_at(point)
	for z in range(-1, 2):
		for x in range(-1, 2):
			_load(here + Vector2i(x, z))
	if here == _loaded_around:
		return
	for at: Vector2i in chunks.keys():
		if (at - here).length() * CHUNK > UNLOAD_BEYOND:
			chunks[at].queue_free()
			chunks.erase(at)
	var missing: Array[Vector2i] = []
	var reach := ceili(LOAD_WITHIN / CHUNK)
	for z in range(-reach, reach + 1):
		for x in range(-reach, reach + 1):
			var at := here + Vector2i(x, z)
			if Vector2(x, z).length() * CHUNK <= LOAD_WITHIN and _exists(at) and not chunks.has(at):
				missing.append(at)
	missing.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return (a - here).length_squared() < (b - here).length_squared())
	for at in missing.slice(0, CHUNKS_PER_FRAME):
		_load(at)
	if missing.size() <= CHUNKS_PER_FRAME:
		_loaded_around = here


func _exists(at: Vector2i) -> bool:
	var across := (map.side - 1) / CHUNK_CELLS
	return at.x >= 0 and at.y >= 0 and at.x < across and at.y < across


func _load(at: Vector2i) -> void:
	if chunks.has(at) or not _exists(at):
		return
	var chunk := StaticBody3D.new()
	chunk.position = Vector3(at.x * CHUNK - map.size / 2.0, 0, at.y * CHUNK - map.size / 2.0)
	var first := at.y * CHUNK_CELLS * map.side + at.x * CHUNK_CELLS

	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	var to_roads := PackedVector2Array()
	for z in CHUNK_CELLS + 1:
		for x in CHUNK_CELLS + 1:
			var cell := first + z * map.side + x
			points.append(Vector3(x * WorldMap.CELL, map.heights[cell], z * WorldMap.CELL))
			normals.append(map.normal_of(cell))
			colours.append(WorldColours.ground(map, cell))
			to_roads.append(Vector2(map.road_distance[cell], map.overgrown_distance[cell]))
	var corners := PackedInt32Array()
	var wet := PackedInt32Array()
	for z in CHUNK_CELLS:
		for x in CHUNK_CELLS:
			var a := z * (CHUNK_CELLS + 1) + x
			var b := a + 1
			var c := a + CHUNK_CELLS + 1
			var square := PackedInt32Array([a, b, c, b, c + 1, c]) # split as in WorldMap.height_at
			corners.append_array(square)
			if _has_fresh_water(first + z * map.side + x):
				wet.append_array(square)

	var ground := MeshInstance3D.new()
	ground.name = "Ground"
	ground.mesh = _mesh(points, normals, colours, corners, _ground, to_roads)
	chunk.add_child(ground)
	var solid := CollisionShape3D.new()
	var shape := ConcavePolygonShape3D.new()
	var faces := PackedVector3Array()
	for corner in corners:
		faces.append(points[corner])
	shape.set_faces(faces)
	solid.shape = shape
	chunk.add_child(solid)
	if not wet.is_empty():
		_add_water(chunk, first, wet)
	for bridge in map.bridges:
		if chunk_at((bridge.from + bridge.to) / 2) == at:
			_add_bridge(chunk, bridge)
	chunks[at] = chunk
	_parent.add_child(chunk)


# Lakes and rivers; the sea is one big sheet.
func _has_fresh_water(cell: int) -> bool:
	for corner: int in [cell, cell + 1, cell + map.side, cell + map.side + 1]:
		if map.biomes[corner] in [WorldMap.Biome.LAKE, WorldMap.Biome.RIVER]:
			return true
	return false


func _add_water(chunk: Node3D, first: int, corners: PackedInt32Array) -> void:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	var own_corners := PackedInt32Array()
	var number := {} # of each ground point used here, among the water's own
	for corner in corners:
		if not number.has(corner):
			number[corner] = points.size()
			var x := corner % (CHUNK_CELLS + 1)
			var z := corner / (CHUNK_CELLS + 1)
			var wettest := _wettest_near(first + z * map.side + x)
			points.append(Vector3(x * WorldMap.CELL, map.water[wettest], z * WorldMap.CELL))
			normals.append(Vector3.UP)
			colours.append(_water_colour(map.biomes[wettest]))
		own_corners.append(number[corner])
	var sheet := MeshInstance3D.new()
	sheet.name = "Water"
	sheet.mesh = _mesh(points, normals, colours, own_corners, _water)
	chunk.add_child(sheet)


# A deck from bank to bank with a rail along each side.
func _add_bridge(chunk: StaticBody3D, bridge: Bridge) -> void:
	var across := bridge.to - bridge.from
	var facing := Basis.looking_at(across)
	var middle := (bridge.from + bridge.to) / 2 - chunk.position
	var rail_out := Vector3((Bridge.WIDTH - RAIL_WIDTH) / 2, RAIL_HEIGHT / 2, 0)
	for part: Array in [
		[Vector3(Bridge.WIDTH, DECK_THICKNESS, across.length()), Vector3.DOWN * DECK_THICKNESS / 2],
		[Vector3(RAIL_WIDTH, RAIL_HEIGHT, across.length()), rail_out],
		[Vector3(RAIL_WIDTH, RAIL_HEIGHT, across.length()), rail_out * Vector3(-1, 1, 1)],
	]:
		var solid := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = part[0]
		solid.shape = shape
		solid.transform = Transform3D(facing, middle + facing * part[1])
		chunk.add_child(solid)
		var drawn := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = part[0]
		box.material = _wood
		drawn.mesh = box
		solid.add_child(drawn)


# The cell itself if it's wet. If not, the highest water beside it: the surface
# carries on into the bank, which is always higher.
func _wettest_near(cell: int) -> int:
	var wettest := cell
	if not map.is_water(cell):
		for z in range(-1, 2):
			for x in range(-1, 2):
				var near := cell + z * map.side + x
				if map.water[near] > map.water[wettest]:
					wettest = near
	return wettest


func _water_colour(biome: WorldMap.Biome) -> Color:
	return Color(WorldColours.WATER[biome], 0.8)


func _mesh(points: PackedVector3Array, normals: PackedVector3Array, colours: PackedColorArray, corners: PackedInt32Array, material: Material, uvs := PackedVector2Array()) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_INDEX] = corners
	if not uvs.is_empty():
		arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, material)
	return mesh
