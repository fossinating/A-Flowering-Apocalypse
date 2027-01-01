class_name WorldGenerator
extends RefCounted
## Makes the wilderness from a seed: an island with hills, lakes and rivers, and
## a biome everywhere. The same seed always gives the same WorldMap.
##
## Rain decides where the water goes: every point drains to the sea by the lowest
## way out (hollows fill up into lakes first), and where enough of it gathers
## there's a river. So rivers always run downhill.
##
## SettlementPlanner, StreetPlanner, RoadBuilder and BuildingPlacer then add what
## people left behind.

const DEFAULT_SIZE := 2048 # metres

# The island. "Inland" is 0 at the shore and grows to about 0.6 in the middle.
const INLAND := 0.62
const COAST_WOBBLE := 0.36 # keep INLAND + this under 1, so the edge is sea
const LOWLAND_HEIGHT := 22.0 # metres for each 1 of inland
const BUMPS := 1.6
const HILL_HEIGHT := 36.0
const HILLS_FROM := 0.12 # of the hill noise, -1 to 1
const HILLS_FULL := 0.62

const LAKES := 7 # hollows dug; a few may drain away
const LAKE_RADIUS := Vector2(35, 85) # least and most, in metres
const LAKE_DIG := 5.0
const LAKE_MIN_POINTS := 60 # smaller hollows are filled in
const LAKE_MIN_DEPTH := 0.9

const WATER_BELOW_LAND := 0.4 # how far the surface is under the bank
const MAX_DEPTH := 1.2 # shallow enough to wade
const RIVER_FROM := 4500 # points of land draining through it
const WIDE_RIVER_FROM := 16000
const BANK := 0.25 # metres above the water, at least

const BEACH_POINTS := 5 # how far from the sea
const BEACH_MAX_HEIGHT := 2.2
const HILLS_BIOME_FROM := 9.0 # metres of hill
const FARMLAND_FROM := 0.12
const FARMLAND_MAX_HILL := 3.0

# Heights are rounded to 1 / this of a metre while water finds its way, so that
# the drainage can sort them exactly.
const _STEPS := 100.0

var _map: WorldMap
var _side: int
var _count: int
var _inland := PackedFloat32Array()
var _hills := PackedFloat32Array() # metres of hill on top of the lowland
var _level := PackedFloat32Array() # the land with every hollow filled to its brim
var _order := PackedInt32Array() # every point, each one after what it drains to
var _around: Array[int] = []
# Its own randomness, so making a world never disturbs the simulation's.
var _rng := RandomNumberGenerator.new()


static func generate(world_seed: int, size := DEFAULT_SIZE) -> WorldMap:
	var generator := WorldGenerator.new()
	generator._run(world_seed, size)
	return generator._map


func _run(world_seed: int, size: int) -> void:
	_map = WorldMap.new(world_seed, size)
	_side = _map.side
	_count = _side * _side
	_around = [-_side, -1, 1, _side, -_side - 1, -_side + 1, _side - 1, _side + 1]
	_rng.seed = world_seed
	_shape_land()
	_dig_lakes()
	_round_heights()
	_drain()
	_fill_lakes()
	_run_rivers()
	_raise_banks()
	_choose_biomes()
	SettlementPlanner.plan(_map)
	StreetPlanner.plan(_map)
	RoadBuilder.build(_map)
	BuildingPlacer.place(_map)


func _noise(metres: float, octaves: int) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.seed = _rng.randi() & 0x7fffffff
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = WorldMap.CELL / metres
	noise.fractal_octaves = octaves
	return noise


func _shape_land() -> void:
	var coast := _noise(700, 4)
	var bumps := _noise(130, 3)
	var hills := _noise(520, 3)
	_inland.resize(_count)
	_hills.resize(_count)
	var half := (_side - 1) / 2.0
	for z in _side:
		var nz := z / half - 1.0
		for x in _side:
			var nx := x / half - 1.0
			var cell := z * _side + x
			var edge := 1.0 - (1.0 - nx * nx) * (1.0 - nz * nz) # 1 at the edge
			var inland := INLAND - edge + COAST_WOBBLE * coast.get_noise_2d(x, z)
			_inland[cell] = inland
			if inland <= 0.0:
				_map.heights[cell] = maxf(inland * LOWLAND_HEIGHT, -MAX_DEPTH)
				continue
			var hill := smoothstep(HILLS_FROM, HILLS_FULL, hills.get_noise_2d(x, z))
			hill *= smoothstep(0.03, 0.3, inland) * HILL_HEIGHT
			_hills[cell] = hill
			var bump := (bumps.get_noise_2d(x, z) + 0.3) * BUMPS * minf(inland * 8.0, 1.0)
			_map.heights[cell] = maxf(inland * LOWLAND_HEIGHT + bump, 0.05) + hill


