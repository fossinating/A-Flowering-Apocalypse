extends Node3D
## Debug view of the scent field, for tuning it by looking. F3 turns it on: an
## outline on the ground where each smell ends, a line from each zombie to where
## it's going, and a map with the wind. In a generated world it also names the
## nearest settlement.
## While it's on, 1 to 5 drop something smelly at the player's feet, 6 puts strong
## perfume on them, 7 makes them sweatier, and 8 adds a zombie in front of them.

const COLOURS: Dictionary[String, Color] = {
	"body": Color(1.0, 0.9, 0.2),
	"cooking_fire": Color(1.0, 0.5, 0.1),
	"corpse": Color(1.0, 0.45, 0.5),
	"spoiled_food": Color(0.75, 0.4, 1.0),
	"waste": Color(0.2, 0.85, 1.0),
	"bloomed_dead": Color(0.3, 1.0, 0.4), # hides scents instead
}
const ZOMBIE_COLOURS: Dictionary[ZombieMind.State, Color] = {
	ZombieMind.State.WANDER: Color(0.75, 0.8, 1.0),
	ZombieMind.State.TRACK: Color(1.0, 0.4, 0.35),
	ZombieMind.State.SEARCH: Color(1.0, 0.3, 1.0),
}
const ZOMBIE_DOING: Dictionary[ZombieMind.State, String] = {
	ZombieMind.State.WANDER: "wandering",
	ZombieMind.State.TRACK: "tracking",
	ZombieMind.State.SEARCH: "searching",
}
const HIDDEN_COLOUR := Color(0.75, 0.75, 0.75)
const POINTS := 96 # around each outline, with more where walls are
const WALL_COLOUR := Color(0.9, 0.9, 0.9) # single walls
const LINE_WIDTH := 0.4 # metres
const JUMP_ANGLE := 0.0025 # radians; a step in an outline is closer than this
const FILL_ALPHA := 0.12
const LIFT := 0.05 # metres above the scent's own height
const LABEL_HEIGHT := 2.0
const COMPASS: Array[String] = [
	"north", "north-east", "east", "south-east", "south", "south-west", "west", "north-west",
]
const MORE_SWEAT := 10.0
const ZOMBIE_AHEAD := 4.0 # metres in front of the player

## One drawn scent or zombie: its outline or line, and its label in the world.
class Mark:
	extends Node3D
	var shape := MeshInstance3D.new()
	var label := Label3D.new()

	static func line_material() -> StandardMaterial3D:
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		material.vertex_color_use_as_albedo = true
		material.no_depth_test = true # seen through walls
		return material

	func _init() -> void:
		shape.material_override = line_material()
		shape.mesh = ArrayMesh.new()
		shape.position.y = LIFT
		add_child(shape)
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.no_depth_test = true
		label.fixed_size = true
		label.pixel_size = 0.0011
		label.outline_size = 10
		label.position.y = LABEL_HEIGHT
		label.layers = 2 # the map writes its own labels
		add_child(label)


var field: ScentField
var player: Player
## The land, on a map that has one.
var ground: WorldMap
## Left out on a map where zombies can't find their way.
var zombies: Zombies:
	set(value):
		zombies = value
		_list_keys()
## Left out on a map that isn't made from a seed.
var world: WorldMap:
	set(value):
		world = value
		%WorldLabel.text = "World %d" % world.world_seed
		%WorldLabel.visible = true
var marks: Dictionary[String, Mark] = {}
## Lines along the field's single walls.
var walls_shape := MeshInstance3D.new()

var on := false:
	set(value):
		on = value
		visible = value
		_panel.visible = value
		map.on = value
		if value:
			_redraw()

@onready var map: Control = %Map
@onready var wind_label: Label = %WindLabel
@onready var _panel: CanvasLayer = $Panel


func _ready() -> void:
	walls_shape.material_override = Mark.line_material()
	walls_shape.mesh = ArrayMesh.new()
	add_child(walls_shape)
	map.overlay = self
	_list_keys()
	on = false


