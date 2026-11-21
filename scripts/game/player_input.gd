extends Node
## 원시 입력을 모아 물리 프레임에서 소비할 요청으로 바꾼다.

const Fighter = preload("res://scripts/experiments/hybrid_fighter.gd")
const Skills = preload("res://scripts/skills/character_skills.gd")

const TRAINING_SLASH_ACTION := &"training_slash"
const TRAINING_SLASH_REPEATS_WHILE_HELD := true
const INTERACTION_ACTION := &"train_skill"
const GATHERING_INTERRUPTS := [
	&"move_left", &"move_right", &"move_up", &"move_down",
	&"combat_dodge", &"combat_guard", TRAINING_SLASH_ACTION,
]

var mouse_position := Vector2.ZERO
var click_position := Vector2.ZERO
var attack_pending := false
var skill_pending := false
var skill_held := false
var dodge_requested := false
var interaction_requested := false
var interaction_held := false
var interaction_released := false
var _gathering_interrupt := false

var _attack_pressed_on_panel := false
var _guard_pressed_in_menu := false
var _fighter: Fighter
var _skills: Skills
var _skill_id: StringName
var _is_over_panel: Callable
var _is_editing_menu_text: Callable
var _blocks_gameplay: Callable


func configure(fighter: Fighter, skills: Skills, skill_id: StringName, is_over_panel: Callable,
		is_editing_menu_text: Callable, blocks_gameplay: Callable) -> void:
	_fighter = fighter
	_skills = skills
	_skill_id = skill_id
	_is_over_panel = is_over_panel
	_is_editing_menu_text = is_editing_menu_text
	_blocks_gameplay = blocks_gameplay
	mouse_position = get_viewport().get_mouse_position()
	get_window().focus_exited.connect(_on_focus_exited)


func movement() -> Vector2:
	if _blocks_gameplay.call() or _is_editing_menu_text.call():
		return Vector2.ZERO
	return Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")


func guard_held() -> bool:
	return not _guard_pressed_in_menu and not _is_over_panel.call(mouse_position) and Input.is_action_pressed(&"combat_guard")


func attack_held() -> bool:
	return Input.is_action_pressed(&"basic_attack") and not _attack_pressed_on_panel and not _is_over_panel.call(mouse_position)


func clear_skill_request() -> void:
	skill_pending = false
	skill_held = false


func clear_requests() -> void:
	attack_pending = false
	dodge_requested = false
	interaction_requested = false
	interaction_held = false
	interaction_released = false
	_gathering_interrupt = false
	clear_skill_request()


func suspend_gameplay() -> void:
	clear_requests()
	_attack_pressed_on_panel = Input.is_action_pressed(&"basic_attack")
	_guard_pressed_in_menu = Input.is_action_pressed(&"combat_guard")


func consume_gathering_interrupt(direction: Vector2) -> bool:
	var interrupted := _gathering_interrupt or direction != Vector2.ZERO or guard_held() or attack_held() or skill_held
	_gathering_interrupt = false
	return interrupted


func _on_focus_exited() -> void:
	clear_requests()
	_gathering_interrupt = true


func _input(event: InputEvent) -> void:
	if event is InputEventMouse:
		mouse_position = event.position
	if event.is_action(&"combat_guard"):
		_guard_pressed_in_menu = event.is_action_pressed(&"combat_guard") and _is_over_panel.call(mouse_position)
		if _guard_pressed_in_menu:
			return
	if event.is_action_released(TRAINING_SLASH_ACTION):
		skill_held = false
	if event is InputEventMouseButton and event.is_action(&"basic_attack"):
		# GUI가 클릭을 소비해도 누름의 시작 위치와 해제를 추적한다.
		_attack_pressed_on_panel = event.pressed and _is_over_panel.call(event.position)
		if event.pressed and not _attack_pressed_on_panel:
			_gathering_interrupt = true
	if event.is_action_released(INTERACTION_ACTION):
		interaction_held = false
		interaction_released = true
	if _blocks_gameplay.call() or (event is InputEventKey and _is_editing_menu_text.call()):
		return
	for action in GATHERING_INTERRUPTS:
		if event.is_action_pressed(action):
			_gathering_interrupt = true
			break


func _unhandled_input(event: InputEvent) -> void:
	if not _fighter.is_alive() or _blocks_gameplay.call() or (event is InputEventKey and _is_editing_menu_text.call()):
		return
	if event.is_action_pressed(&"combat_dodge"):
		dodge_requested = true
	elif event.is_action_pressed(TRAINING_SLASH_ACTION):
		if _skills.has_skill(_skill_id) and not _fighter.evading and not dodge_requested and not guard_held():
			skill_pending = true
			skill_held = TRAINING_SLASH_REPEATS_WHILE_HELD
	elif event.is_action_pressed(INTERACTION_ACTION):
		interaction_requested = true
		interaction_held = true
	elif event is InputEventMouseButton and event.is_action_pressed(&"basic_attack") and not _attack_pressed_on_panel:
		click_position = event.position
		attack_pending = true
