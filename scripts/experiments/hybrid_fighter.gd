extends RefCounted
## 3D 실험의 플레이어와 몬스터가 공유하는 좌표계 독립 피격 상태.

const Rules = preload("res://scripts/combat/combat_rules.gd")
const DefenseProfile = preload("res://scripts/combat/defense_profile.gd")

enum Outcome { DAMAGE, GUARDED, EVADED }

signal health_changed
signal hit_resolved(applied: int, outcome: Outcome)
signal defeated

var max_health: int:
	set(value):
		if max_health != value:
			max_health = value
			health_changed.emit()
var health: int:
	set(value):
		if health != value:
			health = value
			health_changed.emit()
var facing := Vector2(0, -1)
var guarding := false
var evading := false
var defense: DefenseProfile


func _init(capacity: int, profile: DefenseProfile = null) -> void:
	max_health = capacity
	health = capacity
	defense = profile


func is_alive() -> bool:
	return health > 0


func take_hit(amount: int, toward_attacker: Vector2) -> int:
	if not is_alive() or amount <= 0:
		return 0
	if evading:
		hit_resolved.emit(0, Outcome.EVADED)
		return 0
	var adjusted := amount
	var outcome := Outcome.DAMAGE
	if defense != null and defense.blocks_hit(guarding, facing, toward_attacker):
		adjusted = defense.resolve_damage(amount, guarding, facing, toward_attacker)
		outcome = Outcome.GUARDED
	var applied := Rules.applied_damage(health, amount, adjusted)
	health -= applied
	hit_resolved.emit(applied, outcome)
	if not is_alive():
		defeated.emit()
	return applied


func restore() -> void:
	restore_health(max_health)


func restore_health(saved_health: int) -> void:
	health = clampi(saved_health, 0, max_health)
	guarding = false
	evading = false
