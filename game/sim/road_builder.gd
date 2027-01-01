class_name RoadBuilder
extends RefCounted
## Joins the settlements with roads that go round lakes and steep hills, and
## bridges where they cross a river.

const LOOPS := 3 # roads beyond those needed to reach everywhere
const LOOP_WORTH := 1.7 # only where the way round is this many times longer
const LONE_HAMLET_OVERGROWN := 0.4 # chance, for the only road to a hamlet

# What a road costs for each point it goes over. Nothing may cost less than 1.
const ON_ROAD := 1.0 # so roads join up instead of running side by side
const ON_LAND := 2.0
const ON_SLOPE := 70.0 # times the slope squared: 1 is 45 degrees
const ON_STEEP_SLOPE := 600.0 # times its fourth power
const BY_WATER := 4.0
const ON_RIVER := 16.0
const BY_SPAWN := 60.0
const ON_LOTS := 14.0 # where buildings go, so roads come in along the streets
const SPAWN_CLEAR := 56.0 # metres

const BRIDGE_ABOVE_WATER := 0.6 # the least, at each end
const RAMP := 24.0 # metres from each end where the ground is kept gentle
const RAMP_SLOPE := 0.35
const SMOOTHING := 2 # points each way

var _map: WorldMap
var _rng := RandomNumberGenerator.new()
var _grid := AStarGrid2D.new()
var _crossings: Dictionary[Vector2i, bool] = {} # the two banks of each bridge
var _paths: Array[PackedInt32Array] = [] # the points each road goes over


static func build(map: WorldMap) -> void:
	var builder := RoadBuilder.new()
	builder._map = map
	builder._rng.seed = map.world_seed ^ 0x20ad5
	builder._run()


func _run() -> void:
	if _map.settlements.size() < 2:
		return
	_weigh_land()
	for link in _choose_links():
		_lay(link)
	for banks in _crossings:
		_shape_banks(banks)
	for banks in _crossings:
		var bridge := Bridge.new()
		bridge.from = _map.point_of(banks.x)
		bridge.to = _map.point_of(banks.y)
		_map.bridges.append(bridge)
	for i in _map.roads.size():
		_map.roads[i].points = _smooth(_paths[i])
		_mark(_map.roads[i])


func _spot(cell: int) -> Vector2i:
	return Vector2i(cell % _map.side, cell / _map.side)


func _flat(cell: int) -> Vector2:
	return Vector2(_spot(cell)) * WorldMap.CELL


func _weigh_land() -> void:
	var side := _map.side
	_grid.region = Rect2i(0, 0, side, side)
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_grid.update()
	_grid.fill_solid_region(_grid.region)
	for z in range(1, side - 1):
		for x in range(1, side - 1):
			var cell := z * side + x
			var biome := _map.biomes[cell]
			if biome == WorldMap.Biome.SEA or biome == WorldMap.Biome.LAKE:
				continue
			var cost := ON_RIVER
			if biome != WorldMap.Biome.RIVER:
				var heights := _map.heights
				var slope := Vector2(heights[cell + 1] - heights[cell - 1], heights[cell + side] - heights[cell - side]) / (2 * WorldMap.CELL)
				var steep := slope.length_squared()
				cost = ON_LAND + ON_SLOPE * steep + ON_STEEP_SLOPE * steep * steep
				if _map.is_water(cell - 1) or _map.is_water(cell + 1) or _map.is_water(cell - side) or _map.is_water(cell + side):
					cost += BY_WATER
			_grid.set_point_solid(Vector2i(x, z), false)
			_grid.set_point_weight_scale(Vector2i(x, z), cost)
	for cell in _map.settled.size():
		if _map.settled[cell] > 0 and not _grid.is_point_solid(_spot(cell)) and not _map.is_water(cell):
			_grid.set_point_weight_scale(_spot(cell), ON_ROAD if _map.road_distance[cell] < 0.5 else ON_LOTS)
	for cell in _map.cells_within(_map.spawn_point(), SPAWN_CLEAR):
		if not _grid.is_point_solid(_spot(cell)):
			_grid.set_point_weight_scale(_spot(cell), BY_SPAWN)


# The shortest set of roads that reaches everywhere, then a few that close loops.
func _choose_links() -> Array[Road]:
	var places := _map.settlements
	var links: Array[Road] = []
	var joined: Array[int] = [0]
	while joined.size() < places.size():
		var best := Road.new()
		var least := INF
		for a in joined:
			for b in places.size():
				var far := places[a].position.distance_to(places[b].position)
				if b not in joined and far < least:
					least = far
					best.from = a
					best.to = b
		links.append(best)
		joined.append(best.to)
	for road in links:
		for end: int in [road.from, road.to]:
			var ways := links.filter(func(r: Road) -> bool: return end in [r.from, r.to]).size()
			if ways == 1 and places[end].size == Settlement.Size.HAMLET and _rng.randf() < LONE_HAMLET_OVERGROWN:
				road.overgrown = true
	var spare := (links.size() - 1) / 2 # keep most roads in use
	for road in links:
		if road.overgrown:
			spare -= 1
			road.overgrown = spare >= 1
	for i in LOOPS:
		var loop := _best_loop(links)
		if loop:
			links.append(loop)
	return links


