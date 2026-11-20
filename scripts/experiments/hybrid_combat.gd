extends "res://scripts/experiments/hybrid_world.gd"

const CharacterState = preload("res://scripts/character_state.gd")
const Rules = preload("res://scripts/combat/combat_rules.gd")
const PLAYER_DEFINITION = preload("res://data/default_character.tres")
const FloatingHitText = preload("res://scripts/combat/floating_hit_text.gd")
const AttackMotion = preload("res://scripts/experiments/hybrid_attack_motion.gd")

const ATTACK_REACH := 2.25
const HIT_HEIGHT := Vector3.UP * 0.83
const WORLD_MASK := 1
const MONSTER_LAYER := 2
const MAX_MONSTER_HEALTH := 100

var character_state: CharacterState
var monster_health := MAX_MONSTER_HEALTH
var _cooldown := 0.0
var _attack_pending := false
var _click_position := Vector2.ZERO
var _facing := Vector2(0, -1)
var _swing_facing := Vector2(0, -1)
var _attack_elapsed := -1.0

@onready var _monster: StaticBody3D = $Monster
@onready var _aim_marker: MeshInstance3D = $AimMarker
@onready var _attack_motion: AttackMotion = $Actor/AttackMotion
@onready var _feedback: FloatingHitText = $HUD/HitText
@onready var _combat_status: Label = $HUD/Controls/CombatStatus


func _ready() -> void:
	_angle_index = 1
	super._ready()
	character_state = CharacterState.new(PLAYER_DEFINITION)
	actor.collision_mask |= MONSTER_LAYER
	var monster_sprite := $Actor/CharacterSprite.duplicate() as Sprite3D
	monster_sprite.modulate = Color("#ff8277")
	_monster.add_child(monster_sprite)
	$HUD/Controls/Guide.text = "WASD 이동  ·  마우스 조준  ·  좌클릭 공격  ·  V 카메라 각도"
	_update_status()


func _physics_process(delta: float) -> void:
	_cooldown = maxf(0.0, _cooldown - delta)
	_advance_attack(delta)
	# 클릭 당시의 화면 위치를 해당 물리 프레임의 카메라로 변환한다.
	var screen_point := _click_position if _attack_pending else get_viewport().get_mouse_position()
	_update_aim(screen_point)
	if _attack_pending or Input.is_action_pressed(&"basic_attack"):
		_start_attack()
	_attack_pending = false
	super._physics_process(delta)
	var shown_facing := _swing_facing if _attack_elapsed >= 0.0 else _facing
	_aim_marker.global_position = actor.global_position + Vector3(shown_facing.x, 0.08, shown_facing.y) * 0.88
	_attack_motion.show_pose(_attack_elapsed, _swing_facing)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.is_action_pressed(&"basic_attack"):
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
			_facing = offset.normalized()


func _start_attack() -> void:
	if _cooldown > 0.0 or _attack_elapsed >= 0.0:
		return
	_cooldown = Rules.BASIC_INTERVAL
	_attack_elapsed = 0.0
	_swing_facing = _facing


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
	if monster_health <= 0:
		return
	var minimum_dot := cos(deg_to_rad(Rules.BASIC_HALF_ANGLE))
	if not Rules.is_in_melee_arc(_horizontal_offset(_monster.global_position), _swing_facing, ATTACK_REACH, minimum_dot):
		_update_status("빗나감")
		return
	var ray := PhysicsRayQueryParameters3D.create(actor.global_position + HIT_HEIGHT,
		_monster.global_position + HIT_HEIGHT, WORLD_MASK, [actor.get_rid()])
	if not get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
		_update_status("엄폐로 차단됨")
		return

	var loss := Rules.applied_damage(monster_health, Rules.BASIC_DAMAGE, Rules.BASIC_DAMAGE)
	monster_health -= loss
	_feedback.show_feedback(str(loss), Color("#ff9a88"),
		camera.unproject_position(_monster.global_position + HIT_HEIGHT))
	if monster_health == 0:
		_monster.hide()
		$Monster/Collision.set_deferred("disabled", true)
	_update_status("적중" if monster_health > 0 else "쓰러짐")


func _horizontal_offset(point: Vector3) -> Vector2:
	var offset := point - actor.global_position
	return Vector2(offset.x, offset.z)


func _update_status(result := "") -> void:
	_combat_status.text = "몬스터 HP  %d / %d" % [monster_health, MAX_MONSTER_HEALTH]
	if not result.is_empty():
		_combat_status.text += "  ·  " + result
