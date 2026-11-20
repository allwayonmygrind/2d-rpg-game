extends CharacterBody2D

const Definition = preload("res://data/character_definition.gd")
const CharacterState = preload("res://scripts/character_state.gd")
const Combatant = preload("res://scripts/combat/combatant.gd")

# 테스트 월드용 회피 및 부활 설정.
const DODGE_SPEED := 490.0
const DODGE_DURATION := 0.19
const DODGE_COOLDOWN := 0.65
const RESPAWN_DELAY := 1.2

@export var move_speed: float = 240.0
@export var character_definition: Definition

var character_state: CharacterState
var _spawn_position: Vector2
var _respawn_time := 0.0
var _dodge_time := 0.0
var _dodge_cooldown := 0.0
var _dodge_direction := Vector2.ZERO
var _attack_queued := false

@onready var combat: Combatant = $Combat
@onready var _body: Polygon2D = $Body
@onready var _body_color: Color = _body.color


func _ready() -> void:
	character_state = CharacterState.new(character_definition)
	_spawn_position = global_position
	combat.defeated.connect(_on_defeated)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"basic_attack") and combat.is_alive():
		# 빠르게 눌렀다 떼어도 다음 물리 프레임에서 한 번 처리한다.
		_attack_queued = true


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
	if Input.is_action_just_pressed(&"combat_dodge") and _dodge_cooldown <= 0.0:
		_dodge_direction = direction if direction != Vector2.ZERO else combat.facing
		_dodge_time = DODGE_DURATION
		_dodge_cooldown = DODGE_COOLDOWN

	combat.evading = _dodge_time > 0.0
	combat.guarding = not combat.evading and Input.is_action_pressed(&"combat_guard")
	if combat.evading or combat.guarding:
		_attack_queued = false
	elif _attack_queued or Input.is_action_pressed(&"basic_attack"):
		if combat.try_attack():
			_attack_queued = false

	velocity = _dodge_direction * DODGE_SPEED if combat.evading else direction * move_speed
	move_and_slide()


func _on_defeated() -> void:
	_respawn_time = RESPAWN_DELAY
	_dodge_time = 0.0
	_dodge_cooldown = 0.0
	_attack_queued = false
	velocity = Vector2.ZERO
	combat.guarding = false
	_body.color = Color("#625662")
