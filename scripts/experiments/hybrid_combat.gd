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

const ATTACK_REACH := 2.25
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
var _click_position := Vector2.ZERO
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


func _ready() -> void:
	_angle_index = 1
	super._ready()
	character_state = CharacterState.new(PLAYER_DEFINITION)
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
	$HUD/Controls/Guide.text = "WASD 이동  ·  좌클릭 공격  ·  우클릭 방어\nSpace 회피  ·  V 카메라 각도"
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
	# 클릭 당시의 화면 위치를 해당 물리 프레임의 카메라로 변환한다.
	var screen_point := _click_position if _attack_pending else get_viewport().get_mouse_position()
	_update_aim(screen_point)
	var direction := Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
	_update_defense(delta, direction)
	_advance_attack(delta)
	if not player_fighter.guarding and not player_fighter.evading:
		if _attack_pending or Input.is_action_pressed(&"basic_attack"):
			_start_attack()
	_attack_pending = false
	var movement := _dodge_direction * DODGE_SPEED if player_fighter.evading else direction * MOVE_SPEED
	_move_actor(movement, delta)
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


func _unhandled_input(event: InputEvent) -> void:
	if not player_fighter.is_alive():
		return
	if event.is_action_pressed(&"combat_dodge"):
		_dodge_requested = true
	elif event is InputEventMouseButton and event.is_action_pressed(&"basic_attack"):
		_click_position = event.position
		_attack_pending = true


func _update_aim(screen_point: Vector2) -> void:
	var plane := Plane(Vector3.UP, actor.global_position.y + HIT_HEIGHT.y)
	var origin := camera.project_ray_origin(screen_point)
	var direction := camera.project_ray_normal(screen_point)
	var point: Variant = plane.intersects_ray(origin, direction)
	if point != null:
		var offset := _horizontal_offset(point)
		if not offset.is_zero_approx():
			player_fighter.facing = offset.normalized()


func _start_attack() -> void:
	if _cooldown > 0.0 or _attack_elapsed >= 0.0:
		return
	_cooldown = Rules.BASIC_INTERVAL
	_attack_elapsed = 0.0
	_swing_facing = player_fighter.facing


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
	if not _monster.fighter.is_alive():
		return
	var minimum_dot := cos(deg_to_rad(Rules.BASIC_HALF_ANGLE))
	if not Rules.is_in_melee_arc(_horizontal_offset(_monster.global_position), _swing_facing, ATTACK_REACH, minimum_dot):
		_update_status("빗나감")
		return
	if not Space.clear_path(actor, _monster):
		_update_status("엄폐로 차단됨")
		return

	_monster.fighter.take_hit(Rules.BASIC_DAMAGE, -_horizontal_offset(_monster.global_position).normalized())
	_update_status("적중" if _monster.fighter.is_alive() else "쓰러짐")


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
	_attack_elapsed = -1.0
	_attack_pending = false
	actor.velocity = Vector3.ZERO
	_attack_motion.hide()
	_guard_marker.hide()
	_aim_marker.hide()
	_player_sprite.modulate = Color("#625662")


func _horizontal_offset(point: Vector3) -> Vector2:
	return Space.horizontal(point - actor.global_position)


func _update_status(result := "") -> void:
	_combat_status.text = "플레이어 HP  %d / %d  ·  몬스터 HP  %d / %d" % [
		player_fighter.health, player_fighter.max_health, _monster.fighter.health, _monster.fighter.max_health,
	]
	if not result.is_empty():
		_combat_status.text += "  ·  " + result
