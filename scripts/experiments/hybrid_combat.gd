extends "res://scripts/experiments/hybrid_world.gd"

const CharacterState = preload("res://scripts/character_state.gd")
const Rules = preload("res://scripts/combat/combat_rules.gd")
const PLAYER_DEFINITION = preload("res://data/default_character.tres")
const FloatingHitText = preload("res://scripts/combat/floating_hit_text.gd")
const AttackMotion = preload("res://scripts/experiments/hybrid_attack_motion.gd")
const Fighter = preload("res://scripts/experiments/hybrid_fighter.gd")
const Monster = preload("res://scripts/experiments/hybrid_monster.gd")
const Space = preload("res://scripts/experiments/hybrid_combat_space.gd")
const DefenseProfile = preload("res://scripts/combat/defense_profile.gd")
const SkillDefinition = preload("res://data/skills/skill_definition.gd")
const MeleeSkillEffect = preload("res://data/skills/melee_skill_effect.gd")
const TRAINING_SLASH = preload("res://data/skills/test_training_slash.tres")
const TrainingStation = preload("res://scripts/experiments/hybrid_training_station.gd")
const SkillPanel = preload("res://scripts/skills/skill_panel.gd")
const CharacterPanel = preload("res://scripts/character_panel.gd")

const TRAINING_SLASH_ACTION := &"training_slash"
const TRAINING_SLASH_REPEATS_WHILE_HELD := true
const ATTACK_REACH := 2.25
# 기존 2D 기본 공격 사거리 74px를 3D 실험 기본 공격 거리로 환산한다.
const WORLD_UNITS_PER_PIXEL := ATTACK_REACH / 74.0
const HIT_HEIGHT := Space.HIT_HEIGHT
const MONSTER_LAYER := 2
# 기존 2D 테스트 월드의 이동 대비 속도 배율을 3D 단위에 적용한다.
const DODGE_SPEED := MOVE_SPEED * (490.0 / 240.0)
const DODGE_DURATION := 0.19
const DODGE_COOLDOWN := 0.65
const RESPAWN_DELAY := 1.2

var character_state: CharacterState
var player_fighter := Fighter.new(100, DefenseProfile.new())
var _cooldown := 0.0
var _attack_pending := false
var _attack_pressed_on_panel := false
var _skill_pending := false
var _skill_held := false
var _training_requested := false
var _skill_cooldown := 0.0
var _training_effect: MeleeSkillEffect
var _skill_swing := false
var _click_position := Vector2.ZERO
var _mouse_position := Vector2.ZERO
var _swing_facing := Vector2(0, -1)
var _attack_elapsed := -1.0
var _dodge_remaining := 0.0
var _dodge_requested := false
var _dodge_cooldown := 0.0
var _dodge_direction := Vector2.ZERO
var _respawn_remaining := 0.0
var _spawn: Vector3

@onready var _monster: Monster = $Monster
@onready var _player_sprite: Sprite3D = $Actor/CharacterSprite
@onready var _guard_marker: MeshInstance3D = $GuardMarker
@onready var _aim_marker: MeshInstance3D = $AimMarker
@onready var _attack_motion: AttackMotion = $Actor/AttackMotion
@onready var _feedback: FloatingHitText = $HUD/HitText
@onready var _combat_status: Label = $HUD/Controls/CombatStatus
@onready var _skill_status: Label = $HUD/Controls/SkillStatus
@onready var _training_station: TrainingStation = $TrainingStation
@onready var _skill_panel: SkillPanel = $HUD/SkillPanel
@onready var _character_panel: CharacterPanel = $HUD/CharacterPanel


