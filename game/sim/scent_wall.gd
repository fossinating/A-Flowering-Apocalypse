class_name ScentWall
extends RefCounted
## A single straight wall that holds scent in, such as one a player builds.
## It goes from one end to the other on the ground; height doesn't matter.

var from := Vector3.ZERO
var to := Vector3.ZERO
var material := "wood" # one of ScentField.MATERIALS
var thickness := 0.1 # metres


func _init(p_from: Vector3, p_to: Vector3, p_material: String, p_thickness: float) -> void:
	from = p_from
	to = p_to
	material = p_material
	thickness = p_thickness


## Where a straight line from one place to another crosses it: once or not at all.
func crossings(line_from: Vector3, line_to: Vector3) -> Array[Crossing]:
	var a := Vector2(line_from.x, line_from.z)
	var b := Vector2(line_to.x, line_to.z)
	var hit: Variant = Geometry2D.segment_intersects_segment(a, b, Vector2(from.x, from.z), Vector2(to.x, to.z))
	if hit == null:
		return []
	return [Crossing.new(a.distance_to(hit) / a.distance_to(b), ScentField.through(material, thickness))]
