extends SceneTree
## Draws a world from straight above, north up, one pixel for each 4 m, and lists
## its settlements with where each is on the picture. Rings are settlements (thin:
## hamlet, thicker: town, thickest: city), dark lines are roads, green-brown ones
## are overgrown, white is a bridge, and the red dot is where you start.
## Buildings are in their roof's colour and a city's ground in its district's.
##   godot --headless --path game -s res://tools/world_map_image.gd -- --seed=1 --out=/tmp/world-1.png
## Add --of=<settlement's name> to draw only that one, four pixels to a metre, with
## each building's rooms and its front marked white.

const SUN := Vector3(-0.5, 0.7, -0.5)
const RING := Color(0.1, 0.05, 0.1)
const BRIDGE := Color(1, 1, 1)
const FRONT := Color(1, 1, 1)
const WALL := Color(0.12, 0.10, 0.10)
const CLOSE_UP := 4 # pixels to a metre
const AROUND := 20.0 # metres shown outside it
const START := Color(0.9, 0.1, 0.1)


func _init() -> void:
	var world_seed := 1
	var out := ""
	var of := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="):
			world_seed = int(arg.trim_prefix("--seed="))
		elif arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		elif arg.begins_with("--of="):
			of = arg.trim_prefix("--of=")
	if out == "":
		printerr("world map: say where to write it, with --out=<file>.png")
		quit(2)
		return
	var started := Time.get_ticks_msec()
	var map := WorldGenerator.generate(world_seed)
	var took := Time.get_ticks_msec() - started
	var close_up: Settlement = null
	for settlement in map.settlements:
		if settlement.name == of:
			close_up = settlement
	if of != "" and close_up == null:
		printerr("world map: world %d has no %s" % [world_seed, of])
		quit(2)
		return
	var error := (draw_close(map, close_up) if close_up else draw(map)).save_png(out)
	print("world %d, made in %d ms, fingerprint %s" % [world_seed, took, map.fingerprint()])
	for number in map.settlements.size():
		var settlement := map.settlements[number]
		var buildings := map.buildings.filter(func(b: Building) -> bool: return b.settlement == number).size()
		var cell := map.cell_at(settlement.position.x, settlement.position.z)
		var far := settlement.position.distance_to(map.spawn_point())
		print("%s, %s, %d buildings, %d m from the start, danger %d%%, at %d %d" % [settlement.name, settlement.size_name(), buildings, far, roundi(settlement.danger * 100), cell % map.side, cell / map.side])
	print("%d roads, %d bridges" % [map.roads.size(), map.bridges.size()])
	quit(0 if error == OK else 1)


static func draw(map: WorldMap) -> Image:
	var image := Image.create_empty(map.side, map.side, false, Image.FORMAT_RGB8)
	for cell in map.heights.size():
		var colour := WorldColours.of(map, cell)
		if not map.is_water(cell):
			colour *= 0.35 + 0.8 * maxf(map.normal_of(cell).dot(SUN.normalized()), 0.0)
		image.set_pixel(cell % map.side, cell / map.side, Color(colour, 1.0))
	for building in map.buildings:
		var area := building.footprint()
		var first := map.cell_at(area.position.x, area.position.y)
		var last := map.cell_at(area.end.x, area.end.y)
		for z in range(first / map.side, last / map.side + 1):
			for x in range(first % map.side, last % map.side + 1):
				image.set_pixel(x, z, building.roof_colour)
	for settlement in map.settlements:
		var ring := (settlement.size + 1) * WorldMap.CELL
		for cell in map.cells_within(settlement.position, settlement.radius + ring):
			var at := map.point_of(cell)
			if Vector2(at.x - settlement.position.x, at.z - settlement.position.z).length() > settlement.radius:
				image.set_pixel(cell % map.side, cell / map.side, RING)
	for bridge in map.bridges:
		for i in 11:
			var at := bridge.from.lerp(bridge.to, i / 10.0)
			var cell := map.cell_at(at.x, at.z)
			image.set_pixel(cell % map.side, cell / map.side, BRIDGE)
	for cell in map.cells_within(map.spawn_point(), 3 * WorldMap.CELL):
		image.set_pixel(cell % map.side, cell / map.side, START)
	return image


static func draw_close(map: WorldMap, settlement: Settlement) -> Image:
	var across := settlement.radius + AROUND
	var corner := Vector2(settlement.position.x - across, settlement.position.z - across)
	var wide := int(across * 2 * CLOSE_UP)
	var image := Image.create_empty(wide, wide, false, Image.FORMAT_RGB8)
	for z in wide:
		for x in wide:
			var at := corner + Vector2(x, z) / CLOSE_UP
			image.set_pixel(x, z, WorldColours.of(map, map.cell_at(at.x, at.y)))
	for building in map.buildings:
		if map.settlements[building.settlement] != settlement:
			continue
		_fill(image, corner, building.footprint(), WALL)
		for room in building.rooms:
			var ends := building.transform() * AABB(Vector3(room.rect.position.x, 0, room.rect.position.y), Vector3(room.rect.size.x, 1, room.rect.size.y))
			_fill(image, corner, Rect2(ends.position.x, ends.position.z, ends.size.x, ends.size.z).grow(-0.25), building.roof_colour.lightened(0.35))
		for way in building.ways_in(true):
			_fill(image, corner, Rect2(way.x, way.z, 0, 0).grow(0.6), FRONT)
	return image


static func _fill(image: Image, corner: Vector2, area: Rect2, colour: Color) -> void:
	image.fill_rect(Rect2i(Vector2i((area.position - corner) * CLOSE_UP), Vector2i(area.size * CLOSE_UP)), colour)