# The shortest road not there yet that saves a long way round.
func _best_loop(links: Array[Road]) -> Road:
	var places := _map.settlements
	var by_road := AStar3D.new()
	for i in places.size():
		by_road.add_point(i, places[i].position)
	for road in links:
		by_road.connect_points(road.from, road.to)
	var best: Road = null
	var least := INF
	for a in places.size():
		for b in a:
			var far := places[a].position.distance_to(places[b].position)
			var round_trip := 0.0
			var way := by_road.get_point_path(a, b)
			for i in range(1, way.size()):
				round_trip += way[i].distance_to(way[i - 1])
			if far < least and round_trip > far * LOOP_WORTH:
				least = far
				best = Road.new()
				best.from = a
				best.to = b
				best.overgrown = true
	return best


func _lay(road: Road) -> void:
	var from := _map.settlements[road.from].position
	var to := _map.settlements[road.to].position
	var path := PackedInt32Array()
	for spot in _grid.get_id_path(_spot(_map.cell_at(from.x, from.z)), _spot(_map.cell_at(to.x, to.z))):
		path.append(spot.y * _map.side + spot.x)
	if path.is_empty():
		push_error("World %d: no way from %s to %s" % [_map.world_seed, from, to])
		return
	_map.roads.append(road)
	_paths.append(path)
	var bank := path[0]
	for i in path.size():
		_grid.set_point_weight_scale(_spot(path[i]), ON_ROAD)
		if not _map.is_water(path[i]):
			if i > 0 and _map.is_water(path[i - 1]):
				_crossings[Vector2i(mini(bank, path[i]), maxi(bank, path[i]))] = true
			bank = path[i]


# Lifts both banks clear of the water and levels them across the bridge's width,
# with a gentle way up to each. Cuts away ground that would stick up through the deck.
func _shape_banks(banks: Vector2i) -> void:
	var water := WorldMap.NO_WATER # the highest beside any ground levelled for either end
	for bank: int in [banks.x, banks.y]:
		for cell in _map.cells_within(_map.point_of(bank), 3 * WorldMap.CELL):
			water = maxf(water, _map.water[cell])
	var from := maxf(_map.heights[banks.x], water + BRIDGE_ABOVE_WATER)
	var to := maxf(_map.heights[banks.y], water + BRIDGE_ABOVE_WATER)
	var a := _flat(banks.x)
	var b := _flat(banks.y)
	var middle := (_map.point_of(banks.x) + _map.point_of(banks.y)) / 2
	for cell in _map.cells_within(middle, a.distance_to(b) / 2 + RAMP):
		if _map.is_water(cell):
			continue
		var at := _flat(cell)
		var along := (at - a).dot(b - a) / (b - a).length_squared()
		var end := from if along < 0.5 else to
		var from_end := minf(at.distance_to(a), at.distance_to(b))
		var height := _map.heights[cell]
		if from_end < 1.5 * WorldMap.CELL:
			height = lerpf(from, to, clampf(along, 0.0, 1.0))
		elif along < 0.0 or along > 1.0:
			if from_end < RAMP:
				var most := (from_end - WorldMap.CELL) * RAMP_SLOPE
				height = clampf(height, end - most, end + most)
		elif at.distance_to(a.lerp(b, along)) < Bridge.WIDTH / 2 + WorldMap.CELL:
			height = minf(height, lerpf(from, to, along))
		_map.heights[cell] = maxf(height, _water_beside(cell) + WorldGenerator.BANK)


func _water_beside(cell: int) -> float:
	var highest := WorldMap.NO_WATER
	for z in range(-1, 2):
		for x in range(-1, 2):
			highest = maxf(highest, _map.water[cell + z * _map.side + x])
	return highest


# Rounds off the grid's corners on land. The banks and both ends stay put.
func _smooth(path: PackedInt32Array) -> PackedVector3Array:
	var points := PackedVector3Array()
	var from := PackedInt32Array() # the place in the path each point came from
	for i in path.size():
		if _map.is_water(path[i]):
			continue
		var reach := mini(SMOOTHING, mini(i, path.size() - 1 - i))
		for j in range(1, reach + 1):
			if _map.is_water(path[i - j]) or _map.is_water(path[i + j]):
				reach = j - 1
				break
		var total := Vector3.ZERO
		for j in range(-reach, reach + 1):
			total += _map.point_of(path[i + j])
		var point := total / (2 * reach + 1)
		if _map.is_water(_map.cell_at(point.x, point.z)):
			point = _map.point_of(path[i])
		points.append(point)
		from.append(i)
	# Between two rounded points the road can still clip the water of a bend.
	for i in range(1, points.size()):
		if from[i] == from[i - 1] + 1 and _clips_water(points[i - 1], points[i]):
			for end: int in [i - 1, i]:
				points[end] = _map.point_of(path[from[end]])
	for i in points.size():
		points[i].y = _map.height_at(points[i].x, points[i].z)
	return points


func _clips_water(a: Vector3, b: Vector3) -> bool:
	for step in 9:
		var at := a.lerp(b, step / 8.0)
		if _map.is_water(_map.cell_at(at.x, at.z)):
			return true
	return false


func _mark(road: Road) -> void:
	for i in range(1, road.points.size()):
		_map.mark_way(road.points[i - 1], road.points[i], road.overgrown)
