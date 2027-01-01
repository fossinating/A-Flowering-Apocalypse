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
const SETTLED := Color(0.62, 0.55, 0.45)
const SETTLED_SHARE := 0.75 # how much of the biome it covers
const DISTRICTS: Dictionary[District.Kind, Color] = { # instead of SETTLED
	District.Kind.DOWNTOWN: Color(0.60, 0.59, 0.57),
	District.Kind.SUBURBS: Color(0.47, 0.60, 0.31),
	District.Kind.INDUSTRIAL: Color(0.52, 0.46, 0.38),
	District.Kind.HOSPITAL: Color(0.60, 0.70, 0.56),
	District.Kind.MALL: Color(0.50, 0.50, 0.53),
	District.Kind.PORT: Color(0.66, 0.60, 0.48),
}
const ROAD := Color(0.38, 0.37, 0.37)
const OVERGROWN := Color(0.42, 0.40, 0.30)


## The bare ground, before roads.
static func ground(map: WorldMap, cell: int) -> Color:
	var colour := GROUND[map.biomes[cell] as WorldMap.Biome]
	return colour.lerp(DISTRICTS.get(map.districts[cell], SETTLED), SETTLED_SHARE) if map.settled[cell] > 0 else colour


## Seen from above, so water hides the ground.
static func of(map: WorldMap, cell: int) -> Color:
	if map.is_water(cell):
		return WATER[map.biomes[cell] as WorldMap.Biome]
	if map.road_distance[cell] <= WorldMap.ROAD_HALF_WIDTH:
		return ROAD
	if map.overgrown_distance[cell] <= WorldMap.ROAD_HALF_WIDTH:
		return OVERGROWN
	return ground(map, cell)
