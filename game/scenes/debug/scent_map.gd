extends Control
## The scent overlay's map: the world from straight above the player, north up,
## with labels, the player's facing and the wind drawn over it.

const METRES := 110.0 # shown from edge to edge
const CAMERA_HEIGHT := 60.0
const WIND_AT := Vector2(56, 56) # middle of the wind dial
const WIND_LENGTH := 40.0 # pixels at full strength
const FONT_SIZE := 14
const LINE_HEIGHT := 16.0

var overlay: Node3D
var on := false:
	set(value):
		on = value
		_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if value else SubViewport.UPDATE_DISABLED

var _centre := Vector3.ZERO
var _facing := 0.0

@onready var camera: Camera3D = %MapCamera
@onready var _viewport: SubViewport = %MapViewport
@onready var _drawing: Control = %Drawing


func _ready() -> void:
	camera.size = METRES
	camera.set_cull_mask_value(2, false) # the labels in the world
	_drawing.draw.connect(_draw_over)


func follow(player: Node3D) -> void:
	_centre = player.global_position
	_facing = player.global_rotation.y
	camera.global_position = _centre + Vector3.UP * CAMERA_HEIGHT
	_drawing.queue_redraw()


## Where a point in the world is on the map, in pixels.
func to_map(point: Vector3) -> Vector2:
	var offset := point - _centre
	return size / 2 + Vector2(offset.x, offset.z) * size.y / METRES


## The arrow in pixels: the way the wind blows, longer the stronger it is.
func wind_arrow() -> Vector2:
	return overlay.field.wind * WIND_LENGTH


## Where each scent's label goes on the map: beside it, or further down when
## another label is already there.
func label_spots() -> Dictionary[String, Rect2]:
	var spots: Dictionary[String, Rect2] = {}
	for id: String in overlay.marks:
		var mark: Node3D = overlay.marks[id]
		var width := 0.0
		for text: String in mark.label.text.split("\n"):
			width = maxf(width, ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x)
		var spot := Rect2(to_map(mark.position) + Vector2(8, -LINE_HEIGHT), Vector2(width, LINE_HEIGHT * 2))
		var i := 0
		while i < spots.size():
			var taken: Rect2 = spots.values()[i]
			i += 1
			if spot.intersects(taken):
				spot.position.y = taken.end.y + 1
				i = 0 # moved, so check them all again
		spots[id] = spot
	return spots


func _draw_over() -> void:
	var font := ThemeDB.fallback_font
	var spots := label_spots()
	for id: String in spots:
		var mark: Node3D = overlay.marks[id]
		var colour: Color = mark.label.modulate
		_drawing.draw_circle(to_map(mark.position), 3.0, colour)
		var line: Vector2 = spots[id].position + Vector2(0, FONT_SIZE)
		for text: String in mark.label.text.split("\n"):
			_drawing.draw_string_outline(font, line, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, 5, Color.BLACK)
			_drawing.draw_string(font, line, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, colour)
			line.y += LINE_HEIGHT

	# The player, pointing where they look.
	var player := PackedVector2Array()
	for corner: Vector2 in [Vector2(0, -10), Vector2(6, 7), Vector2(-6, 7)]:
		player.append(size / 2 + corner.rotated(-_facing))
	_drawing.draw_colored_polygon(player, Color.WHITE)

	_drawing.draw_circle(WIND_AT, WIND_LENGTH + 6, Color(0, 0, 0, 0.55))
	var arrow := wind_arrow()
	if arrow.length() < 1.0:
		_drawing.draw_circle(WIND_AT, 3.0, Color.WHITE)
		return
	var tip := WIND_AT + arrow
	var back := -arrow.normalized() * minf(12.0, arrow.length())
	_drawing.draw_line(WIND_AT, tip + back * 0.5, Color.WHITE, 4.0, true)
	_drawing.draw_colored_polygon([tip, tip + back.rotated(0.5), tip + back.rotated(-0.5)], Color.WHITE)
