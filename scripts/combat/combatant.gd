extends Node2D
## 플레이어와 몬스터가 공유하는 테스트용 근접 공격, 방어, 체력 처리.

const DefenseProfile = preload("res://scripts/combat/defense_profile.gd")
const Rules = preload("res://scripts/combat/combat_rules.gd")
const TARGET_GROUP := &"combatants"
const WORLD_MASK := 1

enum Team { PLAYER, MONSTER }
enum HitOutcome { DAMAGE, GUARDED, EVADED, NO_DAMAGE }

signal defeated
signal attacked
signal hit_resolved(applied: int, outcome: HitOutcome, hit_position: Vector2)

@export var team: Team = Team.PLAYER
@export_range(1, 1000) var max_health: int = 100
@export_range(1, 1000) var attack_damage: int = Rules.BASIC_DAMAGE
@export_range(1.0, 500.0) var attack_reach: float = 74.0
@export_range(0.05, 10.0) var attack_interval: float = Rules.BASIC_INTERVAL
@export_range(1.0, 180.0) var attack_half_angle: float = Rules.BASIC_HALF_ANGLE
@export var defense_profile: DefenseProfile

var health: int
var facing := Vector2.RIGHT
var guarding := false
var evading := false
var _attack_cooldown := 0.0
var _swing_time := 0.0
var _swing_direction := Vector2.RIGHT
var _swing_reach := 0.0
var _swing_half_angle := 0.0
var _swing_color := Color.TRANSPARENT
var _hit_flash := 0.0


func _ready() -> void:
	health = max_health
	add_to_group(TARGET_GROUP)


func _physics_process(delta: float) -> void:
	_attack_cooldown = maxf(_attack_cooldown - delta, 0.0)
	_swing_time = maxf(_swing_time - delta, 0.0)
	_hit_flash = maxf(_hit_flash - delta, 0.0)
	queue_redraw()


func is_alive() -> bool:
	return health > 0


func can_attack() -> bool:
	return is_alive() and not guarding and not evading and _attack_cooldown <= 0.0


func has_clear_path(point: Vector2) -> bool:
	var ray := PhysicsRayQueryParameters2D.create(global_position, point, WORLD_MASK)
	return get_world_2d().direct_space_state.intersect_ray(ray).is_empty()


func try_attack() -> bool:
	if not can_attack():
		return false

	_attack_cooldown = attack_interval
	perform_melee_swing(attack_damage, attack_reach, attack_half_angle)
	attacked.emit()
	return true


## 기본 공격과 스킬이 같은 판정을 사용한다. 실제 체력 감소가 있었는지 반환한다.
func perform_melee_swing(damage: int, reach: float, half_angle: float, color := Color.TRANSPARENT) -> bool:
	_swing_time = 0.14
	_swing_direction = facing
	_swing_reach = reach
	_swing_half_angle = deg_to_rad(half_angle)
	_swing_color = color
	var minimum_dot := cos(_swing_half_angle)
	var damaged_target := false
	for candidate in get_tree().get_nodes_in_group(TARGET_GROUP):
		var target := candidate as Node2D
		if target.team == team or not target.is_alive():
			continue
		var offset: Vector2 = target.global_position - global_position
		if not Rules.is_in_melee_arc(offset, facing, reach, minimum_dot):
			continue
		if has_clear_path(target.global_position):
			if target.take_hit(damage, global_position) > 0:
				damaged_target = true
	return damaged_target


func take_hit(amount: int, attacker_position: Vector2) -> int:
	if not is_alive() or amount < 0:
		return 0
	if amount == 0:
		hit_resolved.emit(0, HitOutcome.NO_DAMAGE, global_position)
		return 0
	if evading:
		hit_resolved.emit(0, HitOutcome.EVADED, global_position)
		return 0

	var damage := amount
	var guarded := false
	if defense_profile != null:
		var toward_attacker := global_position.direction_to(attacker_position)
		guarded = defense_profile.blocks_hit(guarding, facing, toward_attacker)
		damage = defense_profile.resolve_damage(amount, guarding, facing, toward_attacker)

	var applied := Rules.applied_damage(health, amount, damage)
	health -= applied
	_hit_flash = 0.12 if applied > 0 else 0.0
	var outcome := HitOutcome.DAMAGE if applied > 0 else HitOutcome.NO_DAMAGE
	if guarded:
		outcome = HitOutcome.GUARDED
	hit_resolved.emit(applied, outcome, global_position)
	if health == 0:
		defeated.emit()
	return applied


func restore_for_test() -> void:
	health = max_health
	guarding = false
	evading = false
	_attack_cooldown = 0.0
	_swing_time = 0.0
	_hit_flash = 0.0


func _draw() -> void:
	var bar := Rect2(-20, -31, 40, 5)
	draw_rect(bar, Color("#182027"))
	bar.size.x *= float(health) / max_health
	var health_color := Color("#78dcab") if team == Team.PLAYER else Color("#fa8c7c")
	draw_rect(bar, health_color)
	if not is_alive():
		return
	draw_line(facing * 10.0, facing * 25.0, Color("#f9e8bd"), 2.0, true)
	if guarding:
		draw_arc(Vector2.ZERO, 22.0, facing.angle() - 1.1, facing.angle() + 1.1, 16, Color("#8bd9f8"), 4.0, true)
	if evading or _hit_flash > 0.0:
		var outline := Color("#95dfff") if evading else Color("#ffb29f")
		draw_arc(Vector2.ZERO, 19.0, 0.0, TAU, 24, outline, 3.0, true)
	if _swing_time > 0.0:
		var swing_color := health_color if _swing_color.a == 0.0 else _swing_color
		draw_arc(Vector2.ZERO, _swing_reach, _swing_direction.angle() - _swing_half_angle,
			_swing_direction.angle() + _swing_half_angle, 24, swing_color, 4.0, true)
