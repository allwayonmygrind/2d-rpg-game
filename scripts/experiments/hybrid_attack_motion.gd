extends Node3D
## 공격의 진행 시간을 받아 무기와 궤적만 표시한다.

const WINDUP_END := 0.075
const IMPACT_TIME := 0.125
const SWEEP_END := 0.175
const DURATION := 0.29
const SWEEP_ANGLE := 72.0

var _basic_trail: StandardMaterial3D
var _skill_trail: StandardMaterial3D

@onready var _weapon: Node3D = $Weapon
@onready var _trail: MeshInstance3D = $Trail


func _ready() -> void:
	_basic_trail = _trail.material_override as StandardMaterial3D
	_skill_trail = _basic_trail.duplicate() as StandardMaterial3D
	_skill_trail.albedo_color = Color(1.0, 0.66, 0.34, 0.78)
	var ribbon := ImmediateMesh.new()
	ribbon.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for segment in range(16):
		var start := lerpf(-55.0, 55.0, float(segment) / 16.0)
		var end := lerpf(-55.0, 55.0, float(segment + 1) / 16.0)
		var inner_start := _arc_point(start, 1.66)
		var outer_start := _arc_point(start, 2.11)
		var inner_end := _arc_point(end, 1.66)
		var outer_end := _arc_point(end, 2.11)
		for vertex in [inner_start, outer_start, outer_end, inner_start, outer_end, inner_end]:
			ribbon.surface_add_vertex(vertex)
	ribbon.surface_end()
	_trail.mesh = ribbon


func set_skill_style(is_skill: bool, reach_scale: float) -> void:
	_trail.material_override = _skill_trail if is_skill else _basic_trail
	_trail.scale = Vector3(reach_scale, 1.0, reach_scale)


func show_pose(elapsed: float, facing: Vector2) -> void:
	visible = elapsed >= 0.0 and elapsed < DURATION
	if not visible:
		return
	# 장면의 앞 방향(-Z)을 공격 시작 때의 XZ 조준 방향에 맞춘다.
	rotation.y = atan2(-facing.x, -facing.y)
	var angle: float
	if elapsed < WINDUP_END:
		angle = lerpf(-26.0, -SWEEP_ANGLE, elapsed / WINDUP_END)
	elif elapsed < SWEEP_END:
		angle = lerpf(-SWEEP_ANGLE, SWEEP_ANGLE, inverse_lerp(WINDUP_END, SWEEP_END, elapsed))
	else:
		angle = lerpf(SWEEP_ANGLE, 20.0, inverse_lerp(SWEEP_END, DURATION, elapsed))
	_weapon.rotation.y = deg_to_rad(angle)
	_trail.visible = elapsed >= IMPACT_TIME and elapsed < SWEEP_END


func _arc_point(angle: float, radius: float) -> Vector3:
	var radians := deg_to_rad(angle)
	return Vector3(-sin(radians), 0.0, -cos(radians)) * radius
