extends CharacterBody3D
## 기존 2D 테스트 몬스터의 상태 흐름을 3D 이동과 시야에 맞춘다.

const Fighter = preload("res://scripts/experiments/hybrid_fighter.gd")
const Space = preload("res://scripts/experiments/hybrid_combat_space.gd")
const Rules = preload("res://scripts/combat/combat_rules.gd")
const AttackWarning = preload("res://scripts/experiments/hybrid_attack_warning.gd")
const SaveValues = preload("res://scripts/save/save_values.gd")

enum State { IDLE, WANDER, ALERT, CHASE, ATTACK, RETURN, DEFEATED }

const DETECTION_RANGE := 4.6
const LOSE_RANGE := 6.5
const HOME_LIMIT := 8.4
const ATTACK_REACH := 1.15
const ATTACK_HALF_ANGLE := 55.0
const ATTACK_DAMAGE := 18
const ATTACK_INTERVAL := 0.8
const WINDUP := 0.34
const WALK_SPEED := 1.25
const CHASE_SPEED := 2.8
const RESPAWN_DELAY := 3.0
const PATROL_OFFSETS := [Vector3(0.8, 0, 0.65), Vector3(0, 0, 1.25), Vector3(-0.75, 0, 0.6)]

signal respawned

@export var save_id: String

var fighter := Fighter.new(300)
var state := State.IDLE
var target: CharacterBody3D
var target_fighter: Fighter
var sprite: Sprite3D
var _home: Vector3
var _wait := 0.6
var _cooldown := 0.0
var _patrol_index := 0
var _return_points: Array[Vector3] = []

@onready var _collision: CollisionShape3D = $Collision
@onready var _attack_warning: AttackWarning = $AttackWarning


func _ready() -> void:
	_home = global_position
	fighter.defeated.connect(_on_defeated)


func _physics_process(delta: float) -> void:
	_wait -= delta
	if state == State.DEFEATED:
		if _wait <= 0.0:
			_respawn()
		return

	_cooldown = maxf(0.0, _cooldown - delta)
	velocity.x = 0.0
	velocity.z = 0.0
	velocity.y -= 12.0 * delta

	var distance := INF
	if is_instance_valid(target) and target_fighter != null and target_fighter.is_alive():
		distance = global_position.distance_to(target.global_position)

	match state:
		State.IDLE, State.WANDER:
			if distance <= DETECTION_RANGE and Space.clear_path(self, target):
				_return_points = [_home, global_position]
				_face(target.global_position)
				_set_state(State.ALERT, 0.25)
			elif state == State.IDLE and _wait <= 0.0:
				_set_state(State.WANDER)
			elif state == State.WANDER and _move_toward_point(_home + PATROL_OFFSETS[_patrol_index], WALK_SPEED):
				_advance_patrol()
		State.ALERT, State.CHASE, State.ATTACK:
			if distance > LOSE_RANGE or global_position.distance_to(_home) > HOME_LIMIT or not Space.clear_path(self, target):
				_set_state(State.RETURN)
			else:
				_pursue(distance)
		State.RETURN:
			if not _return_points.is_empty() and _move_toward_point(_return_points.back(), CHASE_SPEED):
				_return_points.pop_back()
			if _return_points.is_empty():
				_set_state(State.IDLE, 0.6)

	var previous := global_position
	var is_moving_to_target := state == State.CHASE and (velocity.x != 0.0 or velocity.z != 0.0)
	move_and_slide()
	var horizontal_motion := Space.horizontal(global_position - previous)
	if is_moving_to_target and horizontal_motion.length() < CHASE_SPEED * delta * 0.45:
		# 캡슐이 모서리에 막힐 수 있다. 벽을 밀어붙이는 대신 복귀한다.
		_set_state(State.RETURN)


func _pursue(distance: float) -> void:
	match state:
		State.ALERT:
			if _wait <= 0.0:
				_set_state(State.CHASE)
		State.CHASE:
			_face(target.global_position)
			if distance <= ATTACK_REACH:
				if _cooldown <= 0.0:
					_set_state(State.ATTACK, WINDUP)
			else:
				# 지나온 지점으로 되돌아가면 새 경로 탐색 없이 모서리를 돌아갈 수 있다.
				if Space.horizontal(global_position - _return_points.back()).length_squared() >= 0.25:
					_return_points.append(global_position)
				_move_toward_point(target.global_position, CHASE_SPEED)
		State.ATTACK:
			if _wait > 0.0:
				return
			_cooldown = ATTACK_INTERVAL
			var offset := Space.horizontal(target.global_position - global_position)
			_set_state(State.CHASE)
			if distance <= ATTACK_REACH and Rules.is_in_melee_arc(offset, fighter.facing, ATTACK_REACH, cos(deg_to_rad(ATTACK_HALF_ANGLE))):
				target_fighter.take_hit(ATTACK_DAMAGE, -offset.normalized())


