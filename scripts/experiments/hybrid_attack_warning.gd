extends MeshInstance3D
## 공격 범위를 3D 월드 레이어에서 자른 뒤, 깊이 테스트가 켜진 부채꼴로 그린다.

const Space = preload("res://scripts/experiments/hybrid_combat_space.gd")
const SEGMENTS := 16

var _warning_mesh := ImmediateMesh.new()


func begin(source: CharacterBody3D, target: CharacterBody3D, facing: Vector2, reach: float, half_angle: float) -> void:
	var origin := source.global_position + Space.HIT_HEIGHT
	var exclude: Array[RID] = [source.get_rid(), target.get_rid()]
	var rim: Array[Vector3] = []
	for index in range(SEGMENTS + 1):
		var angle := lerpf(-half_angle, half_angle, float(index) / SEGMENTS)
		var direction := facing.rotated(deg_to_rad(angle))
		var endpoint := origin + Vector3(direction.x, 0.0, direction.y) * reach
		var obstruction := Space.trace_world(source, endpoint, exclude)
		if not obstruction.is_empty():
			endpoint = obstruction.position
		rim.append(endpoint - origin)

	_warning_mesh.clear_surfaces()
	_warning_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for index in range(SEGMENTS):
		_triangle(Vector3.ZERO, rim[index], rim[index + 1], Color(1.0, 0.52, 0.22, 0.32))
	var tip := rim[SEGMENTS >> 1] * 0.93
	var side := Vector3(-facing.y, 0, facing.x) * 0.10 * tip.length() / reach
	var tail := tip * 0.55
	var lift := Vector3.UP * 0.008
	_triangle(tip + lift, tail - side + lift, tail + side + lift, Color(1.0, 0.78, 0.43, 0.95))
	_warning_mesh.surface_end()
	mesh = _warning_mesh
	show()


func _triangle(a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	for vertex in [a, b, c]:
		_warning_mesh.surface_set_color(color)
		_warning_mesh.surface_add_vertex(vertex)
