extends GutTest
# The wilderness made from a seed: the same every time, finite, and walkable.

const SEEDS: Array[int] = [1, 2, 3, 4, 5]
const LAND: Array[WorldMap.Biome] = [
	WorldMap.Biome.BEACH, WorldMap.Biome.MEADOW, WorldMap.Biome.FOREST,
	WorldMap.Biome.FARMLAND, WorldMap.Biome.HILLS,
]
# The fingerprint of world 1. A change here means every seed now gives another
# world, which moves the land under existing saves: raise SaveFile.VERSION with it.
const WORLD_1 := "1de98d3e54c95ce003ee087390f95334e35020df701caa891911ab7fa4d8a9c6"

var worlds: Array[WorldMap] = []


func before_all() -> void:
	for world_seed in SEEDS:
		worlds.append(WorldGenerator.generate(world_seed))


func _share(world: WorldMap, biome: WorldMap.Biome) -> float:
	return world.biomes.count(biome) / float(world.biomes.size())


func test_the_same_seed_gives_the_same_world() -> void:
	seed(99) # the engine's own randomness must not matter
	randf()
	var again := WorldGenerator.generate(SEEDS[0])
	assert_true(again.heights == worlds[0].heights, "ground")
	assert_true(again.water == worlds[0].water, "water")
	assert_true(again.biomes == worlds[0].biomes, "biomes")
	assert_true(again.rivers == worlds[0].rivers, "rivers")
	assert_eq(again.spawn_point(), worlds[0].spawn_point())
	assert_eq(again.fingerprint(), worlds[0].fingerprint())


func test_the_generator_still_makes_the_world_it_used_to() -> void:
	assert_eq(worlds[0].fingerprint(), WORLD_1)


func test_different_seeds_give_different_worlds() -> void:
	var seen := {}
	for world in worlds:
		seen[world.fingerprint()] = true
	assert_eq(seen.size(), SEEDS.size())
	var same := 0
	for i in worlds[0].biomes.size():
		same += int(worlds[0].biomes[i] == worlds[1].biomes[i])
	assert_lt(same / float(worlds[0].biomes.size()), 0.7, "not just a detail")


# Seeds that differ only above the 32nd bit are still different worlds.
func test_the_whole_seed_counts() -> void:
	var a := WorldGenerator.generate(7, 512)
	var b := WorldGenerator.generate(7 + (1 << 40), 512)
	assert_ne(a.fingerprint(), b.fingerprint())


func test_the_fingerprint_covers_ground_water_and_biomes() -> void:
	var world := WorldGenerator.generate(7, 512)
	var whole := world.fingerprint()
	world.heights[5] += 0.01
	assert_ne(world.fingerprint(), whole, "ground")
	world = WorldGenerator.generate(7, 512)
	world.water[5] += 0.01
	assert_ne(world.fingerprint(), whole, "water")
	world = WorldGenerator.generate(7, 512)
	world.biomes[5] = WorldMap.Biome.HILLS
	assert_ne(world.fingerprint(), whole, "biomes")


func test_it_is_two_kilometres_across_and_the_edge_is_sea() -> void:
	for world in worlds:
		assert_eq(world.size, 2048)
		var last := world.side - 1
		var dry := 0
		for i in world.side:
			for cell: int in [i, last * world.side + i, i * world.side, i * world.side + last]:
				dry += int(world.biomes[cell] != WorldMap.Biome.SEA)
		assert_eq(dry, 0, "world %d" % world.world_seed)


func test_every_world_has_every_biome() -> void:
	for world in worlds:
		var line := "world %d:" % world.world_seed
		for biome: String in WorldMap.Biome:
			var share := _share(world, WorldMap.Biome[biome])
			line += " %s %.1f%%" % [biome.to_lower(), share * 100]
			var least := 0.03 if biome in ["MEADOW", "FOREST", "FARMLAND", "HILLS"] else 0.002
			assert_gt(share, least, "world %d has %s" % [world.world_seed, biome])
		gut.p(line)


func test_most_of_the_world_is_land() -> void:
	for world in worlds:
		var land := 0.0
		for biome in LAND:
			land += _share(world, biome)
		assert_between(land, 0.45, 0.8, "world %d" % world.world_seed)


func test_beaches_are_by_the_sea() -> void:
	for world in worlds:
		var inland := 0
		for cell in world.biomes.size():
			if world.biomes[cell] != WorldMap.Biome.BEACH:
				continue
			var at := world.point_of(cell)
			var by_sea := false
			for i in 16: # within 30 m, looking 16 ways
				for far: float in [8.0, 16.0, 24.0, 30.0]:
					var to := Vector2.RIGHT.rotated(TAU * i / 16) * far
					by_sea = by_sea or world.biome_at(at.x + to.x, at.z + to.y) == WorldMap.Biome.SEA
			inland += int(not by_sea)
		assert_eq(inland, 0, "world %d" % world.world_seed)


