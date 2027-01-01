class_name ZombiePaths
extends Node3D
## The walking map zombies get round settlements by: a navigation mesh in square
## tiles, worked out from the map's data (not what's drawn) on other threads, the
## nearest first, and dropped when you leave. Open country has none.

const TILE := 32.0 # metres
const CELL := 0.1 # as in the project's navigation settings
# Baked round a tile and cut off, so neighbours meet. Not every number of cells
# works: 10 and 20 warn about lost precision.
const BORDER := 8 * CELL
const AGENT_RADIUS := 0.4
const LOAD_WITHIN := 320.0 # as far as Terrain
const UNLOAD_BEYOND := 370.0
const AT_ONCE := 2 # tiles being made at a time
const MARGIN := 4.0 # metres round a building that is covered
# Walls count as this thick at least: a thinner one can fall between two cells.
const THINNEST := 2 * CELL


## One tile being made on another thread.
class Job:
	var map: WorldMap
	var tile: Vector2i
	var buildings: Array[Building]
	var mesh: NavigationMesh
	var task := -1

	func run() -> void:
		mesh = ZombiePaths.bake(map, tile, buildings)


## Setting it drops everything made for the last one.
var map: WorldMap:
	set(value):
		map = value
		_start_over()
var regions: Dictionary[Vector2i, NavigationRegion3D] = {}

var _wanted: Dictionary[Vector2i, int] = {} # tile to its settlement's number
var _buildings: Dictionary[Vector2i, Array] = {} # those that shape each tile
var _jobs: Array[Job] = []
var _point := Vector3.ZERO # where the player was last


static func tile_of(point: Vector3) -> Vector2i:
	return Vector2i(floori(point.x / TILE), floori(point.z / TILE))


static func area_of(tile: Vector2i) -> Rect2:
	return Rect2(Vector2(tile) * TILE, Vector2.ONE * TILE)


## Whether the walking map is there at a place.
func covers(point: Vector3) -> bool:
	return regions.has(tile_of(point))


## The number of the settlement a place is in, or -1 in open country.
func settlement_at(point: Vector3) -> int:
	return _wanted.get(tile_of(point), -1)


## The tiles being made now.
func making() -> Array:
	return _jobs.map(func(job: Job) -> Vector2i: return job.tile)


## Call every physics frame with where the player is.
func load_around(point: Vector3) -> void:
	_point = point
	for tile: Vector2i in regions.keys():
		if _far(tile) > UNLOAD_BEYOND:
			_drop(tile)
	_collect(1)
	if _jobs.size() >= AT_ONCE:
		return
	var missing := _missing(LOAD_WITHIN)
	for tile in missing.slice(0, AT_ONCE - _jobs.size()):
		_start(tile)


## For tests and recordings: everything within `metres` of the player is there
## when this returns (the navigation server takes a few frames more).
func finish(metres := LOAD_WITHIN) -> void:
	for tile in _missing(metres):
		_start(tile)
	for job in _jobs:
		WorkerThreadPool.wait_for_task_completion(job.task)
		_add(job)
	_jobs.clear()


func _process(_delta: float) -> void:
	_collect(1)


func _exit_tree() -> void:
	for job in _jobs:
		WorkerThreadPool.wait_for_task_completion(job.task)
	_jobs.clear()


func _far(tile: Vector2i) -> float:
	var area := area_of(tile)
	var at := Vector2(_point.x, _point.z)
	return at.distance_to(at.clamp(area.position, area.end))


# Wanted, not made and not being made, the nearest first.
func _missing(within: float) -> Array[Vector2i]:
	var busy := making()
	var far: Dictionary[Vector2i, float] = {}
	var at := Vector2(_point.x, _point.z)
	for tile in _wanted:
		if not regions.has(tile) and not busy.has(tile) and _far(tile) <= within:
			far[tile] = at.distance_squared_to(area_of(tile).get_center())
	var missing: Array[Vector2i] = far.keys()
	missing.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return far[a] < far[b])
	return missing


func _start(tile: Vector2i) -> void:
	var job := Job.new()
	job.map = map
	job.tile = tile
	job.buildings.assign(_buildings.get(tile, []))
	job.task = WorkerThreadPool.add_task(job.run)
	_jobs.append(job)


# Takes in finished tiles, `most` at a time so no frame does much.
func _collect(most: int) -> void:
	for job: Job in _jobs.duplicate():
		if most <= 0:
			return
		if WorkerThreadPool.is_task_completed(job.task):
			WorkerThreadPool.wait_for_task_completion(job.task)
			_jobs.erase(job)
			if _add(job):
				most -= 1