func _face(point: Vector3) -> void:
	var direction := Space.horizontal(point - global_position).normalized()
	if direction != Vector2.ZERO:
		fighter.facing = direction


func _move_toward_point(point: Vector3, speed: float) -> bool:
	if Space.horizontal(point - global_position).length_squared() <= 0.0144:
		return true
	_face(point)
	velocity.x = fighter.facing.x * speed
	velocity.z = fighter.facing.y * speed
	return false


func _advance_patrol() -> void:
	_patrol_index = (_patrol_index + 1) % PATROL_OFFSETS.size()
	_set_state(State.IDLE, 0.7)


func _set_state(next: State, wait := 0.0) -> void:
	state = next
	_wait = wait
	if state == State.ATTACK:
		_attack_warning.begin(self, target, fighter.facing, ATTACK_REACH, ATTACK_HALF_ANGLE)
	else:
		_attack_warning.hide()
	if sprite == null:
		return
	sprite.position.y = Space.HIT_HEIGHT.y + (0.13 if state == State.ATTACK else 0.0)
	match state:
		State.ALERT:
			sprite.modulate = Color("#ffb665")
		State.ATTACK:
			sprite.modulate = Color("#fff3aa")
		_:
			sprite.modulate = Color("#ff8277")


func _on_defeated() -> void:
	_set_state(State.DEFEATED, RESPAWN_DELAY)
	_return_points.clear()
	velocity = Vector3.ZERO
	hide()
	_collision.set_deferred("disabled", true)


func save_snapshot() -> Dictionary:
	var position_to_save := global_position
	var alive := fighter.is_alive()
	return {
		"position": [position_to_save.x, position_to_save.y, position_to_save.z],
		"hp": fighter.health,
		"alive": alive,
		"facing": [fighter.facing.x, fighter.facing.y],
		"ai_state": "idle" if alive else "defeated",
	}


func validate_restore(snapshot: Variant) -> Dictionary:
	if not snapshot is Dictionary:
		return {}
	var position_to_restore: Variant = SaveValues.decode_position(snapshot.get("position"))
	var hp: Variant = snapshot.get("hp")
	var alive: Variant = snapshot.get("alive")
	if position_to_restore == null or not alive is bool or not SaveValues.is_finite_number(hp):
		return {}
	if hp < 0 or hp > fighter.max_health or floorf(hp) != hp or alive != (hp > 0):
		return {}
	if snapshot.get("ai_state") != ("idle" if alive else "defeated"):
		return {}
	var facing: Variant = snapshot.get("facing")
	if not facing is Array or facing.size() != 2:
		return {}
	if not SaveValues.is_finite_number(facing[0]) or not SaveValues.is_finite_number(facing[1]):
		return {}
	var direction := Vector2(facing[0], facing[1])
	if not direction.is_finite() or not is_equal_approx(direction.length_squared(), 1.0):
		return {}
	return {"position": position_to_restore, "hp": int(hp), "alive": alive, "facing": direction}


func restore_snapshot(validated: Dictionary) -> void:
	global_position = validated["position"]
	reset_physics_interpolation()
	velocity = Vector3.ZERO
	_return_points.clear()
	_patrol_index = 0
	_cooldown = 0.0
	fighter.restore_health(validated["hp"])
	fighter.facing = validated["facing"]
	var alive := fighter.is_alive()
	visible = alive
	_collision.set_deferred("disabled", not alive)
	if alive:
		_set_state(State.IDLE, 0.6)
	else:
		_set_state(State.DEFEATED, RESPAWN_DELAY)


func _respawn() -> void:
	# 출현 위치를 플레이어가 점유 중이면 충돌체가 겹치지 않도록 기다린다.
	if is_instance_valid(target) and absf(target.global_position.y - _home.y) < 1.2 and Space.horizontal(target.global_position - _home).length() < 0.6:
		return
	global_position = _home
	reset_physics_interpolation()
	velocity = Vector3.ZERO
	_cooldown = 0.0
	_patrol_index = 0
	fighter.restore()
	fighter.facing = Vector2(0, 1)
	_collision.set_deferred("disabled", false)
	show()
	_set_state(State.IDLE, 0.6)
	respawned.emit()
