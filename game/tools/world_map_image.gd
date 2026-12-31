extends SceneTree
## Draws a world from straight above, north up, one pixel for each 4 m:
##   godot --headless --path game -s res://tools/world_map_image.gd -- --seed=1 --out=/tmp/world-1.png

const SUN := Vector3(-0.5, 0.7, -0.5)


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
	quit(0 if error == OK else 1)


static func draw(map: WorldMap) -> Image:
	var image := Image.create_empty(map.side, map.side, false, Image.FORMAT_RGB8)
	for cell in map.heights.size():
		var colour := WorldColours.of(map, cell)
		if not map.is_water(cell):
			colour *= 0.35 + 0.8 * maxf(map.normal_of(cell).dot(SUN.normalized()), 0.0)
		image.set_pixel(cell % map.side, cell / map.side, Color(colour, 1.0))
	return image
