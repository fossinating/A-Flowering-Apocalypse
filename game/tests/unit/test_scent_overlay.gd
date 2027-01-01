extends GutTest
# The scent debug overlay in the real game scene: what it draws has to match
# what the scent field says can be smelled.

const FAR := Vector3(30, 0, -20) # away from the player

var main: Node3D
var player: Player
var field: ScentField
var overlay: Node3D


func before_each() -> void:
	main = load("res://scenes/maps/field.tscn").instantiate()
	add_child_autofree(main)
	player = main.get_node("Player")
	field = main.scent
	field.wind_drifts = false
	field.wind = Vector2.ZERO
	overlay = main.get_node_or_null("ScentOverlay")
	await wait_physics_frames(10) # settle on the ground


func _press(key: Key, echo := false) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = true
	event.echo = echo
	main.get_viewport().push_input(event)


func _turn_on() -> void:
	_press(KEY_F3)
	await _redraw()


func _redraw() -> void:
	await wait_physics_frames(2)
	await wait_process_frames(2)


# Every drawn point's direction and distance from the middle, on the ground.
func _drawn(id: String) -> Array[Vector2]:
	var points: Array[Vector2] = []
	var shape: MeshInstance3D = overlay.marks[id].shape
	for surface in shape.mesh.get_surface_count():
		for vertex: Vector3 in shape.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
			var at := shape.global_transform * vertex - field.position_of(id)
			points.append(Vector2(at.x, at.z))
	return points


# How far the drawing goes in a direction.
func _drawn_reach(id: String, direction: Vector2) -> float:
	var far := 0.0
	for point in _drawn(id):
		if absf(point.angle_to(direction)) < 0.001:
			far = maxf(far, point.length())
	return far


func test_f3_turns_it_on_and_off() -> void:
	assert_false(overlay.on, "off at the start")
	assert_false(overlay.visible)
	assert_false(overlay.map.is_visible_in_tree())
	_press(KEY_F3)
	assert_true(overlay.on)
	assert_true(overlay.visible)
	assert_true(overlay.map.is_visible_in_tree())
	_press(KEY_F3, true)
	assert_true(overlay.on, "holding the key doesn't flicker")
	_press(KEY_F3)
	assert_false(overlay.on)
	assert_false(overlay.visible)
	assert_false(overlay.map.is_visible_in_tree())


func test_the_outline_is_where_the_smell_ends(wind: Vector2 = use_parameters([
	Vector2.ZERO, Vector2(1, 0), Vector2(0, -0.6), Vector2(-0.5, 0.5),
])) -> void:
	var fire := field.add_source("cooking_fire", FAR)
	field.wind = wind
	await _turn_on()
	for direction: Vector2 in [Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2.UP]:
		var edge := _drawn_reach(fire, direction)
		var towards := Vector3(direction.x, 0, direction.y)
		assert_almost_eq(edge, 30.0 * (1.0 + 0.5 * wind.dot(direction)), 0.01)
		assert_eq(field.smell_at(FAR + towards * (edge - 0.1)).strongest, fire, "smelled inside")
		assert_eq(field.smell_at(FAR + towards * (edge + 0.1)).strongest, "", "not outside")


func test_the_players_outline_follows_them_and_grows() -> void:
	player.body.smell.sweat = 10.0
	await _turn_on()
	assert_almost_eq(_drawn_reach("player", Vector2.RIGHT), 10.0, 0.01)
	player.global_position += Vector3(8, 0, 3)
	player.body.smell.sweat = 25.0
	await _redraw()
	assert_almost_eq(_drawn_reach("player", Vector2.RIGHT), 25.0, 0.01, "measured from the new place")
	assert_almost_eq(_drawn_reach("player", Vector2.LEFT), 25.0, 0.01)


func test_labels_name_each_scent_and_its_reach() -> void:
	var fire := field.add_source("cooking_fire", FAR)
	await _turn_on()
	assert_eq(overlay.marks[fire].label.text, "cooking fire\n30 m")
	field.wind = Vector2(0, 1)
	await _redraw()
	assert_eq(overlay.marks[fire].label.text, "cooking fire\n15 to 45 m", "upwind to downwind")


func test_a_scent_that_cannot_be_smelled_is_labelled_hidden() -> void:
	player.body.smell.sweat = 20.0
	player.body.smell.wear_perfume("strong")
	var fire := field.add_source("cooking_fire", FAR)
	field.set_lit(fire, false)
	var corpse := field.add_source("corpse", FAR + Vector3(0, 0, 60))
	field.add_source("bloomed_dead", FAR + Vector3(5, 0, 60))
	await _turn_on()
	for id: String in ["player", fire, corpse]:
		assert_string_contains(overlay.marks[id].label.text, "hidden")
		assert_eq(_drawn(id).size(), 0, "%s has no outline" % id)


