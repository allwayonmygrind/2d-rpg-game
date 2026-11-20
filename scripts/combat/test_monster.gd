extends CharacterBody2D
## 테스트 월드의 몬스터 행동. 수치와 행동 타이밍은 모두 임시다.

const Combatant = preload("res://scripts/combat/combatant.gd")
enum State { IDLE, WANDER, ALERT, CHASE, ATTACK, RETURN, DEFEATED }

const PATROL_OFFSETS := [Vector2(65, 35), Vector2(0, 76), Vector2(-50, 25)]
const WALK_SPEED := 65.0
const CHASE_SPEED := 145.0
const DETECTION_RANGE := 240.0
const LOSE_RANGE := 340.0
const HOME_LIMIT := 440.0

@export var respawn_enabled := false
@export_range(0.1, 60.0, 0.1, "or_greater") var respawn_delay := 3.0

var state: State = State.IDLE
var detection_target: Combatant
var _target: Combatant
var _home: Vector2
var _wait := 0.6
var _patrol_index := 0

@onready var combat: Combatant = $Combat
@onready var _body: Polygon2D = $Body
@onready var _collision: CollisionShape2D = $CollisionShape2D
@onready var _respawn_timer: Timer = $RespawnTimer


func _ready() -> void:
	_home = global_position
	combat.defeated.connect(_on_defeated)
	_respawn_timer.timeout.connect(_respawn)


func _physics_process(delta: float) -> void:
	if state == State.DEFEATED:
		return
	velocity = Vector2.ZERO
	_wait -= delta

	var candidate := detection_target if state in [State.IDLE, State.WANDER] else _target
	var target_available := is_instance_valid(candidate) and candidate.is_alive()
	var distance := INF
	if target_available:
		distance = global_position.distance_to(candidate.global_position)

	if state in [State.ALERT, State.CHASE, State.ATTACK]:
		if distance > LOSE_RANGE or global_position.distance_to(_home) > HOME_LIMIT:
			_target = null
			_change_state(State.RETURN)
	elif state in [State.IDLE, State.WANDER]:
		if distance <= DETECTION_RANGE and combat.has_clear_path(candidate.global_position):
			_target = candidate
			_change_state(State.ALERT, 0.25)

	match state:
		State.IDLE:
			if _wait <= 0.0:
				_change_state(State.WANDER)
		State.WANDER:
			if _move_toward_point(_home + PATROL_OFFSETS[_patrol_index], WALK_SPEED):
				_patrol_index = (_patrol_index + 1) % PATROL_OFFSETS.size()
				_change_state(State.IDLE, 0.7)
		State.ALERT:
			_face(_target.global_position)
			if _wait <= 0.0:
				_change_state(State.CHASE)
		State.CHASE:
			_face(_target.global_position)
			if distance <= combat.attack_reach and combat.has_clear_path(_target.global_position):
				if combat.can_attack():
					_change_state(State.ATTACK, 0.34)
			else:
				velocity = combat.facing * CHASE_SPEED
		State.ATTACK:
			if _wait <= 0.0:
				combat.try_attack()
				_change_state(State.CHASE)
		State.RETURN:
			if _move_toward_point(_home, CHASE_SPEED):
				_change_state(State.IDLE, 0.6)
	move_and_slide()


func _face(point: Vector2) -> void:
	var direction := global_position.direction_to(point)
	if direction != Vector2.ZERO:
		combat.facing = direction


func _move_toward_point(point: Vector2, speed: float) -> bool:
	if global_position.distance_to(point) <= 5.0:
		return true
	_face(point)
	velocity = combat.facing * speed
	return false


func _change_state(next: State, wait: float = 0.0) -> void:
	state = next
	_wait = wait
	_body.color = Color("#de806e")
	if state == State.ALERT:
		_body.color = Color("#f9dc8d")
	elif state == State.ATTACK:
		_body.color = Color("#fff0c0")


func _on_defeated() -> void:
	if state == State.DEFEATED:
		return
	_change_state(State.DEFEATED)
	_target = null
	velocity = Vector2.ZERO
	_body.color = Color("#625662")
	_collision.set_deferred("disabled", true)
	if respawn_enabled:
		_respawn_timer.start(respawn_delay)


func _respawn() -> void:
	global_position = _home
	reset_physics_interpolation()
	velocity = Vector2.ZERO
	_patrol_index = 0
	combat.restore_for_test()
	combat.facing = Vector2.RIGHT
	_collision.set_deferred("disabled", false)
	_change_state(State.IDLE, 0.6)
