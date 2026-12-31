@tool
class_name Block
extends StaticBody3D
## A solid box for test maps. Unlike a CSG box, zombies' paths can be worked out
## around it in a headless run too, straight away.

@export var size := Vector3.ONE:
	set(value):
		size = value
		_mesh.size = value
		_shape.size = value
@export var material: Material:
	set(value):
		material = value
		_mesh.material = value

var _mesh := BoxMesh.new()
var _shape := BoxShape3D.new()


func _init() -> void:
	var visual := MeshInstance3D.new()
	visual.mesh = _mesh
	add_child(visual)
	var collision := CollisionShape3D.new()
	collision.shape = _shape
	add_child(collision)
