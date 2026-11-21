extends CanvasLayer
## 3D 전투 결과와 공통 캐릭터 데이터를 화면에 표시한다.

const CharacterState = preload("res://scripts/character_state.gd")
const SkillDefinition = preload("res://data/skills/skill_definition.gd")
const SkillPanel = preload("res://scripts/skills/skill_panel.gd")
const CharacterPanel = preload("res://scripts/character_panel.gd")
const FloatingHitText = preload("res://scripts/combat/floating_hit_text.gd")
const Fighter = preload("res://scripts/experiments/hybrid_fighter.gd")
const Monster = preload("res://scripts/experiments/hybrid_monster.gd")
const Space = preload("res://scripts/experiments/hybrid_combat_space.gd")
const Region = preload("res://scripts/world/world_region.gd")
const Inventory = preload("res://scripts/inventory/inventory.gd")
const InventoryPanel = preload("res://scripts/inventory/inventory_panel.gd")
const Item = preload("res://data/items/item_definition.gd")
const PickupMessages = preload("res://scripts/game/pickup_messages.gd")
const GatheringSettings = preload("res://scripts/gathering/gathering_settings.gd")
const MasteryPanel = preload("res://scripts/mastery/mastery_panel.gd")

signal gathering_mode_requested

var _state: CharacterState
var _skill: SkillDefinition
var _camera: Camera3D
var _player: Fighter
var _enemy: Fighter

@onready var _skill_panel: SkillPanel = $SkillPanel
@onready var _character_panel: CharacterPanel = $CharacterPanel
@onready var _feedback: FloatingHitText = $HitText
@onready var _combat_status: Label = $Controls/CombatStatus
@onready var _skill_status: Label = $Controls/SkillStatus
@onready var _region_status: Label = $RegionStatus
@onready var _save_status: Label = $SaveStatus
@onready var _inventory_panel: InventoryPanel = $InventoryPanel
@onready var _pickup_messages: PickupMessages = $PickupMessages
@onready var _gathering_mode: Button = $InventoryPanel/Content/GatheringMode
@onready var _mastery_panel: MasteryPanel = $MasteryPanel


func bind(state: CharacterState, skill: SkillDefinition, camera: Camera3D, actor: CharacterBody3D,
		player: Fighter, monster: Monster, inventory: Inventory) -> void:
	_state = state
	_skill = skill
	_camera = camera
	_player = player
	_enemy = monster.fighter
	_skill_panel.bind_skills(_state.skills)
	_character_panel.bind_character(_state)
	_inventory_panel.bind_inventory(inventory)
	_mastery_panel.bind_masteries(_state.masteries)
	_gathering_mode.pressed.connect(func(): gathering_mode_requested.emit())
	_state.skills.changed.connect(_refresh_skill_status)
	_player.hit_resolved.connect(_show_hit.bind(actor))
	_enemy.hit_resolved.connect(_show_hit.bind(monster))
	monster.respawned.connect(refresh_health)
	$Controls/Guide.text = "WASD 이동  ·  좌클릭 공격  ·  우클릭 방어\nSpace 회피  ·  V 카메라 각도  ·  I 인벤토리  ·  J 스킬창  ·  K 상태창  ·  M 숙련도"
	_refresh_skill_status()
	refresh_health()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_skill_panel"):
		_skill_panel.visible = not _skill_panel.visible
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"toggle_character_panel"):
		_character_panel.visible = not _character_panel.visible
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"toggle_inventory_panel"):
		_inventory_panel.visible = not _inventory_panel.visible
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"toggle_mastery_panel"):
		_mastery_panel.visible = not _mastery_panel.visible
		get_viewport().set_input_as_handled()


func _input(event: InputEvent) -> void:
	if _mastery_panel.visible and event.is_action_pressed(&"ui_cancel"):
		_mastery_panel.hide()
		get_viewport().set_input_as_handled()


func is_over_panel(point: Vector2) -> bool:
	return (_skill_panel.visible and _skill_panel.get_global_rect().has_point(point)) or \
		(_character_panel.visible and _character_panel.get_global_rect().has_point(point)) or \
		(_inventory_panel.visible and _inventory_panel.get_global_rect().has_point(point)) or \
		(_mastery_panel.visible and _mastery_panel.get_global_rect().has_point(point))


func show_pickup(item: Item, quantity: int) -> void:
	_pickup_messages.record_pickup(item.item_id, item.display_name, quantity)


func show_pickup_failure() -> void:
	_pickup_messages.show_pickup_failure()


func show_gathering_mode(mode: GatheringSettings.Mode, saved := true) -> void:
	_gathering_mode.text = "E 채집: 홀드형" if mode == GatheringSettings.Mode.HOLD else "E 채집: 토글형"
	if not saved:
		_gathering_mode.text += " · 저장 실패"


func show_region(region: Region) -> void:
	_region_status.show()
	if region == null:
		_region_status.text = "지역 밖"
	elif region.kind == Region.Kind.GENERATED:
		_region_status.text = "%s  ·  시드 %d" % [region.display_name, region.seed]
	else:
		_region_status.text = region.display_name


func show_save_status(message := "") -> void:
	_save_status.show()
	_save_status.text = "F9 저장 · F10 불러오기"
	if not message.is_empty():
		_save_status.text += "  ·  " + message


func _show_hit(applied: int, outcome: Fighter.Outcome, body: CharacterBody3D) -> void:
	var message := str(applied)
	var color := Color("#ff9a88")
	if outcome == Fighter.Outcome.GUARDED:
		message = "방어 %d" % applied
		color = Color("#ffe08a")
	elif outcome == Fighter.Outcome.EVADED:
		message = "회피"
		color = Color("#aceaff")
	_feedback.show_feedback(message, color, _camera.unproject_position(body.global_position + Space.HIT_HEIGHT))
	refresh_health()


func refresh_health(result := "") -> void:
	_combat_status.text = "플레이어 HP  %d / %d  ·  몬스터 HP  %d / %d" % [
		_player.health, _player.max_health, _enemy.health, _enemy.max_health,
	]
	if not result.is_empty():
		_combat_status.text += "  ·  " + result


func _refresh_skill_status() -> void:
	var skills := _state.skills
	var id := _skill.skill_id
	if not skills.has_skill(id):
		_skill_status.text = "%s 학습  %d / %d  ·  왼쪽 훈련대" % [
			_skill.display_name, skills.get_learning_progress(id), _skill.required_learning_progress,
		]
		return
	var categories := PackedStringArray([
		"%s %d XP" % [_skill.field, skills.get_field_experience(_skill.field)],
		"%s %d XP" % [_skill.subfield, skills.get_subfield_experience(_skill.field, _skill.subfield)],
	])
	var functions := PackedStringArray()
	for category in _skill.functions:
		functions.append("%s %d XP" % [category, skills.get_function_experience(category)])
	_skill_status.text = "Q %s  ·  Lv.%d  ·  누적 %d XP\n%s\n%s" % [
		_skill.display_name, skills.get_skill_level(id), skills.get_skill_experience(id),
		"  ·  ".join(categories), "  ·  ".join(functions),
	]
