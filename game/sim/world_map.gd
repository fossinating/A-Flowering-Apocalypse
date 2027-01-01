class_name WorldMap
extends RefCounted
## The world as plain data: a grid of points with the ground's height, the water's
## surface and the biome at each, and the settlements, streets, buildings and roads
## on it.
## WorldGenerator fills it in from a seed.
## The middle of the world is (0, 0), and the sea is at height 0.

enum Biome { SEA, BEACH, LAKE, RIVER, MEADOW, FOREST, FARMLAND, HILLS }

const CELL := 4.0 # metres between points
const NO_WATER := -1000.0
const WATERY: Array[Biome] = [Biome.SEA, Biome.LAKE, Biome.RIVER]
const ROAD_FAR := 20.0 # as far as the distance to a road is worked out
const ROAD_HALF_WIDTH := 3.0
const SPAWN_CLEARING := 3 # points around the spawn that must be dry and level
const SPAWN_MAX_RISE := 1.5 # metres, over that distance
const EDGE := 12.0 # metres of sea nobody can walk into

var world_seed: int
var size: int # metres from edge to edge
var side: int # points from edge to edge
var heights := PackedFloat32Array() # the ground, also under water
var water := PackedFloat32Array() # the surface, or NO_WATER
var biomes := PackedByteArray()
## Where water at each point runs next, or -1 where it has reached the sea.
var downstream := PackedInt32Array()
## The points down the middle of every river.
var rivers := PackedInt32Array()
## Where the player starts.
var spawn_cell := -1
var settlements: Array[Settlement] = []
var roads: Array[Road] = []
var bridges: Array[Bridge] = []
## Metres from each point to the middle of the nearest kept road and the nearest
## overgrown one, ROAD_FAR at most.
var road_distance := PackedFloat32Array()
var overgrown_distance := PackedFloat32Array()
## Which settlement each point is the ground of: its number + 1, or 0 for none.
var settled := PackedByteArray()
var streets: Array[Street] = []
var buildings: Array[Building] = []
## Which part of a city each point is in: a District.Kind.
var districts := PackedByteArray()


func _init(p_seed: int, p_size: int) -> void:
	world_seed = p_seed
	size = p_size
	side = roundi(size / CELL) + 1
	heights.resize(side * side)
	water.resize(side * side)
	water.fill(NO_WATER)
	biomes.resize(side * side)
	downstream.resize(side * side)
	downstream.fill(-1)
	road_distance.resize(side * side)
	road_distance.fill(ROAD_FAR)
	overgrown_distance.resize(side * side)
	overgrown_distance.fill(ROAD_FAR)
	settled.resize(side * side)
	districts.resize(side * side)


func is_water(cell: int) -> bool:
	return water[cell] != NO_WATER


## A grid point's place in the world, on the ground.
func point_of(cell: int) -> Vector3:
	return Vector3((cell % side) * CELL - size / 2.0, heights[cell], (cell / side) * CELL - size / 2.0)


## Which way the ground faces at a grid point.
func normal_of(cell: int) -> Vector3:
	var x := cell % side
	var z := cell / side
	var west := heights[cell - 1 if x > 0 else cell]
	var east := heights[cell + 1 if x < side - 1 else cell]
	var north := heights[cell - side if z > 0 else cell]
	var south := heights[cell + side if z < side - 1 else cell]
	return Vector3(west - east, 2.0 * CELL, north - south).normalized()


## The ground's height anywhere. Each grid square is two triangles, split the way
## Terrain draws them, so this is exactly what you stand on.
func height_at(x: float, z: float) -> float:
	var gx := clampf((x + size / 2.0) / CELL, 0.0, side - 1.0)
	var gz := clampf((z + size / 2.0) / CELL, 0.0, side - 1.0)
	var ix := mini(int(gx), side - 2)
	var iz := mini(int(gz), side - 2)
	var fx := gx - ix
	var fz := gz - iz
	var cell := iz * side + ix
	var across := heights[cell + 1]
	var down := heights[cell + side]
	if fx + fz <= 1.0:
		var near := heights[cell]
		return near + (across - near) * fx + (down - near) * fz
	var far := heights[cell + side + 1]
	return far + (down - far) * (1.0 - fx) + (across - far) * (1.0 - fz)


## The point on the land here, or the nearest one inside the world's edge.
func on_ground(point: Vector3) -> Vector3:
	var last := size / 2.0 - EDGE - 1.0
	var x := clampf(point.x, -last, last)
	var z := clampf(point.z, -last, last)
	return Vector3(x, height_at(x, z), z)