func _dig_lakes() -> void:
	var wobble := _noise(60, 2)
	var dug: Array[Vector3] = [] # x, z and radius, in points
	for attempt in 400:
		if dug.size() == LAKES:
			break
		var x := _rng.randi_range(0, _side - 1)
		var z := _rng.randi_range(0, _side - 1)
		var radius := _rng.randf_range(LAKE_RADIUS.x, LAKE_RADIUS.y) / WorldMap.CELL
		var cell := z * _side + x
		if _inland[cell] < 0.15 or _hills[cell] > FARMLAND_MAX_HILL:
			continue
		var crowded := false
		for other in dug:
			crowded = crowded or Vector2(x - other.x, z - other.y).length() < (radius + other.z) * 1.6
		if crowded:
			continue
		dug.append(Vector3(x, z, radius))
		var reach := ceili(radius * 1.4)
		for dz in range(maxi(-reach, -z), mini(reach, _side - 1 - z) + 1):
			for dx in range(maxi(-reach, -x), mini(reach, _side - 1 - x) + 1):
				var far := Vector2(dx, dz).length() / radius + wobble.get_noise_2d(x + dx, z + dz) * 0.35
				_map.heights[cell + dz * _side + dx] -= LAKE_DIG * smoothstep(1.0, 0.45, far)


func _round_heights() -> void:
	for cell in _count:
		_map.heights[cell] = roundi(_map.heights[cell] * _STEPS) / _STEPS


# Spreads inland from the edge, always from the lowest point reached so far, so
# each point is reached by its lowest way out. There's a bucket for each height,
# which is much quicker here than a heap.
func _drain() -> void:
	var heights := _map.heights
	var downstream := _map.downstream
	var top := 0.0
	for height in heights:
		top = maxf(top, height)
	var buckets: Array[PackedInt32Array] = []
	buckets.resize(roundi(top * _STEPS) + 1)
	_level.resize(_count)
	_level.fill(-1.0) # not reached
	for i in _side:
		for cell: int in [i, _count - 1 - i, i * _side, i * _side + _side - 1]:
			if _level[cell] < 0.0:
				_level[cell] = 0.0
				buckets[0].append(cell)

	_order.resize(_count)
	var done := 0
	for b in buckets.size():
		var next := 0
		while next < buckets[b].size(): # it grows while we're in it
			var cell := buckets[b][next]
			next += 1
			_order[done] = cell
			done += 1
			var level := _level[cell]
			var x := cell % _side
			var inside := x > 0 and x < _side - 1 and cell >= _side and cell < _count - _side
			for step in _around:
				var near := cell + step
				if not inside and (near < 0 or near >= _count or absi(near % _side - x) > 1):
					continue
				if _level[near] >= 0.0:
					continue
				var height := maxf(heights[near], level)
				_level[near] = height
				downstream[near] = cell
				buckets[roundi(height * _STEPS)].append(near)
		buckets[b] = PackedInt32Array()
	for cell in _count:
		if _level[cell] == 0.0:
			downstream[cell] = -1
	_map.downstream = downstream