func test_rivers_never_run_uphill_and_end_in_a_lake_or_the_sea() -> void:
	for world in worlds:
		var uphill := 0
		var astray := 0
		for cell in world.rivers:
			var next := world.downstream[cell]
			uphill += int(world.water[next] > world.water[cell])
			astray += int(not world.is_water(next))
			var steps := 0
			while world.biomes[next] == WorldMap.Biome.RIVER and steps < world.biomes.size():
				next = world.downstream[next]
				steps += 1
			astray += int(world.biomes[next] not in [WorldMap.Biome.LAKE, WorldMap.Biome.SEA])
		assert_gt(world.rivers.size(), 200, "world %d has rivers" % world.world_seed)
		assert_eq(uphill, 0, "world %d: uphill" % world.world_seed)
		assert_eq(astray, 0, "world %d: ends on land" % world.world_seed)


# Two surfaces a hair apart are one lake cut in half by a bank.
func test_a_lake_is_level_all_over() -> void:
	for world in worlds:
		var split := 0
		for cell in world.biomes.size():
			if world.biomes[cell] == WorldMap.Biome.LAKE:
				for step: int in [1, 2, 3, world.side, world.side * 2, world.side * 3]:
					if world.biomes[cell + step] == WorldMap.Biome.LAKE:
						var gap := absf(world.water[cell + step] - world.water[cell])
						split += int(gap > 0.0 and gap < 0.05)
		assert_eq(split, 0, "world %d" % world.world_seed)


func test_water_is_shallow_enough_to_wade_and_stays_in_its_banks() -> void:
	for world in worlds:
		var deep := 0
		var dry_beds := 0
		var spills := 0
		for z in range(1, world.side - 1):
			for x in range(1, world.side - 1):
				var cell := z * world.side + x
				if not world.is_water(cell):
					continue
				var depth := world.water[cell] - world.heights[cell]
				deep += int(depth > 1.25)
				dry_beds += int(depth < 0.0)
				for next: int in [cell - 1, cell + 1, cell - world.side, cell + world.side]:
					spills += int(not world.is_water(next) and world.heights[next] < world.water[cell])
		assert_eq(deep, 0, "world %d: too deep" % world.world_seed)
		assert_eq(dry_beds, 0, "world %d: ground above the water" % world.world_seed)
		assert_eq(spills, 0, "world %d: water above its bank" % world.world_seed)


func test_land_is_gentle_enough_to_walk() -> void:
	for world in worlds:
		var steep := 0
		for z in world.side - 1:
			for x in world.side - 1:
				var cell := z * world.side + x
				var here := world.heights[cell]
				steep += int(maxf(absf(world.heights[cell + 1] - here), absf(world.heights[cell + world.side] - here)) > WorldMap.CELL)
		assert_lt(steep / float(world.heights.size()), 0.001, "world %d: over 45 degrees" % world.world_seed)


func test_the_spawn_is_dry_level_and_near_the_middle() -> void:
	for world in worlds:
		var at := world.spawn_point()
		assert_lt(Vector2(at.x, at.z).length(), 300.0, "world %d" % world.world_seed)
		assert_almost_eq(at.y, world.height_at(at.x, at.z), 0.001)
		for i in 8:
			var near := at + Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 8) * 8.0
			assert_true(world.biome_at(near.x, near.z) in LAND, "world %d: dry" % world.world_seed)
			assert_lt(absf(world.height_at(near.x, near.z) - at.y), 3.0, "world %d: level" % world.world_seed)


func test_a_point_reads_the_grid_around_it() -> void:
	var world := WorldMap.new(0, 8) # 3 by 3 points, 4 m apart, from -4 to 4
	world.heights = PackedFloat32Array([0, 1, 2, 3, 4, 5, 6, 7, 8])
	world.biomes[8] = WorldMap.Biome.FOREST
	assert_eq(world.height_at(-4, -4), 0.0)
	assert_eq(world.height_at(0, 0), 4.0)
	assert_eq(world.height_at(4, 4), 8.0)
	assert_eq(world.height_at(2, 0), 4.5, "halfway along x")
	assert_eq(world.height_at(0, 2), 5.5, "halfway along z")
	assert_eq(world.height_at(-100, -100), 0.0, "outside is the nearest edge")
	assert_eq(world.biome_at(3, 3), WorldMap.Biome.FOREST, "the nearest point")
	assert_eq(world.biome_at(0, 0), WorldMap.Biome.SEA)


func test_on_ground_puts_a_point_on_the_land_inside_the_world() -> void:
	var world := worlds[0]
	var at := world.on_ground(Vector3(101.5, 500, -33.0))
	assert_eq(at, Vector3(101.5, world.height_at(101.5, -33.0), -33.0))
	var last := world.size / 2.0 - WorldMap.EDGE - 1.0
	var out := world.on_ground(Vector3(5000, 0, -5000))
	assert_eq(out, Vector3(last, world.height_at(last, -last), -last))