func _ready() -> void:
	_angle_index = 1
	super._ready()
	_mouse_position = get_viewport().get_mouse_position()
	character_state = CharacterState.new(PLAYER_DEFINITION)
	_skill_panel.bind_skills(character_state.skills)
	_character_panel.bind_character(character_state)
	_training_effect = TRAINING_SLASH.effects[0] as MeleeSkillEffect
	character_state.skills.changed.connect(_update_skill_status)
	_update_skill_status()
	_spawn = actor.global_position
	actor.collision_mask |= MONSTER_LAYER
	var monster_sprite := _player_sprite.duplicate() as Sprite3D
	monster_sprite.modulate = Color("#ff8277")
	_monster.add_child(monster_sprite)
	_monster.sprite = monster_sprite
	_monster.target = actor
	_monster.target_fighter = player_fighter
	_monster.fighter.hit_resolved.connect(_show_hit.bind(_monster))
	_monster.respawned.connect(_update_status)
	player_fighter.hit_resolved.connect(_show_hit.bind(actor))
	player_fighter.defeated.connect(_on_player_defeated)
	get_window().focus_exited.connect(_clear_skill_input)
	$HUD/Controls/Guide.text = "WASD 이동  ·  좌클릭 공격  ·  우클릭 방어\nSpace 회피  ·  V 카메라 각도  ·  J 스킬창  ·  K 상태창"
	_update_status()


func _physics_process(delta: float) -> void:
	if not player_fighter.is_alive():
		_respawn_remaining -= delta
		if _respawn_remaining <= 0.0:
			actor.global_position = _spawn
			actor.reset_physics_interpolation()
			player_fighter.restore()
			_player_sprite.modulate = Color.WHITE
			_aim_marker.show()
			_follow_actor()
			_update_status()
		return

	_cooldown = maxf(0.0, _cooldown - delta)
	_skill_cooldown = maxf(0.0, _skill_cooldown - delta)
	# 클릭 당시의 화면 위치를 해당 물리 프레임의 카메라로 변환한다.
	var screen_point := _click_position if _attack_pending else _mouse_position
	_update_aim(screen_point)
	var direction := Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
	_update_defense(delta, direction)
	_advance_attack(delta)
	_handle_attack_requests()
	var movement := _dodge_direction * DODGE_SPEED if player_fighter.evading else direction * MOVE_SPEED
	_move_actor(movement, delta)
	_update_training()
	var shown_facing := _swing_facing if _attack_elapsed >= 0.0 else player_fighter.facing
	_aim_marker.global_position = actor.global_position + Vector3(shown_facing.x, 0.08, shown_facing.y) * 0.88
	_attack_motion.show_pose(_attack_elapsed, _swing_facing)
	_guard_marker.visible = player_fighter.guarding
	_guard_marker.global_position = actor.global_position + Vector3(shown_facing.x * 0.72, 0.58, shown_facing.y * 0.72)
	_guard_marker.rotation.y = atan2(-shown_facing.x, -shown_facing.y)
	_player_sprite.modulate = Color("#9be8ff") if player_fighter.evading else Color.WHITE


func _update_defense(delta: float, direction: Vector2) -> void:
	_dodge_remaining = maxf(0.0, _dodge_remaining - delta)
	_dodge_cooldown = maxf(0.0, _dodge_cooldown - delta)
	if _dodge_requested and _dodge_cooldown <= 0.0:
		_dodge_direction = direction if direction != Vector2.ZERO else player_fighter.facing
		_dodge_remaining = DODGE_DURATION
		_dodge_cooldown = DODGE_COOLDOWN
		_attack_elapsed = -1.0
	_dodge_requested = false
	player_fighter.evading = _dodge_remaining > 0.0
	player_fighter.guarding = not player_fighter.evading and _attack_elapsed < 0.0 and Input.is_action_pressed(&"combat_guard")