# Hollows big and deep enough become lakes; the rest are levelled.
func _fill_lakes() -> void:
	var heights := _map.heights
	var seen := PackedByteArray()
	seen.resize(_count)
	for start in _count:
		if _level[start] == 0.0:
			_map.water[start] = 0.0
			_map.biomes[start] = WorldMap.Biome.SEA
			heights[start] = maxf(heights[start], -MAX_DEPTH)
			continue
		if seen[start] or _level[start] <= heights[start]:
			continue
		var level := _level[start]
		var hollow := PackedInt32Array([start])
		seen[start] = 1
		var deepest := 0.0
		var next := 0
		while next < hollow.size():
			var cell := hollow[next]
			next += 1
			deepest = maxf(deepest, level - heights[cell])
			for step in _around: # never at the edge: that's sea
				var near := cell + step
				if not seen[near] and _level[near] == level and heights[near] < level:
					seen[near] = 1
					hollow.append(near)
		var is_lake := hollow.size() >= LAKE_MIN_POINTS and deepest >= LAKE_MIN_DEPTH
		var surface := maxf(level - WATER_BELOW_LAND, 0.0)
		for cell in hollow:
			if not is_lake:
				heights[cell] = level
			elif heights[cell] < surface:
				heights[cell] = maxf(heights[cell], surface - MAX_DEPTH)
				_map.water[cell] = surface
				_map.biomes[cell] = WorldMap.Biome.LAKE
	_map.heights = heights


func _run_rivers() -> void:
	var flow := PackedInt32Array()
	flow.resize(_count)
	flow.fill(1)
	for i in range(_count - 1, -1, -1):
		var cell := _order[i]
		if _map.downstream[cell] >= 0:
			flow[_map.downstream[cell]] += flow[cell]
	# The middle of each river first, so that widening one never lifts another.
	for cell in _order:
		if flow[cell] >= RIVER_FROM and not _map.is_water(cell):
			_map.rivers.append(cell)
			_wet(cell, maxf(_level[cell] - WATER_BELOW_LAND, 0.0), flow[cell])
	# Two points wide at least, so a river that runs diagonally has no gaps.
	for cell in _map.rivers:
		var wide := flow[cell] >= WIDE_RIVER_FROM
		for step: int in (_around if wide else [1, _side, _side + 1]):
			if not _map.is_water(cell + step):
				_wet(cell + step, _map.water[cell], flow[cell])


func _wet(cell: int, surface: float, flow: int) -> void:
	var depth := clampf(remap(flow, RIVER_FROM, WIDE_RIVER_FROM, 0.5, 1.0), 0.5, 1.0)
	_map.water[cell] = surface
	_map.heights[cell] = clampf(_map.heights[cell], surface - MAX_DEPTH, surface - depth)
	_map.biomes[cell] = WorldMap.Biome.RIVER


func _raise_banks() -> void:
	for cell in range(_side, _count - _side):
		if not _map.is_water(cell) or _map.biomes[cell] == WorldMap.Biome.SEA:
			continue
		for step in _around:
			var near := cell + step
			if not _map.is_water(near):
				_map.heights[near] = maxf(_map.heights[near], _map.water[cell] + BANK)


func _choose_biomes() -> void:
	var damp := _noise(420, 3)
	var farmed := _noise(380, 2)
	var by_the_sea := _near_the_sea()
	for cell in _count:
		if _map.is_water(cell):
			continue
		var x := cell % _side
		var z := cell / _side
		var biome := WorldMap.Biome.MEADOW
		if by_the_sea[cell] and _map.heights[cell] < BEACH_MAX_HEIGHT:
			biome = WorldMap.Biome.BEACH
		elif _hills[cell] > HILLS_BIOME_FROM:
			biome = WorldMap.Biome.HILLS
		elif _hills[cell] < FARMLAND_MAX_HILL and farmed.get_noise_2d(x, z) > FARMLAND_FROM:
			biome = WorldMap.Biome.FARMLAND
		elif damp.get_noise_2d(x, z) > 0.0:
			biome = WorldMap.Biome.FOREST
		_map.biomes[cell] = biome


func _near_the_sea() -> PackedByteArray:
	var near_sea := PackedByteArray()
	near_sea.resize(_count)
	var front := PackedInt32Array()
	for cell in _count:
		if _level[cell] == 0.0:
			near_sea[cell] = 1
			front.append(cell)
	for i in BEACH_POINTS:
		var reached := PackedInt32Array()
		for cell in front:
			var x := cell % _side
			for step in _around:
				var near := cell + step
				if near >= 0 and near < _count and not near_sea[near] and absi(near % _side - x) <= 1:
					near_sea[near] = 1
					reached.append(near)
		front = reached
	return near_sea
