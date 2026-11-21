extends "res://scripts/experiments/hybrid_world.gd"
## 정식 3D 시작 씬의 플레이어 수명 주기와 시스템 연결.

const CharacterState = preload("res://scripts/character_state.gd")
const PLAYER_DEFINITION = preload("res://data/default_character.tres")
const Fighter = preload("res://scripts/experiments/hybrid_fighter.gd")
const Monster = preload("res://scripts/experiments/hybrid_monster.gd")
const Space = preload("res://scripts/experiments/hybrid_combat_space.gd")
const DefenseProfile = preload("res://scripts/combat/defense_profile.gd")
const TRAINING_SLASH = preload("res://data/skills/test_training_slash.tres")
const TrainingStation = preload("res://scripts/experiments/hybrid_training_station.gd")
const PlayerInput = preload("res://scripts/game/player_input.gd")
const PlayerCombat = preload("res://scripts/game/player_combat_3d.gd")
const GameHud = preload("res://scripts/game/game_hud.gd")
const WorldRegions = preload("res://scripts/world/world_regions.gd")
const SaveSlot = preload("res://scripts/save/save_slot.gd")
const Inventory = preload("res://scripts/inventory/inventory.gd")
const TestItemPickup = preload("res://scripts/inventory/test_item_pickup.gd")
const TEST_WOOD = preload("res://data/items/test_wood.tres")
const TEST_STONE = preload("res://data/items/test_stone.tres")

const HIT_HEIGHT := Space.HIT_HEIGHT
const MONSTER_LAYER := 2
const RESPAWN_DELAY := 1.2
enum SaveCommand { NONE, SAVE, LOAD }

@export var connect_test_regions := true

var character_state: CharacterState
var inventory := Inventory.new([TEST_WOOD, TEST_STONE])
var player_fighter := Fighter.new(100, DefenseProfile.new())
var save_slot := SaveSlot.new()
var _save_skill_definitions := {TRAINING_SLASH.skill_id: TRAINING_SLASH}
var _save_command := SaveCommand.NONE
var _combat: PlayerCombat
var _respawn_remaining := 0.0
var _spawn: Vector3

@onready var _monster: Monster = $Monster
@onready var _player_sprite: Sprite3D = $Actor/CharacterSprite
@onready var _guard_marker: MeshInstance3D = $GuardMarker
@onready var _aim_marker: MeshInstance3D = $AimMarker
@onready var _training_station: TrainingStation = $TrainingStation
@onready var _item_pickups: Node3D = $ItemPickups
@onready var _player_input: PlayerInput = $PlayerInput
@onready var _hud: GameHud = $HUD
@onready var _regions: WorldRegions = $WorldRegions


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

	_hud.bind(character_state, TRAINING_SLASH, camera, actor, player_fighter, _monster, inventory)
	if connect_test_regions:
		_regions.build($Terrain)
		_regions.region_changed.connect(_hud.show_region)
		_regions.update_player_position(actor.global_position)
		_hud.show_save_status()
	_player_input.configure(player_fighter, character_state.skills, TRAINING_SLASH.skill_id, _hud.is_over_panel)
	_combat = PlayerCombat.new(actor, camera, _monster, player_fighter,
		character_state.skills, $Actor/AttackMotion, TRAINING_SLASH)
	_combat.result_changed.connect(_hud.refresh_health)
	player_fighter.defeated.connect(_on_player_defeated)


func _physics_process(delta: float) -> void:
	var command := _save_command
	_save_command = SaveCommand.NONE
	if command == SaveCommand.SAVE:
		save_game()
	elif command == SaveCommand.LOAD and load_game():
		return
	if not player_fighter.is_alive():
		_respawn_remaining -= delta
		if _respawn_remaining <= 0.0:
			_respawn()
		return

	var direction := _player_input.movement()
	_combat.advance(delta, direction, _player_input)
	_move_actor(_combat.horizontal_velocity(direction, MOVE_SPEED), delta)
	if connect_test_regions:
		_regions.update_player_position(actor.global_position)
	_update_interaction(_player_input.interaction_requested)
	_player_input.interaction_requested = false

	var facing := _combat.shown_facing()
	_aim_marker.global_position = actor.global_position + Vector3(facing.x, 0.08, facing.y) * 0.88
	_combat.update_motion()
	_guard_marker.visible = player_fighter.guarding
	_guard_marker.global_position = actor.global_position + Vector3(facing.x * 0.72, 0.58, facing.y * 0.72)
	_guard_marker.rotation.y = atan2(-facing.x, -facing.y)
	_player_sprite.modulate = Color("#9be8ff") if player_fighter.evading else Color.WHITE


func _update_interaction(requested: bool) -> void:
	var skills := character_state.skills
	var can_train := _training_station.can_train(actor, skills)
	var available_pickup: TestItemPickup
	for pickup: TestItemPickup in _item_pickups.get_children():
		if not can_train and available_pickup == null and pickup.can_reach(actor):
			available_pickup = pickup
		pickup.prompt.visible = pickup == available_pickup
	if can_train and requested:
		_training_station.train(skills)
	elif available_pickup != null and requested:
		if available_pickup.collect(inventory):
			_hud.show_pickup(available_pickup.item)
		else:
			_hud.show_pickup_failure()
	_training_station.prompt.visible = can_train and not skills.has_skill(_training_station.skill.skill_id)