func _input(event: InputEvent) -> void:
	# UI가 키 해제를 소비해도 반복은 즉시 해제한다. 짧은 탭의 1회 요청은 남긴다.
	if event.is_action_released(TRAINING_SLASH_ACTION):
		_skill_held = false
	if event is InputEventMouse:
		_mouse_position = event.position
	if event is InputEventMouseButton and event.is_action(&"basic_attack"):
		# GUI가 클릭을 소비해도 누름의 시작 위치와 해제를 추적한다.
		_attack_pressed_on_panel = event.pressed and _is_over_panel(event.position)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_skill_panel"):
		_skill_panel.visible = not _skill_panel.visible
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed(&"toggle_character_panel"):
		_character_panel.visible = not _character_panel.visible
		get_viewport().set_input_as_handled()
		return
	if not player_fighter.is_alive():
		return
	if event.is_action_pressed(&"combat_dodge"):
		_dodge_requested = true
	elif event.is_action_pressed(TRAINING_SLASH_ACTION):
		if character_state.skills.has_skill(TRAINING_SLASH.skill_id) and not player_fighter.evading and not _dodge_requested and not Input.is_action_pressed(&"combat_guard"):
			_skill_pending = true
			_skill_held = TRAINING_SLASH_REPEATS_WHILE_HELD
	elif event.is_action_pressed(&"train_skill"):
		_training_requested = true
	elif event is InputEventMouseButton and event.is_action_pressed(&"basic_attack") and not _attack_pressed_on_panel:
		_click_position = event.position
		_attack_pending = true


func _is_over_panel(point: Vector2) -> bool:
	return (_skill_panel.visible and _skill_panel.get_global_rect().has_point(point)) or \
		(_character_panel.visible and _character_panel.get_global_rect().has_point(point))


func _update_training() -> void:
	var skills := character_state.skills
	var can_train := not skills.has_skill(TRAINING_SLASH.skill_id) and _training_station.can_reach(actor)
	if can_train and _training_requested:
		_training_station.train(skills)
	_training_requested = false
	_training_station.prompt.visible = can_train and not skills.has_skill(TRAINING_SLASH.skill_id)


func _update_aim(screen_point: Vector2) -> void:
	var plane := Plane(Vector3.UP, actor.global_position.y + HIT_HEIGHT.y)
	var origin := camera.project_ray_origin(screen_point)
	var direction := camera.project_ray_normal(screen_point)
	var point: Variant = plane.intersects_ray(origin, direction)
	if point != null:
		var offset := _horizontal_offset(point)
		if not offset.is_zero_approx():
			player_fighter.facing = offset.normalized()


func _handle_attack_requests() -> void:
	# 각 입력은 자체 재사용 대기시간을 따르며, 모션만 한 번에 하나씩 재생한다.
	if player_fighter.guarding or player_fighter.evading:
		_attack_pending = false
		_clear_skill_input()
		return
	var skill_ready := is_zero_approx(_skill_cooldown)
	if not skill_ready:
		_skill_pending = false
	if _cooldown > 0.0:
		_attack_pending = false
	if _attack_elapsed >= 0.0:
		return
	if skill_ready and (_skill_pending or _skill_held):
		_skill_pending = false
		_update_aim(_mouse_position)
		# 실제 적중 결과로 XP를 결정하므로 시작 시에는 XP를 주지 않는다.
		if character_state.skills.try_use_skill(TRAINING_SLASH.skill_id, 0, _begin_training_slash):
			return
	var holding_attack := Input.is_action_pressed(&"basic_attack") and not _attack_pressed_on_panel and not _is_over_panel(_mouse_position)
	if _cooldown <= 0.0 and (_attack_pending or holding_attack):
		if _attack_pending:
			_update_aim(_click_position)
		_attack_pending = false
		_start_attack(false)


