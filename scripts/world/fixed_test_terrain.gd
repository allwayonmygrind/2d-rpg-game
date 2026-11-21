extends Node3D

const Geometry = preload("res://scripts/world/region_geometry.gd")


func open_east_gate(center_z: float, width: float) -> void:
	var wall: StaticBody3D = $East
	var trim: MeshInstance3D = $EastTrim
	var wall_mesh := $East/Mesh.mesh as BoxMesh
	var trim_mesh := trim.mesh as BoxMesh
	var wall_min := wall.position.z - wall_mesh.size.z * 0.5
	var wall_max := wall.position.z + wall_mesh.size.z * 0.5
	var opening_min := center_z - width * 0.5
	var opening_max := center_z + width * 0.5
	for span: Vector2 in [Vector2(wall_min, opening_min), Vector2(opening_max, wall_max)]:
		var z := (span.x + span.y) * 0.5
		var length := span.y - span.x
		Geometry.add_box(self, Vector3(wall.position.x, wall.position.y, z),
			Vector3(wall_mesh.size.x, wall_mesh.size.y, length), wall_mesh.material)
		Geometry.add_box(self, Vector3(trim.position.x, trim.position.y, z),
			Vector3(trim_mesh.size.x, trim_mesh.size.y, length), trim_mesh.material, false)
	remove_child(wall)
	wall.queue_free()
	remove_child(trim)
	trim.queue_free()
