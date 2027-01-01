class_name SettlementPlanner
extends RefCounted
## Decides where the player starts and where people used to live, and levels the
## ground there. A bigger place is always further from the start.

const CITIES := Vector2i(1, 2) # least and most, in a full-size world
const TOWNS := Vector2i(3, 4)
const HAMLETS := Vector2i(7, 9)
const FROM_SPAWN: Dictionary[Settlement.Size, float] = {
	Settlement.Size.HAMLET: 120.0, Settlement.Size.TOWN: 300.0, Settlement.Size.CITY: 600.0,
}
const NEAR_HAMLET := 250.0 # metres from the spawn, at most
const APART := 120.0 # metres of wilderness between two settlements' edges

# How much the ground may rise and fall there before it's levelled, in metres.
# When a place can't be found, it's looked for again on rougher ground.
const ROUGHNESS: Dictionary[Settlement.Size, float] = {
	Settlement.Size.HAMLET: 3.0, Settlement.Size.TOWN: 6.0, Settlement.Size.CITY: 9.0,
}
const ROUGHER: Array[float] = [1.0, 1.7, 3.0]
const CITY_WATERFRONT := 0.08 # of its ground may be water
const CITY_WHOLE := 0.8 # of its ground must join up, so no river cuts it in two
const TRIES := 1500
const SPAWNS := 12 # starting points tried
const SPAWNS_APART := 60.0

const RIM := 0.35 # of the radius: where the level ground runs out into the land
const SHORE_POINTS := 4 # ground this near water keeps its shape
const ABOVE_WATER := 0.4

const NAME_STARTS: Array[String] = [
	"Ash", "Bracken", "Briar", "Clover", "Elder", "Fern", "Fox", "Hazel", "Heather", "Holly",
	"Ivy", "Lark", "Linden", "Marsh", "Moss", "Nettle", "Oak", "Rose", "Rowan", "Sorrel",
	"Thistle", "Thorn", "Willow", "Yarrow",
]
const NAME_ENDS: Array[String] = [
	"bourne", "bridge", "bury", "by", "combe", "field", "ford", "ham", "hurst", "leigh",
	"mere", "stead", "ton", "wick", "worth",
]

var _map: WorldMap
var _rng := RandomNumberGenerator.new() # its own, like the generator's
var _reachable := PackedInt32Array() # land you can walk to without crossing a lake
var _from_water := PackedByteArray() # in points, SHORE_POINTS + 1 at most


static func plan(map: WorldMap) -> void:
	var planner := SettlementPlanner.new()
	planner._map = map
	planner._rng.seed = map.world_seed ^ 0x5e771e
	planner._run()


func _run() -> void:
	var share := pow(_map.size / float(WorldGenerator.DEFAULT_SIZE), 2) # of a full-size world
	var wanted: Dictionary[Settlement.Size, int] = {
		Settlement.Size.CITY: roundi(_rng.randi_range(CITIES.x, CITIES.y) * share),
		Settlement.Size.TOWN: roundi(_rng.randi_range(TOWNS.x, TOWNS.y) * share),
		Settlement.Size.HAMLET: ceili(_rng.randi_range(HAMLETS.x, HAMLETS.y) * share),
	}
	_choose_spawn(wanted[Settlement.Size.CITY] > 0)
	# The biggest first, while there's room.
	for size: Settlement.Size in [Settlement.Size.CITY, Settlement.Size.TOWN, Settlement.Size.HAMLET]:
		for i in wanted[size]:
			if _count(size) < wanted[size]:
				_place(size, INF, ROUGHER)
	_measure_from_water()
	for i in _map.settlements.size():
		_level(i)
	_finish()


# The start nearest the middle that has a hamlet close by and, in a world big
# enough, a city far off.
func _choose_spawn(needs_city: bool) -> void:
	var spawns := _map.clearings(SPAWNS, SPAWNS_APART)
	if spawns.is_empty():
		push_error("World %d has nowhere to start" % _map.world_seed)
		spawns.append(_map.side / 2 * _map.side + _map.side / 2)
	for rougher in ROUGHER:
		for spawn in spawns:
			_map.spawn_cell = spawn
			_map.settlements.clear()
			_find_reachable()
			var ready := not needs_city or _place(Settlement.Size.CITY, INF, [rougher])
			if ready and _place(Settlement.Size.HAMLET, NEAR_HAMLET, [rougher]):
				return
	if needs_city:
		push_warning("World %d has no room for both a near hamlet and a city" % _map.world_seed)
	_map.spawn_cell = spawns[0]
	_map.settlements.clear()
	_find_reachable()


func _count(size: Settlement.Size) -> int:
	return _map.settlements.filter(func(s: Settlement) -> bool: return s.size == size).size()


func _find_reachable() -> void:
	var seen := PackedByteArray()
	seen.resize(_map.biomes.size())
	seen[_map.spawn_cell] = 1
	var reached := PackedInt32Array([_map.spawn_cell])
	_reachable = PackedInt32Array()
	var next := 0
	while next < reached.size():
		var cell := reached[next]
		next += 1
		if not _map.is_water(cell):
			_reachable.append(cell)
		for near: int in [cell - 1, cell + 1, cell - _map.side, cell + _map.side]: # the edge is all sea
			if not seen[near] and _map.biomes[near] not in [WorldMap.Biome.SEA, WorldMap.Biome.LAKE]:
				seen[near] = 1
				reached.append(near)