func _list_keys() -> void:
	var keys: Array[String] = []
	for kind: String in ScentField.KINDS:
		keys.append("%d %s" % [keys.size() + 1, kind.replace("_", " ")])
	%KeysLabel.text = "Drop: " + ", ".join(keys) + "\nYou: 6 strong perfume, 7 more sweat"
	if zombies:
		%KeysLabel.text += "\n8 add a zombie"


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	var key: Key = event.physical_keycode
	if key == KEY_F3:
		on = not on
	elif not on:
		return
	elif key == KEY_6:
		player.body.smell.wear_perfume("strong")
	elif key == KEY_7:
		player.body.smell.sweat += MORE_SWEAT
	elif key == KEY_8 and zombies:
		var ahead := player.global_position - player.global_basis.z * ZOMBIE_AHEAD
		zombies.add(ground.standing_at(ahead) if ground else NavigationServer3D.map_get_closest_point(player.get_world_3d().navigation_map, ahead))
	elif key >= KEY_1 and key < KEY_1 + ScentField.KINDS.size():
		field.add_source(ScentField.KINDS.keys()[key - KEY_1], player.global_position)


func _process(_delta: float) -> void:
	if on:
		_redraw()


func _redraw() -> void:
	var ids := field.ids()
	var zombie_ids: Array[String] = []
	if zombies:
		zombie_ids = zombies.minds.keys()
	for id: String in marks.keys():
		if not ids.has(id) and not zombie_ids.has(id):
			marks[id].free()
			marks.erase(id)
	for id in ids + zombie_ids:
		if not marks.has(id):
			marks[id] = Mark.new()
			add_child(marks[id])
	for id in ids:
		_draw_mark(id)
	for id in zombie_ids:
		_draw_zombie(id)
	_draw_walls()
	var strength := field.wind.length()
	wind_label.text = "Wind: %d%%" % roundi(strength * 100) if strength > 0.0 else "Wind: still"
	map.follow(player)
	if world:
		_name_nearest_place()
		_name_inside()


func _name_nearest_place() -> void:
	var place := world.nearest_settlement(player.global_position)
	%PlaceLabel.visible = place != null
	if place:
		var way := place.position - player.global_position
		way.y = 0.0
		var eighth := posmod(roundi(atan2(way.x, -way.z) / (TAU / 8)), 8) # clockwise from north
		%PlaceLabel.text = "%s (%s), %d m %s, danger %d%%" % [
			place.name, place.size_name(), roundi(way.length()), COMPASS[eighth], roundi(place.danger * 100),
		]


# The district, the building and the room, as far as there are any.
func _name_inside() -> void:
	var at := player.global_position
	var parts := PackedStringArray()
	var district := world.district_at(at)
	if district != District.Kind.NONE:
		var name_of := District.name_of(district)
		parts.append(name_of.capitalize() + (" district" if district in [District.Kind.INDUSTRIAL, District.Kind.HOSPITAL, District.Kind.MALL] else ""))
	var building := world.building_at(at)
	if building:
		var plan := building.plan()
		parts.append("%s (%s, %d cm, lets %d%% through)" % [plan.name, plan.material, roundi(plan.thickness * 100),
				roundi(ScentField.through(plan.material, plan.thickness) * 100)])
		var room := building.room_at(at)
		if room:
			parts.append(room.type.replace("_", " "))
	%InsideLabel.visible = not parts.is_empty()
	%InsideLabel.text = ", ".join(parts)


func _draw_mark(id: String) -> void:
	var mark := marks[id]
	var kind := field.kind_of(id)
	var colour := COLOURS[kind]
	mark.position = field.position_of(id)

	var edge := PackedVector3Array()
	if kind == "bloomed_dead":
		for i in POINTS:
			edge.append(Vector3.RIGHT.rotated(Vector3.UP, TAU * i / POINTS) * ScentField.BLOOM_RADIUS)
	else:
		edge = field.outline(id, POINTS)

	var mesh: ArrayMesh = mark.shape.mesh
	mesh.clear_surfaces()
	var hidden := edge.is_empty()
	if not hidden:
		_add_outline(mesh, edge, colour)
	mark.label.text = "%s\n%s" % [kind.replace("_", " ") if kind != "body" else id, _describe(kind, edge)]
	mark.label.modulate = HIDDEN_COLOUR if hidden else colour


