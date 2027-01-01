extends GutTest
# The shape a building is given: how thick its walls are drawn, and what gets through.

const AT_HEIGHT := 1.0 # metres above the floor: above sills, below door tops


func _faces(template: BuildingTemplate) -> PackedVector3Array:
	var building := Building.new()
	building.template = template.id
	var body := BuildingMesh.build(building)
	var faces: PackedVector3Array = (body.get_child(1) as CollisionShape3D).shape.get_faces()
	body.free()
	return faces


# How far along a level line the shape is met, in metres from its start.
func _met(faces: PackedVector3Array, from: Vector2, to: Vector2) -> Array[float]:
	var found: Array[float] = []
	var a := Vector3(from.x, AT_HEIGHT, from.y)
	var b := Vector3(to.x, AT_HEIGHT, to.y)
	for i in range(0, faces.size(), 3):
		var hit: Variant = Geometry3D.segment_intersects_triangle(a, b, faces[i], faces[i + 1], faces[i + 2])
		if hit != null:
			found.append(a.distance_to(hit))
	found.sort()
	return found


func test_walls_are_drawn_as_thick_as_they_are() -> void:
	for template in BuildingTemplate.all():
		var faces := _faces(template)
		for wall in template.walls:
			if wall.opening != BuildingTemplate.Opening.NONE:
				continue
			var along := Vector2(1, 0) if wall.along_x else Vector2(0, 1)
			var middle := template.corner(wall.at) + along * 0.93 # off the tile's middle, where triangles meet
			var out := Vector2(along.y, along.x) * 0.6
			var met := _met(faces, middle - out, middle + out)
			var thick := template.thickness if wall.outside else ScentField.INSIDE_THICKNESS
			var where := "%s, wall at %s" % [template.id, wall.at]
			assert_gt(met.size(), 1, where)
			if met.size() > 1:
				assert_almost_eq(met[0], 0.6 - thick / 2, 0.005, where)
				assert_almost_eq(met[-1], 0.6 + thick / 2, 0.005, where)


func test_nothing_but_the_walls_sticks_out_and_corners_are_closed() -> void:
	for template in BuildingTemplate.all():
		var faces := _faces(template)
		var edge := template.extent() / 2 + Vector2.ONE * template.thickness / 2
		var furthest := Vector2.ZERO
		for point in faces:
			if point.y > -0.01 and point.y < 2.3: # above the ramps, below the signs
				furthest = furthest.max(Vector2(absf(point.x), absf(point.z)))
		assert_almost_eq(furthest, edge, Vector2.ONE * 0.001, template.id)
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
			var tip := corner * (edge - Vector2.ONE * template.thickness * 0.1)
			assert_gt(_met(faces, tip + Vector2(corner.x, 0), tip).size(), 0, "%s: corner %s" % [template.id, corner])


func test_doorways_stay_clear() -> void:
	for template in BuildingTemplate.all():
		var faces := _faces(template)
		for wall in template.walls:
			if wall.opening < BuildingTemplate.Opening.DOOR:
				continue
			var along := Vector2(1, 0) if wall.along_x else Vector2(0, 1)
			var out := Vector2(along.y, along.x) * 0.6
			var wide := 0.55 if wall.opening == BuildingTemplate.Opening.DOOR else 0.8
			for side: float in [-wide, 0.0, wide]:
				var middle := template.corner(wall.at) + along * (BuildingTemplate.TILE / 2 + side)
				assert_eq(_met(faces, middle - out, middle + out).size(), 0, "%s, doorway at %s" % [template.id, wall.at])


# A gate is 1.8 m wide, whatever the walls beside it are.
func test_wide_openings_are_no_wider_than_that() -> void:
	for template in BuildingTemplate.all():
		var faces := _faces(template)
		for wall in template.walls:
			if wall.opening != BuildingTemplate.Opening.GATE:
				continue
			var along := Vector2(1, 0) if wall.along_x else Vector2(0, 1)
			var out := Vector2(along.y, along.x) * 0.6
			for side: float in [-0.92, 0.92]:
				var middle := template.corner(wall.at) + along * (BuildingTemplate.TILE / 2 + side)
				assert_gt(_met(faces, middle - out, middle + out).size(), 0, "%s, gate at %s" % [template.id, wall.at])