func _place(size: Settlement.Size, within: float, roughness: Array) -> bool:
	var spawn := _map.spawn_point()
	for rougher: float in roughness:
		for attempt in TRIES:
			var cell := _reachable[_rng.randi_range(0, _reachable.size() - 1)]
			var at := _map.point_of(cell)
			var far := _distance(at, spawn)
			if far < FROM_SPAWN[size] or far > within or _is_crowded(at, Settlement.RADIUS[size]):
				continue
			if not _is_good_ground(at, size, ROUGHNESS[size] * rougher):
				continue
			var settlement := Settlement.new()
			settlement.size = size
			settlement.radius = Settlement.RADIUS[size]
			settlement.position = at
			_map.settlements.append(settlement)
			return true
	return false


func _distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _is_crowded(at: Vector3, radius: float) -> bool:
	for other in _map.settlements:
		if _distance(at, other.position) < radius + other.radius + APART:
			return true
	return false


func _is_good_ground(at: Vector3, size: Settlement.Size, roughness: float) -> bool:
	var reach := Settlement.RADIUS[size] + 2 * WorldMap.CELL
	if maxf(absf(at.x), absf(at.z)) + reach > _map.size / 2.0:
		return false
	if _is_rough_at_a_glance(at, reach - WorldMap.CELL, roughness):
		return false
	var cells := _map.cells_within(at, reach)
	var most_wet := int(cells.size() * CITY_WATERFRONT) if size == Settlement.Size.CITY else 0
	var wet := 0
	var low := INF
	var high := -INF
	for cell in cells:
		if _map.is_water(cell):
			wet += 1
			if wet > most_wet:
				return false
			continue
		low = minf(low, _map.heights[cell])
		high = maxf(high, _map.heights[cell])
		if high - low > roughness:
			return false
	return wet == 0 or _joined_up(_map.cell_at(at.x, at.z), cells) >= cells.size() * CITY_WHOLE


# A few points are enough to turn most places down, and far quicker than all.
func _is_rough_at_a_glance(at: Vector3, reach: float, roughness: float) -> bool:
	var low := INF
	var high := -INF
	for ring: float in [0.35, 0.7, 1.0]:
		for eighth in 8:
			var out := Vector2.from_angle(eighth * TAU / 8) * reach * ring
			var cell := _map.cell_at(at.x + out.x, at.z + out.y)
			if not _map.is_water(cell):
				low = minf(low, _map.heights[cell])
				high = maxf(high, _map.heights[cell])
	return high - low > roughness


# How many dry points you can reach from `middle` without leaving `cells`.
func _joined_up(middle: int, cells: PackedInt32Array) -> int:
	var open := PackedByteArray()
	open.resize(_map.biomes.size())
	for cell in cells:
		open[cell] = int(not _map.is_water(cell))
	var part := PackedInt32Array([middle])
	open[middle] = 0
	var next := 0
	while next < part.size():
		var cell := part[next]
		next += 1
		for near: int in [cell - 1, cell + 1, cell - _map.side, cell + _map.side]:
			if open[near]:
				open[near] = 0
				part.append(near)
	return part.size()


func _measure_from_water() -> void:
	_from_water.resize(_map.biomes.size())
	_from_water.fill(SHORE_POINTS + 1)
	var front := PackedInt32Array()
	for cell in _map.biomes.size():
		if _map.is_water(cell):
			_from_water[cell] = 0
			front.append(cell)
	for far in range(1, SHORE_POINTS + 1):
		var reached := PackedInt32Array()
		for cell in front:
			var x := cell % _map.side
			for near: int in [cell - 1, cell + 1, cell - _map.side, cell + _map.side]:
				if near >= 0 and near < _from_water.size() and absi(near % _map.side - x) <= 1 and _from_water[near] > far:
					_from_water[near] = far
					reached.append(near)
		front = reached


# Flattens the dry ground, blending into the land around it and down to any water.
func _level(number: int) -> void:
	var settlement := _map.settlements[number]
	var total := 0.0
	var dry := 0
	var highest_water := -INF
	var whole := settlement.radius * (1.0 + RIM)
	for cell in _map.cells_within(settlement.position, whole):
		if _map.is_water(cell):
			highest_water = maxf(highest_water, _map.water[cell])
		elif _distance(_map.point_of(cell), settlement.position) <= settlement.radius:
			_map.settled[cell] = number + 1
			total += _map.heights[cell]
			dry += 1
	var floor_height := maxf(total / dry, highest_water + ABOVE_WATER)
	for cell in _map.cells_within(settlement.position, whole):
		if _map.is_water(cell):
			continue
		var level := smoothstep(whole, settlement.radius, _distance(_map.point_of(cell), settlement.position))
		level *= smoothstep(0.0, SHORE_POINTS, _from_water[cell] - 1)
		_map.heights[cell] = lerpf(_map.heights[cell], floor_height, level)
	settlement.position.y = _map.height_at(settlement.position.x, settlement.position.z)


func _finish() -> void:
	var taken := {}
	for settlement in _map.settlements:
		while settlement.name == "" or taken.has(settlement.name):
			settlement.name = _pick(NAME_STARTS) + _pick(NAME_ENDS)
		taken[settlement.name] = true
		var far := _distance(settlement.position, _map.spawn_point())
		settlement.danger = Settlement.danger_of(settlement.size, far / (_map.size / 2.0))


func _pick(from: Array[String]) -> String:
	return from[_rng.randi_range(0, from.size() - 1)]