func test_a_bloomed_dead_shows_the_area_it_hides() -> void:
	var bloom := field.add_source("bloomed_dead", FAR)
	field.wind = Vector2(1, 0)
	await _turn_on()
	assert_almost_eq(_drawn_reach(bloom, Vector2.RIGHT), 8.0, 0.01)
	assert_almost_eq(_drawn_reach(bloom, Vector2.LEFT), 8.0, 0.01, "wind doesn't move it")
	assert_eq(overlay.marks[bloom].label.text, "bloomed dead\nhides 8 m")


func test_a_removed_scent_is_no_longer_drawn() -> void:
	var fire := field.add_source("cooking_fire", FAR)
	await _turn_on()
	assert_has(overlay.marks, fire)
	var mark: Node = overlay.marks[fire]
	field.remove(fire)
	await _redraw()
	assert_does_not_have(overlay.marks, fire)
	assert_false(is_instance_valid(mark))


func test_the_wind_arrow_points_downwind_and_grows_with_it() -> void:
	await _turn_on()
	assert_eq(overlay.map.wind_arrow(), Vector2.ZERO)
	assert_eq(overlay.wind_label.text, "Wind: still")
	field.wind = Vector2(0.5, 0)
	await _redraw()
	var half: Vector2 = overlay.map.wind_arrow()
	assert_almost_eq(half.angle(), 0.0, 0.001, "east is right on the map")
	assert_eq(overlay.wind_label.text, "Wind: 50%")
	field.wind = Vector2(0, -1)
	await _redraw()
	var full: Vector2 = overlay.map.wind_arrow()
	assert_almost_eq(full.angle(), -PI / 2, 0.001, "north is up")
	assert_almost_eq(full.length(), half.length() * 2, 0.01)


func test_the_map_looks_straight_down_on_the_player() -> void:
	player.global_position += Vector3(12, 0, -7)
	player.rotation.y = 1.0
	await _turn_on()
	var here := player.global_position
	var middle: Vector2 = overlay.map.size / 2
	assert_almost_eq(overlay.map.to_map(here), middle, Vector2.ONE)
	assert_almost_eq(overlay.map.camera.unproject_position(here), middle, Vector2.ONE)
	for offset: Vector3 in [Vector3(20, 0, 0), Vector3(0, 0, -20)]:
		assert_almost_eq(overlay.map.to_map(here + offset), overlay.map.camera.unproject_position(here + offset),
				Vector2.ONE, "labels sit where the camera sees the scent")
	assert_gt(overlay.map.to_map(here + Vector3.RIGHT * 20).x, middle.x + 10.0)
	assert_lt(overlay.map.to_map(here + Vector3.FORWARD * 20).y, middle.y - 10.0)


func test_number_keys_drop_a_smell_at_the_players_feet(p: Array = use_parameters([
	[KEY_1, "cooking_fire"], [KEY_2, "corpse"], [KEY_3, "spoiled_food"], [KEY_4, "waste"], [KEY_5, "bloomed_dead"],
])) -> void:
	_press(p[0])
	assert_eq(field.ids(), ["player"] as Array[String], "only while the overlay is on")
	await _turn_on()
	_press(p[0])
	_press(p[0], true)
	assert_eq(field.ids().size(), 2, "one per press")
	var id := field.ids()[0]
	assert_eq(field.kind_of(id), p[1])
	assert_almost_eq(field.position_of(id), player.global_position, Vector3.ONE * 0.01)
	await _redraw()
	assert_has(overlay.marks, id)


func test_map_labels_do_not_cover_each_other() -> void:
	for kind: String in ScentField.KINDS:
		field.add_source(kind, player.global_position)
	await _turn_on()
	var spots: Array = overlay.map.label_spots().values()
	assert_eq(spots.size(), 6)
	for i in spots.size():
		for j in i:
			assert_false(spots[i].intersects(spots[j]), "%s and %s" % [spots[i], spots[j]])


# A world with nothing in it but a cottage, beside FAR.
func _build_cottage() -> void:
	var map := WorldMap.new(1, 200)
	var cottage := Building.new()
	cottage.template = "cottage"
	cottage.position = FAR
	map.buildings.append(cottage)
	field.world = map


