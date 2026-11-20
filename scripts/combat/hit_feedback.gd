extends Node2D
## 피격 결과를 받아 월드 좌표에 독립적인 텍스트를 띄운다.

const Combatant = preload("res://scripts/combat/combatant.gd")
const LIFETIME := 0.8
const LANES := [0.0, -68.0, 68.0]

var _next_slot := 0


func _ready() -> void:
	var combat := get_parent() as Combatant
	combat.hit_resolved.connect(_on_hit_resolved)


func _on_hit_resolved(applied: int, outcome: Combatant.HitOutcome, hit_position: Vector2) -> void:
	match outcome:
		Combatant.HitOutcome.EVADED:
			show_feedback("회피", Color("#aceaff"), hit_position)
		Combatant.HitOutcome.GUARDED:
			show_feedback("방어 %d" % applied, Color("#ffe08a"), hit_position)
		Combatant.HitOutcome.NO_DAMAGE:
			show_feedback("피해 0", Color("#d6dbe2"), hit_position)
		Combatant.HitOutcome.DAMAGE:
			show_feedback(str(applied), Color("#ff9a88"), hit_position)


## 다른 표시 유형도 같은 떠오르기와 페이드 애니메이션을 사용할 수 있다.
func show_feedback(message: String, color: Color, hit_position: Vector2) -> void:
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
	popup.global_position = hit_position + Vector2(lane - label_width * 0.5, -52.0 - extra_height)

	var animation := popup.create_tween().set_parallel()
	animation.tween_property(popup, "global_position", popup.global_position + Vector2(0, -38), LIFETIME)
	animation.tween_property(popup, "modulate:a", 0.0, LIFETIME)
	animation.chain().tween_callback(popup.queue_free)
