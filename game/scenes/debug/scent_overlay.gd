extends Node3D
## Debug view of the scent field, for tuning it by looking. F3 turns it on: an
## outline on the ground where each smell ends, and a map with the wind.
## While it's on, 1 to 5 drop something smelly at the player's feet.

const COLOURS: Dictionary[String, Color] = {
	"body": Color(1.0, 0.9, 0.2),
	"cooking_fire": Color(1.0, 0.5, 0.1),
	"corpse": Color(1.0, 0.45, 0.5),
	"spoiled_food": Color(0.75, 0.4, 1.0),
	"waste": Color(0.2, 0.85, 1.0),
	"bloomed_dead": Color(0.3, 1.0, 0.4), # hides scents instead
}
const HIDDEN_COLOUR := Color(0.75, 0.75, 0.75)
const POINTS := 96 # around each outline
const LINE_WIDTH := 0.4 # metres
const FILL_ALPHA := 0.12
const LIFT := 0.05 # metres above the scent's own height
const LABEL_HEIGHT := 2.0

## One drawn scent: its outline, and its label in the world.
class Mark:
	extends Node3D
	var shape := MeshInstance3D.new()
	var label := Label3D.new()

	func _init() -> void:
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		material.vertex_color_use_as_albedo = true
		material.no_depth_test = true # seen through walls
		shape.material_override = material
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
var marks: Dictionary[String, Mark] = {}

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
	map.overlay = self
	var keys: Array[String] = []
	for kind: String in ScentField.KINDS:
		keys.append("%d %s" % [keys.size() + 1, kind.replace("_", " ")])
	%KeysLabel.text = "Drop: " + ", ".join(keys)
	on = false


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	var key: Key = event.physical_keycode
	if key == KEY_F3:
		on = not on
	elif on and key >= KEY_1 and key < KEY_1 + ScentField.KINDS.size():
		field.add_source(ScentField.KINDS.keys()[key - KEY_1], player.global_position)


func _process(_delta: float) -> void:
	if on:
		_redraw()


func _redraw() -> void:
	var ids := field.ids()
	for id: String in marks.keys():
		if not ids.has(id):
			marks[id].free()
			marks.erase(id)
	for id in ids:
		if not marks.has(id):
			marks[id] = Mark.new()
			add_child(marks[id])
		_draw_mark(id)
	var strength := field.wind.length()
	wind_label.text = "Wind: %d%%" % roundi(strength * 100) if strength > 0.0 else "Wind: still"
	map.follow(player)


func _draw_mark(id: String) -> void:
	var mark := marks[id]
	var kind := field.kind_of(id)
	var colour := COLOURS[kind]
	mark.position = field.position_of(id)

	var edge := PackedVector3Array()
	for i in POINTS:
		var direction := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / POINTS)
		var far := ScentField.BLOOM_RADIUS if kind == "bloomed_dead" else field.reach(id, direction)
		edge.append(direction * far)

	var mesh: ArrayMesh = mark.shape.mesh
	mesh.clear_surfaces()
	var hidden := edge[0].is_zero_approx()
	if not hidden:
		_add_outline(mesh, edge, colour)
	mark.label.text = "%s\n%s" % [kind.replace("_", " ") if kind != "body" else id, _describe(id, kind, hidden)]
	mark.label.modulate = HIDDEN_COLOUR if hidden else colour


func _describe(id: String, kind: String, hidden: bool) -> String:
	if kind == "bloomed_dead":
		return "hides %d m" % ScentField.BLOOM_RADIUS
	if hidden:
		return "hidden"
	var downwind := Vector3(field.wind.x, 0, field.wind.y)
	var least := roundi(field.reach(id, -downwind))
	var most := roundi(field.reach(id, downwind))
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
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_COLOR] = colours
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
