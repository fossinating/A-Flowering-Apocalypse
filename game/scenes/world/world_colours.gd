class_name WorldColours
extends RefCounted
## What each biome looks like, in the game and on maps.

const GROUND: Dictionary[WorldMap.Biome, Color] = {
	WorldMap.Biome.SEA: Color(0.72, 0.66, 0.48),
	WorldMap.Biome.BEACH: Color(0.87, 0.79, 0.56),
	WorldMap.Biome.LAKE: Color(0.42, 0.38, 0.28),
	WorldMap.Biome.RIVER: Color(0.46, 0.42, 0.32),
	WorldMap.Biome.MEADOW: Color(0.55, 0.72, 0.31),
	WorldMap.Biome.FOREST: Color(0.17, 0.40, 0.19),
	WorldMap.Biome.FARMLAND: Color(0.80, 0.66, 0.30),
	WorldMap.Biome.HILLS: Color(0.55, 0.52, 0.47),
}
const WATER: Dictionary[WorldMap.Biome, Color] = {
	WorldMap.Biome.SEA: Color(0.16, 0.36, 0.58),
	WorldMap.Biome.LAKE: Color(0.22, 0.50, 0.75),
	WorldMap.Biome.RIVER: Color(0.30, 0.60, 0.85),
}


## Seen from above, so water hides the ground.
static func of(map: WorldMap, cell: int) -> Color:
	var biome := map.biomes[cell] as WorldMap.Biome
	return WATER.get(biome, GROUND[biome])
