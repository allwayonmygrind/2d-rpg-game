extends Node
## 원시 입력을 모아 물리 프레임에서 소비할 요청으로 바꾼다.

const Fighter = preload("res://scripts/experiments/hybrid_fighter.gd")
const Skills = preload("res://scripts/skills/character_skills.gd")

const TRAINING_SLASH_ACTION := &"training_slash"
const TRAINING_SLASH_REPEATS_WHILE_HELD := true

var mouse_position := Vector2.ZERO
var click_position := Vector2.ZERO
var attack_pending := false
var skill_pending := false
var skill_held := false
var dodge_requested := false
var interaction_requested := false

var _attack_pressed_on_panel := false
var _fighter: Fighter
var _skills: Skills
var _skill_id: StringName
var _is_over_panel: Callable


func configure(fighter: Fighter, skills: Skills, skill_id: StringName, is_over_panel: Callable) -> void:
	_fighter = fighter
	_skills = skills
	_skill_id = skill_id
	_is_over_panel = is_over_panel
	mouse_position = get_viewport().get_mouse_position()
	get_window().focus_exited.connect(clear_skill_request)


func movement() -> Vector2:
	return Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")


func guard_held() -> bool:
	return Input.is_action_pressed(&"combat_guard")


func attack_held() -> bool:
	return Input.is_action_pressed(&"basic_attack") and not _attack_pressed_on_panel and not _is_over_panel.call(mouse_position)


func clear_skill_request() -> void:
	skill_pending = false
	skill_held = false


func clear_requests() -> void:
	attack_pending = false
	dodge_requested = false
	interaction_requested = false
	clear_skill_request()


func _input(event: InputEvent) -> void:
	if event.is_action_released(TRAINING_SLASH_ACTION):
		skill_held = false
	if event is InputEventMouse:
		mouse_position = event.position
	if event is InputEventMouseButton and event.is_action(&"basic_attack"):
		# GUI가 클릭을 소비해도 누름의 시작 위치와 해제를 추적한다.
		_attack_pressed_on_panel = event.pressed and _is_over_panel.call(event.position)


func _unhandled_input(event: InputEvent) -> void:
	if not _fighter.is_alive():
		return
	if event.is_action_pressed(&"combat_dodge"):
		dodge_requested = true
	elif event.is_action_pressed(TRAINING_SLASH_ACTION):
		if _skills.has_skill(_skill_id) and not _fighter.evading and not dodge_requested and not guard_held():
			skill_pending = true
			skill_held = TRAINING_SLASH_REPEATS_WHILE_HELD
	elif event.is_action_pressed(&"train_skill"):
		interaction_requested = true
	elif event is InputEventMouseButton and event.is_action_pressed(&"basic_attack") and not _attack_pressed_on_panel:
		click_position = event.position
		attack_pending = true
