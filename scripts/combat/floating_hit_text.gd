extends Node2D
## 캔버스 좌표에서 피해 숫자를 띄우는 공통 연출.

const LIFETIME := 0.8
const LANES := [0.0, -68.0, 68.0]

var _next_slot := 0

## 다른 표시 유형도 같은 떠오르기와 페이드 애니메이션을 사용할 수 있다.
func show_feedback(message: String, color: Color, hit_position: Vector2) -> void:
	_show_popup(message, color, func(_popup: Label) -> Vector2: return hit_position)


func show_world_feedback(message: String, color: Color, camera: Camera3D, hit_position: Vector3) -> void:
	_show_popup(message, color, func(popup: Label) -> Vector2:
		popup.visible = camera.is_position_in_frustum(hit_position)
		return camera.unproject_position(hit_position))


func _show_popup(message: String, color: Color, project: Callable) -> void:
	var popup := Label.new()
	popup.text = message
	popup.mouse_filter = Control.MOUSE_FILTER_IGNORE
	popup.top_level = true
	popup.z_index = 10
	popup.add_theme_color_override("font_color", color)
	popup.add_theme_color_override("font_outline_color", Color("#191b23"))
	popup.add_theme_constant_override("outline_size", 5)
	popup.add_theme_font_size_override("font_size", 18)
	add_child(popup)

	# 연속 피격은 좌우와 높이를 번갈아 사용해 숫자가 겹치는 것을 줄인다.
	var lane: float = LANES[_next_slot % LANES.size()]
	var extra_height := 22.0 * floorf(float(_next_slot) / LANES.size())
	_next_slot = (_next_slot + 1) % (LANES.size() * 3)
	var label_width := popup.get_combined_minimum_size().x
	var offset := Vector2(lane - label_width * 0.5, -52.0 - extra_height)
	var move := func(rise: float): popup.global_position = project.call(popup) + offset - Vector2(0, rise)
	move.call(0.0)

	var animation := popup.create_tween().set_parallel()
	animation.tween_method(move, 0.0, 38.0, LIFETIME)
	animation.tween_property(popup, "modulate:a", 0.0, LIFETIME)
	animation.chain().tween_callback(popup.queue_free)
