extends CharacterBody2D

const Definition = preload("res://data/character_definition.gd")
const CharacterState = preload("res://scripts/character_state.gd")
const Combatant = preload("res://scripts/combat/combatant.gd")
const SkillDefinitionData = preload("res://data/skills/skill_definition.gd")
const MeleeSkillEffect = preload("res://data/skills/melee_skill_effect.gd")

signal training_slash_used

# 테스트 월드용 회피 및 부활 설정.
const DODGE_SPEED := 490.0
const DODGE_DURATION := 0.19
const DODGE_COOLDOWN := 0.65
const RESPAWN_DELAY := 1.2

@export var move_speed: float = 240.0
@export var character_definition: Definition
@export var training_slash: SkillDefinitionData

var character_state: CharacterState
var _spawn_position: Vector2
var _respawn_time := 0.0
var _dodge_time := 0.0
var _dodge_cooldown := 0.0
var _dodge_direction := Vector2.ZERO
var _attack_queued := false
var _training_slash_requested := false
var _training_slash_cooldown := 0.0

@onready var combat: Combatant = $Combat
@onready var _body: Polygon2D = $Body
@onready var _body_color: Color = _body.color


func _ready() -> void:
	character_state = CharacterState.new(character_definition)
	if training_slash != null:
		character_state.skills.try_acquire(training_slash)
	_spawn_position = global_position
	combat.defeated.connect(_on_defeated)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"basic_attack") and combat.is_alive():
		# 빠르게 눌렀다 떼어도 다음 물리 프레임에서 한 번 처리한다.
		_attack_queued = true
	if event.is_action_pressed(&"training_slash") and combat.is_alive():
		_training_slash_requested = true


func _physics_process(delta: float) -> void:
	if not combat.is_alive():
		_respawn_time -= delta
		if _respawn_time <= 0.0:
			global_position = _spawn_position
			reset_physics_interpolation()
			combat.restore_for_test()
			_body.color = _body_color
		return

	# get_vector limits the input length to 1, so diagonals stay at the same speed.
	var direction := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var aim := global_position.direction_to(get_global_mouse_position())
	if aim != Vector2.ZERO:
		combat.facing = aim

	_dodge_time = maxf(_dodge_time - delta, 0.0)
	_dodge_cooldown = maxf(_dodge_cooldown - delta, 0.0)
	_training_slash_cooldown = maxf(_training_slash_cooldown - delta, 0.0)
	if Input.is_action_just_pressed(&"combat_dodge") and _dodge_cooldown <= 0.0:
		_dodge_direction = direction if direction != Vector2.ZERO else combat.facing
		_dodge_time = DODGE_DURATION
		_dodge_cooldown = DODGE_COOLDOWN

	combat.evading = _dodge_time > 0.0
	combat.guarding = not combat.evading and Input.is_action_pressed(&"combat_guard")
	# 스킬 목록을 클릭하거나 스크롤할 때는 누르고 있는 마우스로 공격하지 않는다.
	var holding_attack := Input.is_action_pressed(&"basic_attack") and get_viewport().gui_get_hovered_control() == null
	if combat.evading or combat.guarding:
		_attack_queued = false
	elif _attack_queued or holding_attack:
		if combat.try_attack():
			_attack_queued = false

	if _training_slash_requested:
		_training_slash_requested = false
		if training_slash != null and _training_slash_cooldown <= 0.0 and not combat.evading and not combat.guarding:
			character_state.skills.try_use_skill(training_slash.skill_id, 0, _apply_training_slash)

	velocity = _dodge_direction * DODGE_SPEED if combat.evading else direction * move_speed
	move_and_slide()


func _on_defeated() -> void:
	_respawn_time = RESPAWN_DELAY
	_dodge_time = 0.0
	_dodge_cooldown = 0.0
	_attack_queued = false
	_training_slash_requested = false
	_training_slash_cooldown = 0.0
	velocity = Vector2.ZERO
	combat.guarding = false
	_body.color = Color("#625662")


func _apply_training_slash(definition: SkillDefinitionData, _level: int) -> bool:
	if definition.effects.is_empty():
		return false
	var melee := definition.effects[0] as MeleeSkillEffect
	if melee == null:
		return false
	_training_slash_cooldown = melee.cooldown
	var hit := combat.perform_melee_swing(melee.damage, melee.reach, melee.half_angle, Color("#9cdcff"))
	var experience := melee.hit_xp if hit else melee.practice_xp
	character_state.skills.record_skill_experience(definition.skill_id, experience)
	training_slash_used.emit()
	return true