func _add(job: Job) -> bool:
	if job.map != map or regions.has(job.tile):
		return false
	var region := NavigationRegion3D.new()
	region.navigation_mesh = job.mesh
	regions[job.tile] = region
	add_child(region)
	return true


func _drop(tile: Vector2i) -> void:
	var region := regions[tile]
	regions.erase(tile)
	remove_child(region)
	region.queue_free()


func _start_over() -> void:
	for tile: Vector2i in regions.keys():
		_drop(tile)
	_wanted.clear()
	_buildings.clear()
	if map == null:
		return
	# Read these in here: the other threads mustn't be the first to.
	BuildingTemplate.all()
	Furniture.kinds()
	for number in map.settlements.size():
		var settlement := map.settlements[number]
		var middle := Vector2(settlement.position.x, settlement.position.z)
		var around := Rect2(middle, Vector2.ZERO).grow(settlement.radius)
		for tile in _tiles(around):
			var area := area_of(tile)
			if middle.distance_to(middle.clamp(area.position, area.end)) <= settlement.radius:
				_wanted[tile] = number
	for building in map.buildings:
		for tile in _tiles(building.footprint().grow(MARGIN)):
			_wanted[tile] = building.settlement
		for tile in _tiles(building.footprint().grow(MARGIN / 2 + BORDER)):
			if not _buildings.has(tile):
				_buildings[tile] = []
			_buildings[tile].append(building)


static func _tiles(area: Rect2) -> Array[Vector2i]:
	var tiles: Array[Vector2i] = []
	for z in range(floori(area.position.y / TILE), floori(area.end.y / TILE) + 1):
		for x in range(floori(area.position.x / TILE), floori(area.end.x / TILE) + 1):
			tiles.append(Vector2i(x, z))
	return tiles


## The walking map of one tile. Safe on any thread: it only reads plain data.
static func bake(map: WorldMap, tile: Vector2i, buildings: Array[Building]) -> NavigationMesh:
	var mesh := NavigationMesh.new()
	mesh.cell_size = CELL
	mesh.cell_height = CELL / 2
	mesh.agent_radius = AGENT_RADIUS
	mesh.agent_height = 1.8
	mesh.agent_max_climb = 0.2
	mesh.agent_max_slope = 60.0
	mesh.border_size = BORDER
	# Rough heights: half the polygons and the baking time, and far fewer slivers
	# for the navigation server to complain about.
	mesh.detail_sample_max_error = 8.0
	var area := area_of(tile).grow(BORDER)
	mesh.filter_baking_aabb = AABB(Vector3(area.position.x, -50, area.position.y), Vector3(area.size.x, 200, area.size.y))
	var source := NavigationMeshSourceGeometryData3D.new()
	_add_ground(source, map, area)
	for building in buildings:
		_add_building(source, building)
	for bridge in map.bridges:
		_add_bridge(source, bridge, area)
	NavigationServer3D.bake_from_source_geometry_data(mesh, source)
	return mesh


# Split into triangles as in WorldMap.height_at.
static func _add_ground(source: NavigationMeshSourceGeometryData3D, map: WorldMap, area: Rect2) -> void:
	var half := map.size / 2.0
	var from := Vector2i(((area.position + Vector2.ONE * half) / WorldMap.CELL).floor()).maxi(0)
	var to := Vector2i(((area.end + Vector2.ONE * half) / WorldMap.CELL).ceil()).mini(map.side - 1)
	var faces := PackedVector3Array()
	for z in range(from.y, to.y):
		for x in range(from.x, to.x):
			var cell := z * map.side + x
			var a := map.point_of(cell)
			var b := map.point_of(cell + 1)
			var c := map.point_of(cell + map.side)
			var d := map.point_of(cell + map.side + 1)
			faces.append_array([a, b, c, b, d, c])
	source.add_faces(faces, Transform3D.IDENTITY)


