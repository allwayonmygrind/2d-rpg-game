extends Node3D
## 레이아웃을 받아 평지, 외곽과 장애물의 메시·충돌을 구성한다.

const Geometry = preload("res://scripts/world/region_geometry.gd")
const Layout = preload("res://scripts/world/region_layout.gd")

const FENCE_HEIGHT := 0.65
const FENCE_THICKNESS := 0.38

var obstacle_bodies: Array[StaticBody3D] = []


func build(bounds: Rect2, obstacles: PackedVector3Array, corridor_z: float, corridor_width: float) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	obstacle_bodies.clear()
	var center := bounds.get_center()
	var floor_material := _material(Color("#5c6254"))
	var path_material := _material(Color("#8a7d5d"))
	var fence_material := _material(Color("#414a43"))
	var rock_material := _material(Color("#7c8071"))
	var cap_material := _material(Color("#9c9e83"))

	Geometry.add_box(self, Vector3(center.x, -0.32, center.y),
		Vector3(bounds.size.x, 0.64, bounds.size.y), floor_material)
	Geometry.add_box(self, Vector3(center.x, 0.005, corridor_z),
		Vector3(bounds.size.x, 0.01, corridor_width), path_material, false)

	var fence_y := FENCE_HEIGHT * 0.5
	var edge_inset := FENCE_THICKNESS * 0.5
	for z in [bounds.position.y + edge_inset, bounds.end.y - edge_inset]:
		Geometry.add_box(self, Vector3(center.x, fence_y, z),
			Vector3(bounds.size.x, FENCE_HEIGHT, FENCE_THICKNESS), fence_material)
	Geometry.add_box(self, Vector3(bounds.end.x - edge_inset, fence_y, center.y),
		Vector3(FENCE_THICKNESS, FENCE_HEIGHT, bounds.size.y), fence_material)

	for obstacle in obstacles:
		obstacle_bodies.append(Geometry.add_box(self, obstacle, Layout.OBSTACLE_SIZE, rock_material))
		Geometry.add_box(self, obstacle + Vector3.UP * 0.38,
			Vector3(0.62, 0.11, 0.62), cap_material, false)


func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.9
	return material
