extends SceneTree
## Draws a world from straight above, north up, one pixel for each 4 m, and lists
## its settlements with where each is on the picture. Rings are settlements (thin:
## hamlet, thicker: town, thickest: city), dark lines are roads, green-brown ones
## are overgrown, white is a bridge, and the red dot is where you start.
##   godot --headless --path game -s res://tools/world_map_image.gd -- --seed=1 --out=/tmp/world-1.png

const SUN := Vector3(-0.5, 0.7, -0.5)
const RING := Color(0.1, 0.05, 0.1)
const BRIDGE := Color(1, 1, 1)
const START := Color(0.9, 0.1, 0.1)


func _init() -> void:
	var world_seed := 1
	var out := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="):
			world_seed = int(arg.trim_prefix("--seed="))
		elif arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	if out == "":
		printerr("world map: say where to write it, with --out=<file>.png")
		quit(2)
		return
	var started := Time.get_ticks_msec()
	var map := WorldGenerator.generate(world_seed)
	var took := Time.get_ticks_msec() - started
	var error := draw(map).save_png(out)
	print("world %d, made in %d ms, fingerprint %s" % [world_seed, took, map.fingerprint()])
	for settlement in map.settlements:
		var cell := map.cell_at(settlement.position.x, settlement.position.z)
		var far := settlement.position.distance_to(map.spawn_point())
		print("%s, %s, %d m from the start, danger %d%%, at %d %d" % [settlement.name, settlement.size_name(), far, roundi(settlement.danger * 100), cell % map.side, cell / map.side])
	print("%d roads, %d bridges" % [map.roads.size(), map.bridges.size()])
	quit(0 if error == OK else 1)


static func draw(map: WorldMap) -> Image:
	var image := Image.create_empty(map.side, map.side, false, Image.FORMAT_RGB8)
	for cell in map.heights.size():
		var colour := WorldColours.of(map, cell)
		if not map.is_water(cell):
			colour *= 0.35 + 0.8 * maxf(map.normal_of(cell).dot(SUN.normalized()), 0.0)
		image.set_pixel(cell % map.side, cell / map.side, Color(colour, 1.0))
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
