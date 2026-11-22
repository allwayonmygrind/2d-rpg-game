extends CanvasLayer
## 전투 피드백과 캐릭터·스킬 데이터를 화면에 표시한다.

signal gameplay_input_blocked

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
const EquipmentPanel = preload("res://scripts/equipment/equipment_panel.gd")
const Equipment = preload("res://scripts/equipment/equipment_state.gd")
const Item = preload("res://data/items/item_definition.gd")
const PickupMessages = preload("res://scripts/game/pickup_messages.gd")
const MasteryPanel = preload("res://scripts/mastery/mastery_panel.gd")
const CharacterMenu = preload("res://scripts/game/unified_character_menu.gd")

const MonsterOverheadUI = preload("res://scenes/game/monster_overhead_ui.tscn")
const EscapeMenu = preload("res://scripts/game/escape_menu.gd")

const TRAINING_MISSION_ID := &"training_slash_learning"

var _state: CharacterState
var _skill: SkillDefinition
var _camera: Camera3D
var _player: Fighter
var _save_fade: Tween
var _mission_expanded := true
var _mission_tracking: Dictionary[StringName, bool] = {TRAINING_MISSION_ID: true}

@onready var _menu: CharacterMenu = $UnifiedCharacterMenu
@onready var _character_shade: ColorRect = $CharacterMenuShade
@onready var _skill_panel: SkillPanel = $UnifiedCharacterMenu/MainLayout/LeftContent/Skills/SkillPanel
@onready var _character_panel: CharacterPanel = $UnifiedCharacterMenu/MainLayout/LeftContent/Character/CharacterPanel
@onready var _feedback: FloatingHitText = $HitText
@onready var _gameplay_hud: Control = $GameplayHUD
@onready var _status_stack: VBoxContainer = $GameplayHUD/StatusStack
@onready var _level: Label = $GameplayHUD/StatusStack/PlayerState/Level
@onready var _player_health: Label = $GameplayHUD/StatusStack/PlayerState/HealthRow/Health
@onready var _health_bar: ProgressBar = $GameplayHUD/StatusStack/PlayerState/HealthRow/HealthBar
@onready var _mission_entry: HBoxContainer = $GameplayHUD/StatusStack/Missions/Entry
@onready var _skill_status: Label = $GameplayHUD/StatusStack/Missions/Entry/SkillStatus
@onready var _mission_header: Button = $GameplayHUD/StatusStack/Missions/Header
@onready var _mission_chevron: Node2D = $GameplayHUD/StatusStack/Missions/Header/Content/ArrowSlot/Chevron
@onready var _mission_restore: Button = $GameplayHUD/StatusStack/Missions/Restore
@onready var _mission_remove: Button = $GameplayHUD/StatusStack/Missions/Entry/Remove
@onready var _overheads: Control = $GameplayHUD/MonsterOverheads
@onready var _region_status: Label = $RegionStatus
@onready var _save_status: Label = $LeftFooter/SaveStatus
@onready var _inventory_panel: InventoryPanel = $UnifiedCharacterMenu/MainLayout/LeftContent/Inventory/Content/InventoryPanel
@onready var _equipment_panel: EquipmentPanel = $UnifiedCharacterMenu/MainLayout/LeftContent/Equipment/EquipmentPanel
@onready var _pickup_messages: PickupMessages = $LeftFooter/PickupMessages
@onready var escape_menu: EscapeMenu = $EscapeMenu
@onready var _mastery_panel: MasteryPanel = $UnifiedCharacterMenu/MainLayout/LeftContent/Masteries/MasteryPanel


func _ready() -> void:
	_mission_header.pressed.connect(_toggle_missions)
	_mission_chevron.draw.connect(_draw_mission_chevron)
	_mission_chevron.queue_redraw()
	_mission_remove.pressed.connect(set_mission_tracked.bind(TRAINING_MISSION_ID, false))
	_mission_restore.pressed.connect(set_mission_tracked.bind(TRAINING_MISSION_ID, true))
	_refresh_mission_visibility()
	get_window().size_changed.connect(_refresh_status_scale)
	_refresh_status_scale()
	_menu.visibility_changed.connect(_refresh_menu_hud)
	escape_menu.visibility_changed.connect(_refresh_menu_hud)
	_refresh_menu_hud()


func _refresh_status_scale() -> void:
	# Stretch가 작은 창에서 글자까지 줄이므로 이 HUD의 가독성만 보정한다.
	var logical := get_viewport().get_visible_rect().size
	var window := Vector2(get_window().size)
	var display_scale := minf(window.x / maxf(logical.x, 1.0), window.y / maxf(logical.y, 1.0))
	_status_stack.scale = Vector2.ONE * maxf(1.0, 0.85 / maxf(display_scale, 0.01))


func _refresh_menu_hud() -> void:
	_character_shade.visible = _menu.visible
	var world_hud_visible := not blocks_gameplay()
	_gameplay_hud.visible = world_hud_visible
	_feedback.visible = world_hud_visible
	_region_status.visible = world_hud_visible and not _region_status.text.is_empty()
	if not world_hud_visible:
		gameplay_input_blocked.emit()