func _draw_zombie(id: String) -> void:
	var mark := marks[id]
	var mind := zombies.minds[id]
	var colour := ZOMBIE_COLOURS[mind.state]
	mark.position = mind.position
	mark.label.text = "%s\n%s" % [id.replace("_", " "), ZOMBIE_DOING[mind.state]]
	mark.label.modulate = colour

	var mesh: ArrayMesh = mark.shape.mesh
	mesh.clear_surfaces()
	var end := mind.target - mind.position
	var side := end.cross(Vector3.UP).normalized() * LINE_WIDTH / 2
	if side.is_zero_approx():
		return
	_add_triangles(mesh, [side, -side, end + side, end + side, -side, end - side], colour)


func _draw_walls() -> void:
	var mesh: ArrayMesh = walls_shape.mesh
	mesh.clear_surfaces()
	var corners := PackedVector3Array()
	for wall: ScentWall in field.walls.values():
		var from := wall.from + Vector3.UP * LIFT
		var to := wall.to + Vector3.UP * LIFT
		var side := (to - from).cross(Vector3.UP).normalized() * LINE_WIDTH / 2
		corners.append_array([from + side, from - side, to + side, to + side, from - side, to - side])
	if not corners.is_empty():
		_add_triangles(mesh, corners, WALL_COLOUR)


# The edge is empty for what can't be smelled.
func _describe(kind: String, edge: PackedVector3Array) -> String:
	if kind == "bloomed_dead":
		return "hides %d m" % ScentField.BLOOM_RADIUS
	if edge.is_empty():
		return "hidden"
	var shortest := INF
	var longest := 0.0
	for point in edge:
		shortest = minf(shortest, point.length())
		longest = maxf(longest, point.length())
	var least := roundi(shortest)
	var most := roundi(longest)
	return "%d m" % most if least == most else "%d to %d m" % [least, most]


# A faint filled shape with a solid line just inside its edge.
func _add_outline(mesh: ArrayMesh, edge: PackedVector3Array, colour: Color) -> void:
	var vertices := PackedVector3Array()
	var colours := PackedColorArray()
	var fill := Color(colour, FILL_ALPHA)
	for i in edge.size():
		var a := edge[i]
		var b := edge[(i + 1) % edge.size()]
		var a_in := a.move_toward(Vector3.ZERO, LINE_WIDTH)
		var b_in := b.move_toward(Vector3.ZERO, LINE_WIDTH)
		vertices.append_array([Vector3.ZERO, a_in, b_in, a_in, a, b, a_in, b, b_in])
		colours.append_array([fill, fill, fill, colour, colour, colour, colour, colour, colour])
		# Where the outline jumps, as at the side of a beam through a doorway, the
		# step runs straight out from the middle and needs a line of its own.
		var jump := b.length() - a.length()
		if absf(jump) > LINE_WIDTH and a.angle_to(b) < JUMP_ANGLE:
			var short := a if jump > 0.0 else b
			var long := b if jump > 0.0 else a
			# Into the further side: on round from a jump out, back from a jump in.
			var side := Vector3.UP.cross(long.normalized()) * LINE_WIDTH * signf(jump)
			# Stops short at the far end, so no corner of the strip sticks out.
			var far_corner := long.move_toward(Vector3.ZERO, LINE_WIDTH) + side
			vertices.append_array([short, long, far_corner, short, far_corner, short + side])
			colours.append_array([colour, colour, colour, colour, colour, colour])
	_add_surface(mesh, vertices, colours)


func _add_triangles(mesh: ArrayMesh, corners: PackedVector3Array, colour: Color) -> void:
	var colours := PackedColorArray()
	colours.resize(corners.size())
	colours.fill(colour)
	_add_surface(mesh, corners, colours)


func _add_surface(mesh: ArrayMesh, vertices: PackedVector3Array, colours: PackedColorArray) -> void:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_COLOR] = colours
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
