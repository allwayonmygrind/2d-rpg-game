extends RefCounted
## 플레이어의 전투 타이밍과 3D 공격 판정을 관리한다.

const Rules = preload("res://scripts/combat/combat_rules.gd")
const AttackMotion = preload("res://scripts/experiments/hybrid_attack_motion.gd")
const Fighter = preload("res://scripts/experiments/hybrid_fighter.gd")
const Monster = preload("res://scripts/experiments/hybrid_monster.gd")
const Space = preload("res://scripts/experiments/hybrid_combat_space.gd")
const SkillDefinition = preload("res://data/skills/skill_definition.gd")
const MeleeSkillEffect = preload("res://data/skills/melee_skill_effect.gd")
const Skills = preload("res://scripts/skills/character_skills.gd")
const PlayerInput = preload("res://scripts/game/player_input.gd")

const ATTACK_REACH := 2.25
# 기존 2D 기본 공격 사거리 74px와 3D 기본 공격 거리의 비율.
const WORLD_UNITS_PER_PIXEL := ATTACK_REACH / 74.0
const DODGE_SPEED_RATIO := 490.0 / 240.0
const DODGE_DURATION := 0.19
const DODGE_COOLDOWN := 0.65

signal result_changed(result: String)
signal sword_hit_completed
signal melee_impact(facing: Vector2, reach: float, half_angle: float, effect: MeleeSkillEffect)

var _actor: CharacterBody3D
var _camera: Camera3D
var _target: Monster
var _fighter: Fighter
var _skills: Skills
var _motion: AttackMotion
var _skill_id: StringName
var _training_effect: MeleeSkillEffect

var _cooldown := 0.0
var _skill_cooldown := 0.0
var _skill_swing := false
var _swing_facing := Vector2(0, -1)
var _attack_elapsed := -1.0
var _dodge_remaining := 0.0
var _dodge_cooldown := 0.0
var _dodge_direction := Vector2.ZERO


func _init(actor: CharacterBody3D, camera: Camera3D, target: Monster, fighter: Fighter,
		skills: Skills, motion: AttackMotion, skill: SkillDefinition) -> void:
	_actor = actor
	_camera = camera
	_target = target
	_fighter = fighter
	_skills = skills
	_motion = motion
	_skill_id = skill.skill_id
	_training_effect = skill.effects[0] as MeleeSkillEffect


func advance(delta: float, direction: Vector2, commands: PlayerInput) -> void:
	_cooldown = maxf(0.0, _cooldown - delta)
	_skill_cooldown = maxf(0.0, _skill_cooldown - delta)
	_update_aim(commands.click_position if commands.attack_pending else commands.mouse_position)
	_update_defense(delta, direction, commands)
	_advance_attack(delta)
	_handle_attack_requests(commands)


func horizontal_velocity(direction: Vector2, move_speed: float) -> Vector2:
	return _dodge_direction * move_speed * DODGE_SPEED_RATIO if _fighter.evading else direction * move_speed


func shown_facing() -> Vector2:
	return _swing_facing if _attack_elapsed >= 0.0 else _fighter.facing


func blocks_gathering() -> bool:
	return _attack_elapsed >= 0.0 or _fighter.evading or _fighter.guarding


func update_motion() -> void:
	_motion.show_pose(_attack_elapsed, _swing_facing)


func cancel_on_defeat() -> void:
	_dodge_cooldown = 0.0
	_cooldown = 0.0
	_skill_cooldown = 0.0
	cancel_actions()


func cancel_actions() -> void:
	_dodge_remaining = 0.0
	_fighter.evading = false
	_fighter.guarding = false
	_attack_elapsed = -1.0
	_motion.hide()


func _update_defense(delta: float, direction: Vector2, commands: PlayerInput) -> void:
	_dodge_remaining = maxf(0.0, _dodge_remaining - delta)
	_dodge_cooldown = maxf(0.0, _dodge_cooldown - delta)
	if commands.dodge_requested and _dodge_cooldown <= 0.0:
		_dodge_direction = direction if direction != Vector2.ZERO else _fighter.facing
		_dodge_remaining = DODGE_DURATION
		_dodge_cooldown = DODGE_COOLDOWN
		_attack_elapsed = -1.0
	commands.dodge_requested = false
	_fighter.evading = _dodge_remaining > 0.0
	_fighter.guarding = not _fighter.evading and _attack_elapsed < 0.0 and commands.guard_held()


