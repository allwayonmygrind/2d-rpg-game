extends RefCounted
## 테스트 월드의 박스형 메시와 충돌 크기를 같은 값으로 설정한다.


static func add_box(parent: Node3D, center: Vector3, size: Vector3,
		material: Material, solid: bool = true) -> StaticBody3D:
	var visual := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	box.material = material
	visual.mesh = box
	if not solid:
		visual.position = center
		parent.add_child(visual)
		return null

	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = center
	parent.add_child(body)
	body.add_child(visual)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	return body
