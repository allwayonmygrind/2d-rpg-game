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
const MasteryPanel = preload("res://scripts/mastery/mastery_panel.gd")
const CharacterMenu = preload("res://scripts/game/unified_character_menu.gd")

const EscapeMenu = preload("res://scripts/game/escape_menu.gd")

var _state: CharacterState
var _skill: SkillDefinition
var _camera: Camera3D
var _player: Fighter
var _enemy: Fighter

@onready var _menu: CharacterMenu = $UnifiedCharacterMenu
@onready var _character_shade: ColorRect = $CharacterMenuShade
@onready var _skill_panel: SkillPanel = $UnifiedCharacterMenu/MainLayout/LeftContent/Skills/SkillPanel
@onready var _character_panel: CharacterPanel = $UnifiedCharacterMenu/MainLayout/LeftContent/Character/CharacterPanel
@onready var _feedback: FloatingHitText = $HitText
@onready var _combat_status: Label = $Controls/CombatStatus
@onready var _skill_status: Label = $Controls/SkillStatus
@onready var _region_status: Label = $RegionStatus
@onready var _save_status: Label = $SaveStatus
@onready var _inventory_panel: InventoryPanel = $UnifiedCharacterMenu/MainLayout/RightInventory/Content/InventoryPanel
@onready var _pickup_messages: PickupMessages = $PickupMessages
@onready var escape_menu: EscapeMenu = $EscapeMenu
@onready var _mastery_panel: MasteryPanel = $UnifiedCharacterMenu/MainLayout/LeftContent/Masteries/MasteryPanel


func _ready() -> void:
	_menu.visibility_changed.connect(_refresh_menu_hud)
	escape_menu.visibility_changed.connect(_refresh_menu_hud)
	_refresh_menu_hud()


func _refresh_menu_hud() -> void:
	_character_shade.visible = _menu.visible
	var world_hud_visible := not _menu.visible and not escape_menu.visible
	$Controls.visible = world_hud_visible
	_region_status.visible = world_hud_visible and not _region_status.text.is_empty()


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
	_state.skills.changed.connect(_refresh_skill_status)
	_player.hit_resolved.connect(_show_hit.bind(actor))
	_enemy.hit_resolved.connect(_show_hit.bind(monster))
	monster.respawned.connect(refresh_health)
	$Controls/Guide.text = "WASD 이동  ·  좌클릭 공격  ·  우클릭 방어\nSpace 회피  ·  V 카메라 각도  ·  Tab 캐릭터 메뉴  ·  Esc 게임 메뉴"
	_refresh_skill_status()
	refresh_health()


func _input(event: InputEvent) -> void:
	# 포커스 이동과 텍스트 입력보다 먼저 두 메뉴의 단축키를 처리한다.
	if event.is_action(&"toggle_character_menu"):
		get_viewport().set_input_as_handled()
		if event.is_action_pressed(&"toggle_character_menu") and not blocks_gameplay():
			if _menu.visible:
				_menu.hide()
			else:
				_menu.open()
	elif event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		if _menu.visible:
			_menu.hide()
		elif blocks_gameplay():
			escape_menu.go_back()
		else:
			escape_menu.open()


func blocks_gameplay() -> bool:
	return escape_menu.visible


func is_editing_menu_text() -> bool:
	return _menu.is_editing_text()


func is_over_panel(point: Vector2) -> bool:
	# PlayerInput also polls held attacks, so GUI event consumption alone is insufficient.
	return blocks_gameplay() or (_character_shade.visible and _character_shade.get_global_rect().has_point(point))


func show_pickup(item: Item, quantity: int) -> void:
	_pickup_messages.record_pickup(item.item_id, item.display_name, quantity)


func show_pickup_failure() -> void:
	_pickup_messages.show_pickup_failure()


func show_region(region: Region) -> void:
	_region_status.visible = not _menu.visible and not escape_menu.visible
	if region == null:
		_region_status.text = "지역 밖"
	elif region.kind == Region.Kind.GENERATED:
		_region_status.text = "%s  ·  시드 %d" % [region.display_name, region.seed]
	else:
		_region_status.text = region.display_name


func show_save_status(message := "") -> void:
	escape_menu.show_save_status(message)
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