func _hide_interaction_prompts() -> void:
	_training_station.prompt.hide()
	for pickup: TestItemPickup in _item_pickups.get_children():
		pickup.prompt.hide()


func _on_player_defeated() -> void:
	_respawn_remaining = RESPAWN_DELAY
	_combat.cancel_on_defeat()
	_player_input.clear_requests()
	actor.velocity = Vector3.ZERO
	_guard_marker.hide()
	_aim_marker.hide()
	_hide_interaction_prompts()
	_player_sprite.modulate = Color("#625662")


func _respawn() -> void:
	_relocate_and_refresh(_spawn)


func _relocate_and_refresh(position: Vector3) -> void:
	actor.global_position = position
	actor.reset_physics_interpolation()
	player_fighter.restore()
	_player_sprite.modulate = Color.WHITE
	_aim_marker.show()
	_follow_actor()
	if connect_test_regions:
		_regions.update_player_position(actor.global_position)
	_hud.refresh_health()


func _unhandled_key_input(event: InputEvent) -> void:
	if connect_test_regions and event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_F9 or event.physical_keycode == KEY_F10:
			_save_command = SaveCommand.SAVE if event.physical_keycode == KEY_F9 else SaveCommand.LOAD
			get_viewport().set_input_as_handled()
			return
	super._unhandled_key_input(event)


func save_game() -> bool:
	if not connect_test_regions or not player_fighter.is_alive():
		_hud.show_save_status("저장 실패 · 현재 저장할 수 없습니다")
		return false
	var world := _regions.save_snapshot(actor.global_position)
	var validated_world := _regions.validate_restore(world, actor, _monster)
	if validated_world.is_empty():
		_hud.show_save_status("저장 실패 · 안전한 평지에서 다시 시도하세요")
		return false
	var monsters := {_monster.save_id: _monster.save_snapshot()}
	if _validate_saved_monster(monsters, validated_world).is_empty():
		_hud.show_save_status("저장 실패 · 몬스터 상태를 저장할 수 없습니다")
		return false
	var character := character_state.save_snapshot()
	var verified := CharacterState.new()
	if not verified.restore_snapshot(character, _save_skill_definitions):
		_hud.show_save_status("저장 실패 · 캐릭터 데이터를 저장할 수 없습니다")
		return false
	if not save_slot.save_snapshot(character, world, monsters, inventory.save_snapshot()):
		_hud.show_save_status("저장 실패 · " + save_slot.error_message)
		return false
	_hud.show_save_status("저장 완료")
	return true


func load_game() -> bool:
	if not connect_test_regions:
		return false
	var snapshot := save_slot.read_snapshot()
	if snapshot.is_empty():
		_hud.show_save_status("불러오기 실패 · " + save_slot.error_message)
		return false
	var has_monsters: bool = snapshot["version"] >= SaveSlot.MONSTER_VERSION
	var world := _regions.validate_restore(snapshot["world"], actor, _monster if has_monsters else null)
	if world.is_empty():
		_hud.show_save_status("불러오기 실패 · 지역·시드·좌표를 확인하세요")
		return false

	var monster := {}
	if has_monsters:
		monster = _validate_saved_monster(snapshot["monsters"], world)
		if monster.is_empty():
			_hud.show_save_status("불러오기 실패 · 몬스터 저장 데이터가 손상됐습니다")
			return false

	var inventory_data: Variant = snapshot["inventory"] if snapshot["version"] == SaveSlot.VERSION else {}
	var quantities: Variant = inventory.validate_snapshot(inventory_data)
	if quantities == null:
		_hud.show_save_status("불러오기 실패 · 인벤토리 저장 데이터가 손상됐습니다")
		return false

	# 캐릭터도 내부 검증을 마친 뒤에만 적용한다. UI에는 전체 복원이 끝난 뒤 알린다.
	if not character_state.restore_snapshot(snapshot["character"], _save_skill_definitions, false):
		_hud.show_save_status("불러오기 실패 · 캐릭터 데이터가 손상됐습니다")
		return false
	_regions.restore_seeds(world)
	if has_monsters:
		_monster.restore_snapshot(monster)
	var inventory_changed := inventory.apply_validated_snapshot(quantities, false)
	_combat.cancel_on_defeat()
	_player_input.clear_requests()
	_respawn_remaining = 0.0
	actor.velocity = Vector3.ZERO
	_guard_marker.hide()
	_hide_interaction_prompts()
	_relocate_and_refresh(world["position"])
	_hud.show_region(_regions.active_region)
	character_state.skills.changed.emit()
	if inventory_changed:
		inventory.changed.emit()
	_hud.show_save_status("불러오기 완료")
	return true


func _validate_saved_monster(monsters: Dictionary, world: Dictionary) -> Dictionary:
	if monsters.size() != 1 or not monsters.has(_monster.save_id):
		return {}
	var monster := _monster.validate_restore(monsters[_monster.save_id])
	if monster.is_empty():
		return {}
	var position: Vector3 = monster["position"]
	if not _regions.can_place_saved_body(_monster, position, world["obstacles"], actor):
		return {}
	if monster["alive"]:
		# 두 몸체의 현재 위치 대신 복원될 두 위치의 겹침을 확인한다.
		var player_shape := actor.get_node("Collision").shape as CapsuleShape3D
		var monster_shape := _monster.get_node("Collision").shape as CapsuleShape3D
		var separation := Space.horizontal(position - world["position"])
		if separation.length() < player_shape.radius + monster_shape.radius:
			return {}
	return monster