func bind(state: CharacterState, skill: SkillDefinition, camera: Camera3D, actor: CharacterBody3D,
		player: Fighter, inventory: Inventory, equipment: Equipment) -> void:
	_state = state
	_skill = skill
	_camera = camera
	_player = player
	_skill_panel.bind_skills(_state.skills)
	_character_panel.bind_character(_state)
	_inventory_panel.bind_inventory(inventory)
	_equipment_panel.bind_equipment(inventory, equipment)
	_mastery_panel.bind_masteries(_state.masteries)
	_state.level_changed.connect(_refresh_level)
	_state.skills.changed.connect(_refresh_skill_status)
	_player.health_changed.connect(_refresh_health)
	_player.hit_resolved.connect(_show_hit.bind(actor))
	_refresh_level()
	_refresh_skill_status()
	_refresh_health()


func track_monster(monster: Monster, display_name := "", level := 0, title := "") -> void:
	var id := "Monster%d" % monster.get_instance_id()
	if _overheads.has_node(id):
		return
	var overhead := MonsterOverheadUI.instantiate()
	overhead.name = id
	_overheads.add_child(overhead)
	var fighter := monster.fighter
	var corner_panels: Array[Control] = [_status_stack]
	overhead.bind(monster, _camera, fighter, corner_panels, display_name, level, title, monster.sprite)
	var feedback := _show_hit.bind(monster)
	fighter.hit_resolved.connect(feedback)
	monster.tree_exiting.connect(func():
		if fighter.hit_resolved.is_connected(feedback):
			fighter.hit_resolved.disconnect(feedback), CONNECT_ONE_SHOT)


func _draw_mission_chevron() -> void:
	# 같은 오른쪽 화살표를 중심에서 회전시켜 두 상태를 그린다.
	var points := PackedVector2Array([Vector2(-2.5, -4.5), Vector2(2.5, 0), Vector2(-2.5, 4.5)])
	_mission_chevron.draw_polyline(points, Color("#d1def2"), 2.0, true)


func _toggle_missions() -> void:
	_mission_expanded = not _mission_expanded
	_refresh_mission_visibility()


## 향후 미션 목록의 핀도 같은 ID로 HUD 표시만 바꿀 수 있다.
func set_mission_tracked(mission_id: StringName, tracked: bool) -> void:
	if not _mission_tracking.has(mission_id):
		return
	_mission_tracking[mission_id] = tracked
	_refresh_mission_visibility()


func is_mission_tracked(mission_id: StringName) -> bool:
	return _mission_tracking.get(mission_id, false)


func _refresh_mission_visibility() -> void:
	var tracked := is_mission_tracked(TRAINING_MISSION_ID)
	_mission_entry.visible = _mission_expanded and tracked
	_mission_restore.visible = _mission_expanded and not tracked
	_mission_chevron.rotation = PI * 0.5 if _mission_expanded else 0.0
	_mission_header.tooltip_text = "미션 접기" if _mission_expanded else "미션 펼치기"
	_status_stack.set_deferred("size", Vector2(_status_stack.size.x, 0.0))


func _input(event: InputEvent) -> void:
	# 포커스 이동과 텍스트 입력보다 먼저 두 메뉴의 단축키를 처리한다.
	if event.is_action(&"toggle_character_menu"):
		get_viewport().set_input_as_handled()
		if event.is_action_pressed(&"toggle_character_menu") and not escape_menu.visible:
			if _menu.visible:
				_menu.hide()
			else:
				_menu.open()
	elif event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		if _equipment_panel.close_context_menu():
			return
		if _menu.visible:
			_menu.hide()
		elif escape_menu.visible:
			escape_menu.go_back()
		else:
			escape_menu.open()


func blocks_gameplay() -> bool:
	return _menu.visible or escape_menu.visible


func is_editing_menu_text() -> bool:
	return _menu.is_editing_text()


func is_over_panel(point: Vector2) -> bool:
	# PlayerInput also polls held attacks, so GUI event consumption alone is insufficient.
	if blocks_gameplay():
		return true
	for button in [_mission_header, _mission_remove, _mission_restore]:
		if button.is_visible_in_tree() and button.get_global_rect().has_point(point):
			return true
	return false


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
	if _save_fade != null:
		_save_fade.kill()
	_save_status.text = message
	_save_status.visible = not message.is_empty()
	if _save_status.visible:
		_save_fade = create_tween()
		_save_fade.tween_interval(5.0)
		_save_fade.tween_callback(_save_status.hide)


func _show_hit(applied: int, outcome: Fighter.Outcome, body: CharacterBody3D) -> void:
	var message := str(applied)
	var color := Color("#ff9a88")
	if outcome == Fighter.Outcome.GUARDED:
		message = "방어 %d" % applied
		color = Color("#ffe08a")
	elif outcome == Fighter.Outcome.EVADED:
		message = "회피"
		color = Color("#aceaff")
	_feedback.show_world_feedback(message, color, _camera, body.global_position + Space.HIT_HEIGHT)


func _refresh_level() -> void:
	_level.text = "레벨 %d" % _state.level


func _refresh_health() -> void:
	_player_health.text = "%d / %d" % [_player.health, _player.max_health]
	# Range에는 0이 아닌 상한을 제공하고, 실제 최대 HP가 0이면 비운다.
	_health_bar.max_value = maxi(1, _player.max_health)
	_health_bar.value = _player.health if _player.max_health > 0 else 0


func _refresh_skill_status() -> void:
	var skills := _state.skills
	var id := _skill.skill_id
	if not skills.has_skill(id):
		_skill_status.text = "•  %s 학습 %d / %d" % [
			_skill.display_name, skills.get_learning_progress(id), _skill.required_learning_progress,
		]
		return
	_skill_status.text = "•  %s · Lv.%d · 누적 %d XP" % [
		_skill.display_name, skills.get_skill_level(id), skills.get_skill_experience(id),
	]
