extends "res://scripts/combat/floating_hit_text.gd"
## 피격 결과를 받아 월드 좌표에 독립적인 텍스트를 띄운다.

const Combatant = preload("res://scripts/combat/combatant.gd")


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