## Where something put here stands: on the floor in a building, which is above
## the ground under it, and on the land anywhere else. Looks through every
## building, so not for every frame.
func standing_at(point: Vector3) -> Vector3:
	var at := on_ground(point)
	var building := building_at(at)
	if building:
		at.y = building.position.y
	return at


## The nearest grid point.
func cell_at(x: float, z: float) -> int:
	var ix := clampi(roundi((x + size / 2.0) / CELL), 0, side - 1)
	var iz := clampi(roundi((z + size / 2.0) / CELL), 0, side - 1)
	return iz * side + ix


func biome_at(x: float, z: float) -> Biome:
	return biomes[cell_at(x, z)] as Biome


## Every grid point no further than `radius` from a place, height aside.
func cells_within(place: Vector3, radius: float) -> PackedInt32Array:
	var cells := PackedInt32Array()
	var gx := (place.x + size / 2.0) / CELL
	var gz := (place.z + size / 2.0) / CELL
	var reach := radius / CELL
	for z in range(maxi(ceili(gz - reach), 0), mini(floori(gz + reach), side - 1) + 1):
		for x in range(maxi(ceili(gx - reach), 0), mini(floori(gx + reach), side - 1) + 1):
			if Vector2(x - gx, z - gz).length_squared() <= reach * reach:
				cells.append(z * side + x)
	return cells


## The settlement a grid point is the ground of, or null.
func settlement_of(cell: int) -> Settlement:
	return settlements[settled[cell] - 1] if settled[cell] > 0 else null


## By its middle. Null where there are none.
func nearest_settlement(place: Vector3) -> Settlement:
	var nearest: Settlement = null
	var least := INF
	for settlement in settlements:
		var far := Vector2(settlement.position.x - place.x, settlement.position.z - place.z).length()
		if far < least:
			least = far
			nearest = settlement
	return nearest


func district_at(place: Vector3) -> District.Kind:
	return districts[cell_at(place.x, place.z)] as District.Kind


## The building a place is in, height aside, or null.
func building_at(place: Vector3) -> Building:
	for building in buildings:
		if building.footprint().has_point(Vector2(place.x, place.z)):
			return building
	return null


## Works out how far the ground around a stretch of road or street is from it.
func mark_way(from: Vector3, to: Vector3, overgrown := false) -> void:
	var a := Vector2(from.x, from.z)
	var b := Vector2(to.x, to.z)
	for cell in cells_within((from + to) / 2, a.distance_to(b) / 2 + 3 * CELL):
		if is_water(cell):
			continue
		var at := point_of(cell)
		var here := Vector2(at.x, at.z)
		var far := here.distance_to(Geometry2D.get_closest_point_to_segment(here, a, b))
		if overgrown:
			overgrown_distance[cell] = minf(overgrown_distance[cell], far)
		else:
			road_distance[cell] = minf(road_distance[cell], far)


func spawn_point() -> Vector3:
	return point_of(spawn_cell)


## Dry, level places to start, nearest the middle first, at least `apart` metres
## from each other.
func clearings(most: int, apart: float) -> PackedInt32Array:
	var found := PackedInt32Array()
	var middle := side / 2
	for ring in middle - SPAWN_CLEARING:
		for z in range(-ring, ring + 1):
			for x in range(-ring, ring + 1):
				if maxi(absi(x), absi(z)) != ring:
					continue
				var cell := (middle + z) * side + middle + x
				var crowded := false
				for other in found:
					crowded = crowded or point_of(other).distance_to(point_of(cell)) < apart
				if not crowded and _is_clearing(cell):
					found.append(cell)
					if found.size() == most:
						return found
	return found


func _is_clearing(cell: int) -> bool:
	for z in range(-SPAWN_CLEARING, SPAWN_CLEARING + 1):
		for x in range(-SPAWN_CLEARING, SPAWN_CLEARING + 1):
			var near := cell + z * side + x
			if is_water(near) or absf(heights[near] - heights[cell]) > SPAWN_MAX_RISE:
				return false
	return true


## The same for two worlds only if they are identical.
func fingerprint() -> String:
	var built := [spawn_cell]
	for thing: RefCounted in settlements + roads + bridges + streets + buildings:
		built.append(thing.to_array())
	var hashing := HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	for bytes: PackedByteArray in [heights.to_byte_array(), water.to_byte_array(), biomes, districts, var_to_bytes(built)]:
		hashing.update(bytes)
	return hashing.finish().hex_encode()