func _update_aim(screen_point: Vector2) -> void:
	var plane := Plane(Vector3.UP, _actor.global_position.y + Space.HIT_HEIGHT.y)
	var origin := _camera.project_ray_origin(screen_point)
	var direction := _camera.project_ray_normal(screen_point)
	var point: Variant = plane.intersects_ray(origin, direction)
	if point != null:
		var offset := Space.horizontal(point - _actor.global_position)
		if not offset.is_zero_approx():
			_fighter.facing = offset.normalized()


func _handle_attack_requests(commands: PlayerInput) -> void:
	# 쿨타임은 각자 진행하고, 공격 모션은 한 번에 하나씩 재생한다.
	if _fighter.guarding or _fighter.evading:
		commands.attack_pending = false
		commands.clear_skill_request()
		return
	var skill_ready := is_zero_approx(_skill_cooldown)
	if not skill_ready:
		commands.skill_pending = false
	if _cooldown > 0.0:
		commands.attack_pending = false
	if _attack_elapsed >= 0.0:
		return
	if skill_ready and (commands.skill_pending or commands.skill_held):
		commands.skill_pending = false
		_update_aim(commands.mouse_position)
		if _skills.try_use_skill(_skill_id, 0, _begin_training_slash):
			return
	if _cooldown <= 0.0 and (commands.attack_pending or commands.attack_held()):
		if commands.attack_pending:
			_update_aim(commands.click_position)
		commands.attack_pending = false
		_start_attack(false)


func _begin_training_slash(_definition: SkillDefinition, _level: int) -> bool:
	if _training_effect == null:
		return false
	_start_attack(true)
	return true


func _start_attack(is_skill: bool) -> void:
	_skill_swing = is_skill
	if is_skill:
		_skill_cooldown = _training_effect.cooldown
	else:
		_cooldown = Rules.BASIC_INTERVAL
	_attack_elapsed = 0.0
	_swing_facing = _fighter.facing
	var trail_scale := _training_effect.reach * WORLD_UNITS_PER_PIXEL / ATTACK_REACH if is_skill else 1.0
	_motion.set_skill_style(is_skill, trail_scale)


func _advance_attack(delta: float) -> void:
	if _attack_elapsed < 0.0:
		return
	var previous_time := _attack_elapsed
	_attack_elapsed += delta
	if previous_time < AttackMotion.IMPACT_TIME and _attack_elapsed >= AttackMotion.IMPACT_TIME:
		_resolve_attack()
	if _attack_elapsed >= AttackMotion.DURATION:
		_attack_elapsed = -1.0


func _resolve_attack() -> void:
	var effect := _training_effect if _skill_swing else null
	var reach := ATTACK_REACH if effect == null else effect.reach * WORLD_UNITS_PER_PIXEL
	var half_angle := Rules.BASIC_HALF_ANGLE if effect == null else effect.half_angle
	var applied := _strike(Rules.BASIC_DAMAGE if effect == null else effect.damage, reach, half_angle)
	if effect != null:
		var experience := effect.hit_xp if applied > 0 else effect.practice_xp
		_skills.record_skill_experience(_skill_id, experience)
	if applied > 0:
		sword_hit_completed.emit()
	melee_impact.emit(_swing_facing, reach, half_angle, effect)


func _strike(damage: int, reach: float, half_angle: float) -> int:
	if not _target.fighter.is_alive():
		return 0
	var offset := Space.horizontal(_target.global_position - _actor.global_position)
	var minimum_dot := cos(deg_to_rad(half_angle))
	if not Rules.is_in_melee_arc(offset, _swing_facing, reach, minimum_dot):
		result_changed.emit("빗나감")
		return 0
	if not Space.clear_path(_actor, _target):
		result_changed.emit("엄폐로 차단됨")
		return 0
	var applied := _target.fighter.take_hit(damage, -offset.normalized())
	if applied > 0:
		result_changed.emit("적중" if _target.fighter.is_alive() else "쓰러짐")
	return applied