# Floor, ramps, and what can't be walked through: walls and furniture. No roofs or
# furniture tops, so nothing up there to stray onto.
static func _add_building(source: NavigationMeshSourceGeometryData3D, building: Building) -> void:
	var plan := building.plan()
	var place := building.transform()
	var half := plan.extent() / 2 + Vector2.ONE * plan.thickness / 2
	var faces := PackedVector3Array()
	_add_quad(faces, Vector3(-half.x, 0, -half.y), Vector3(half.x, 0, -half.y), Vector3(half.x, 0, half.y), Vector3(-half.x, 0, half.y))
	var blocked: Array[Rect2] = []
	for wall in plan.walls:
		var start := plan.corner(wall.at)
		var gap := 0.0
		if wall.opening == BuildingTemplate.Opening.DOOR:
			gap = BuildingTemplate.DOOR_WIDTH
		elif wall.opening == BuildingTemplate.Opening.GATE:
			gap = BuildingTemplate.GATE_WIDTH
		var thick := maxf(plan.thickness_of(wall), THINNEST)
		var axis := 0 if wall.along_x else 1
		var next := wall.at + (Vector2i(1, 0) if wall.along_x else Vector2i(0, 1))
		# Over the posts at both corners, as BuildingMesh draws them.
		var first := plan.post_half(wall.at)[axis]
		var last := plan.post_half(next)[axis]
		var ends := Vector2(-first, BuildingTemplate.TILE + last)
		var pieces: Array[Vector2] = [ends] # from and to, along the wall
		if gap > 0.0:
			var side := (BuildingTemplate.TILE - gap) / 2
			pieces = [Vector2(ends.x, maxf(side, first)), Vector2(minf(side + gap, BuildingTemplate.TILE - last), ends.y)]
		for piece in pieces:
			if wall.along_x:
				blocked.append(Rect2(start.x + piece.x, start.y - thick / 2, piece.y - piece.x, thick))
			else:
				blocked.append(Rect2(start.x - thick / 2, start.y + piece.x, thick, piece.y - piece.x))
		if gap > 0.0 and wall.outside:
			_add_ramp(faces, wall, start, gap, plan.thickness)
	source.add_faces(faces, place)
	for room in building.rooms:
		for item in room.furniture:
			blocked.append(item.footprint())
	for rect in blocked:
		var corners := PackedVector3Array()
		for corner: Vector2 in [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]:
			corners.append(place * Vector3(corner.x, 0, corner.y))
		source.add_projected_obstruction(corners, building.position.y - 1.0, 4.0, false)


# Out and down from a doorway, as BuildingMesh makes them.
static func _add_ramp(faces: PackedVector3Array, wall: BuildingTemplate.Wall, start: Vector2, gap: float, thick: float) -> void:
	var outward := -1.0 if (start.y if wall.along_x else start.x) < 0 else 1.0
	var face := outward * thick / 2
	var foot := face + outward * BuildingMesh.RAMP.x
	var from := (BuildingTemplate.TILE - gap) / 2
	var at := func(far: float, out: float, y: float) -> Vector3:
		return Vector3(start.x + far, y, start.y + out) if wall.along_x else Vector3(start.x + out, y, start.y + far)
	_add_quad(faces, at.call(from, face, 0.0), at.call(from + gap, face, 0.0),
		at.call(from + gap, foot, -BuildingMesh.RAMP.y), at.call(from, foot, -BuildingMesh.RAMP.y))


# Four corners in order round the edge, facing up whichever way they go round.
static func _add_quad(faces: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for triangle: Array in [[a, b, c], [a, c, d]]:
		var up: float = (triangle[0] - triangle[2]).cross(triangle[0] - triangle[1]).y
		faces.append_array([triangle[0], triangle[1 if up > 0 else 2], triangle[2 if up > 0 else 1]])


static func _add_bridge(source: NavigationMeshSourceGeometryData3D, bridge: Bridge, area: Rect2) -> void:
	var across := bridge.to - bridge.from
	var middle := (bridge.from + bridge.to) / 2
	if not area.grow(across.length() / 2 + Bridge.WIDTH).has_point(Vector2(middle.x, middle.z)):
		return
	var side := across.cross(Vector3.UP).normalized() * Bridge.WIDTH / 2
	var faces := PackedVector3Array()
	_add_quad(faces, bridge.from - side, bridge.from + side, bridge.to + side, bridge.to - side)
	source.add_faces(faces, Transform3D.IDENTITY)
	var rail := side.normalized() * Terrain.RAIL_WIDTH
	for edge: Vector3 in [side, -side + rail]:
		source.add_projected_obstruction(PackedVector3Array([
			bridge.from + edge - rail, bridge.from + edge, bridge.to + edge, bridge.to + edge - rail,
		]), minf(bridge.from.y, bridge.to.y) - 0.1, absf(across.y) + 1.0, false)
