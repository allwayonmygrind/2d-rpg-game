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

var state: State = State.IDLE
var target: Combatant
var _home: Vector2
var _wait := 0.6
var _patrol_index := 0

@onready var combat: Combatant = $Combat
@onready var _body: Polygon2D = $Body


func _ready() -> void:
	_home = global_position
	combat.defeated.connect(_on_defeated)


func _physics_process(delta: float) -> void:
	if state == State.DEFEATED:
		return
	velocity = Vector2.ZERO
	_wait -= delta

	var target_available := is_instance_valid(target) and target.is_alive()
	var distance := INF
	if target_available:
		distance = global_position.distance_to(target.global_position)

	if state in [State.ALERT, State.CHASE, State.ATTACK]:
		if distance > LOSE_RANGE or global_position.distance_to(_home) > HOME_LIMIT:
			_change_state(State.RETURN)
	elif state in [State.IDLE, State.WANDER]:
		if distance <= DETECTION_RANGE and combat.has_clear_path(target.global_position):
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
			_face(target.global_position)
			if _wait <= 0.0:
				_change_state(State.CHASE)
		State.CHASE:
			_face(target.global_position)
			if distance <= combat.attack_reach and combat.has_clear_path(target.global_position):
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
	_change_state(State.DEFEATED)
	velocity = Vector2.ZERO
	_body.color = Color("#625662")
	$CollisionShape2D.set_deferred("disabled", true)
