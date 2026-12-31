class_name WorldMap
extends RefCounted
## The wilderness as plain data: a grid of points with the ground's height, the
## water's surface and the biome at each. WorldGenerator fills it in from a seed.
## The middle of the world is (0, 0), and the sea is at height 0.

enum Biome { SEA, BEACH, LAKE, RIVER, MEADOW, FOREST, FARMLAND, HILLS }

const CELL := 4.0 # metres between points
const NO_WATER := -1000.0
const WATERY: Array[Biome] = [Biome.SEA, Biome.LAKE, Biome.RIVER]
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


func biome_at(x: float, z: float) -> Biome:
	var ix := clampi(roundi((x + size / 2.0) / CELL), 0, side - 1)
	var iz := clampi(roundi((z + size / 2.0) / CELL), 0, side - 1)
	return biomes[iz * side + ix] as Biome


## Dry, level ground as near the middle as there is.
func spawn_point() -> Vector3:
	var middle := side / 2
	for ring in middle - SPAWN_CLEARING:
		for z in range(-ring, ring + 1):
			for x in range(-ring, ring + 1):
				if maxi(absi(x), absi(z)) == ring:
					var cell := (middle + z) * side + middle + x
					if _is_clearing(cell):
						return point_of(cell)
	push_error("World %d has nowhere to start" % world_seed)
	return point_of(middle * side + middle)


func _is_clearing(cell: int) -> bool:
	for z in range(-SPAWN_CLEARING, SPAWN_CLEARING + 1):
		for x in range(-SPAWN_CLEARING, SPAWN_CLEARING + 1):
			var near := cell + z * side + x
			if is_water(near) or absf(heights[near] - heights[cell]) > SPAWN_MAX_RISE:
				return false
	return true


## The same for two worlds only if they are identical.
func fingerprint() -> String:
	var hashing := HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	for bytes: PackedByteArray in [heights.to_byte_array(), water.to_byte_array(), biomes]:
		hashing.update(bytes)
	return hashing.finish().hex_encode()