# How far the drawn shape goes at an angle, from the edges of its triangles.
func _edge_at(points: Array[Vector2], angle: float) -> float:
	var ray := Vector2.from_angle(angle) * 100.0
	var far := 0.0
	for first in range(0, points.size(), 3):
		for i in 3:
			var hit: Variant = Geometry2D.segment_intersects_segment(
					Vector2.ZERO, ray, points[first + i], points[first + (i + 1) % 3])
			if hit != null:
				far = maxf(far, hit.length())
	return far


# The angles at which the drawing is not where the smell stops.
func _wrong_angles(id: String) -> PackedInt32Array:
	var points := _drawn(id)
	var source := field.position_of(id)
	var wrong := PackedInt32Array()
	for i in 720:
		var angle := TAU * (i + 0.5) / 720
		var direction := Vector3(cos(angle), 0, sin(angle))
		# Right beside a jump there is no one edge to check.
		var far := field.reach(id, direction)
		if absf(field.reach(id, direction.rotated(Vector3.UP, 0.004)) - far) > 0.1 \
				or absf(field.reach(id, direction.rotated(Vector3.UP, -0.004)) - far) > 0.1:
			continue
		var edge := _edge_at(points, angle)
		if field.smell_at(source + direction * (edge - 0.15), "player").strongest != id \
				or field.smell_at(source + direction * (edge + 0.15), "player").strongest != "":
			wrong.append(i)
	return wrong


func test_the_outline_is_where_the_smell_ends_around_buildings(at: Vector3 = use_parameters([
	Vector3(0.7, 0, 1.3), Vector3(-1, 0, -2), Vector3(-9, 0, -3), Vector3(-1, 0, 14),
])) -> void:
	_build_cottage()
	var fire := field.add_source("cooking_fire", FAR + at)
	field.wind = Vector2(0.3, 0.2)
	await _turn_on()
	assert_eq(_wrong_angles(fire), PackedInt32Array())


func test_the_outline_is_where_the_smell_ends_behind_a_single_wall() -> void:
	field.add_wall("wall", ScentWall.new(FAR + Vector3(4, 0, -6), FAR + Vector3(4, 0, 6), "sealed", 0.2))
	var fire := field.add_source("cooking_fire", FAR)
	await _turn_on()
	assert_eq(_wrong_angles(fire), PackedInt32Array())


func test_the_sides_of_a_beam_are_drawn_solid() -> void:
	_build_cottage()
	var fire := field.add_source("cooking_fire", FAR + Vector3(-1, 0, 1.5))
	await _turn_on()
	var points := _drawn(fire)
	# Halfway out along the beam through the front door there's a side to the
	# east: a strip of line no wider than LINE_WIDTH, running away from the fire.
	var strips := 0
	for first in range(0, points.size(), 3):
		var corners := [points[first], points[first + 1], points[first + 2]]
		var lengths: Array = corners.map(func(p: Vector2) -> float: return p.length())
		var angles: Array = corners.map(func(p: Vector2) -> float: return p.angle())
		var south: bool = corners.all(func(p: Vector2) -> bool: return p.y > 0.0)
		strips += int(south and lengths.max() - lengths.min() > 5.0 and angles.max() - angles.min() < 0.1
				and corners.any(func(p: Vector2) -> bool: return p.distance_to(corners[0]) > 0.35))
	assert_gt(strips, 1, "one for each side")


func test_labels_give_the_reach_through_walls_even_in_still_air() -> void:
	_build_cottage()
	var fire := field.add_source("cooking_fire", FAR + Vector3(0.7, 0, 1.3))
	await _turn_on()
	assert_string_contains(overlay.marks[fire].label.text, " to 30 m")


func test_it_names_the_walls_of_the_building_you_are_in() -> void:
	_build_cottage()
	overlay.world = field.world
	player.global_position = FAR + Vector3(0, 1, 2)
	await _turn_on()
	var label: Label = overlay.get_node("%InsideLabel")
	assert_string_contains(label.text, "Cottage (plaster, 20 cm, lets 50% through)")


func test_single_walls_are_drawn() -> void:
	field.add_wall("wall", ScentWall.new(FAR, FAR + Vector3(0, 0, 6), "wood", 0.1))
	await _turn_on()
	var drawn: AABB = overlay.walls_shape.mesh.get_aabb()
	assert_almost_eq(drawn.size.z, 6.0, 0.5)
	assert_almost_eq(drawn.get_center().x, FAR.x, 0.01)
	field.remove_wall("wall")
	await _redraw()
	assert_eq(overlay.walls_shape.mesh.get_surface_count(), 0)