func _clear_skill_input() -> void:
	_skill_pending = false
	_skill_held = false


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
	_swing_facing = player_fighter.facing
	var trail_scale := _training_effect.reach * WORLD_UNITS_PER_PIXEL / ATTACK_REACH if is_skill else 1.0
	_attack_motion.set_skill_style(is_skill, trail_scale)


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
	if _skill_swing:
		var damage := _strike(_training_effect.damage, _training_effect.reach * WORLD_UNITS_PER_PIXEL, _training_effect.half_angle)
		var experience := _training_effect.hit_xp if damage > 0 else _training_effect.practice_xp
		character_state.skills.record_skill_experience(TRAINING_SLASH.skill_id, experience)
	else:
		_strike(Rules.BASIC_DAMAGE, ATTACK_REACH, Rules.BASIC_HALF_ANGLE)


func _strike(damage: int, reach: float, half_angle: float) -> int:
	if not _monster.fighter.is_alive():
		return 0
	var offset := _horizontal_offset(_monster.global_position)
	var minimum_dot := cos(deg_to_rad(half_angle))
	if not Rules.is_in_melee_arc(offset, _swing_facing, reach, minimum_dot):
		_update_status("빗나감")
		return 0
	if not Space.clear_path(actor, _monster):
		_update_status("엄폐로 차단됨")
		return 0

	var applied := _monster.fighter.take_hit(damage, -offset.normalized())
	if applied > 0:
		_update_status("적중" if _monster.fighter.is_alive() else "쓰러짐")
	return applied


func _show_hit(applied: int, outcome: Fighter.Outcome, body: CharacterBody3D) -> void:
	var message := str(applied)
	var color := Color("#ff9a88")
	if outcome == Fighter.Outcome.GUARDED:
		message = "방어 %d" % applied
		color = Color("#ffe08a")
	elif outcome == Fighter.Outcome.EVADED:
		message = "회피"
		color = Color("#aceaff")
	_feedback.show_feedback(message, color, camera.unproject_position(body.global_position + HIT_HEIGHT))
	_update_status()


func _on_player_defeated() -> void:
	_respawn_remaining = RESPAWN_DELAY
	_dodge_remaining = 0.0
	_dodge_requested = false
	_dodge_cooldown = 0.0
	_cooldown = 0.0
	_skill_cooldown = 0.0
	_clear_skill_input()
	_training_requested = false
	_attack_elapsed = -1.0
	_attack_pending = false
	actor.velocity = Vector3.ZERO
	_attack_motion.hide()
	_guard_marker.hide()
	_aim_marker.hide()
	_training_station.prompt.hide()
	_player_sprite.modulate = Color("#625662")


func _horizontal_offset(point: Vector3) -> Vector2:
	return Space.horizontal(point - actor.global_position)


func _update_status(result := "") -> void:
	_combat_status.text = "플레이어 HP  %d / %d  ·  몬스터 HP  %d / %d" % [
		player_fighter.health, player_fighter.max_health, _monster.fighter.health, _monster.fighter.max_health,
	]
	if not result.is_empty():
		_combat_status.text += "  ·  " + result


func _update_skill_status() -> void:
	var skills := character_state.skills
	var id: StringName = TRAINING_SLASH.skill_id
	if not skills.has_skill(id):
		_skill_status.text = "%s 학습  %d / %d  ·  왼쪽 훈련대" % [
			TRAINING_SLASH.display_name, skills.get_learning_progress(id), TRAINING_SLASH.required_learning_progress,
		]
		return
	var categories := PackedStringArray([
		"%s %d XP" % [TRAINING_SLASH.field, skills.get_field_experience(TRAINING_SLASH.field)],
		"%s %d XP" % [TRAINING_SLASH.subfield, skills.get_subfield_experience(TRAINING_SLASH.field, TRAINING_SLASH.subfield)],
	])
	var functions := PackedStringArray()
	for category in TRAINING_SLASH.functions:
		functions.append("%s %d XP" % [category, skills.get_function_experience(category)])
	_skill_status.text = "Q %s  ·  Lv.%d  ·  누적 %d XP\n%s\n%s" % [
		TRAINING_SLASH.display_name, skills.get_skill_level(id), skills.get_skill_experience(id),
		"  ·  ".join(categories), "  ·  ".join(functions),
	]
