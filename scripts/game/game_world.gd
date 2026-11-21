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

const HIT_HEIGHT := Space.HIT_HEIGHT
const MONSTER_LAYER := 2
const RESPAWN_DELAY := 1.2

@export var connect_test_regions := true

var character_state: CharacterState
var player_fighter := Fighter.new(100, DefenseProfile.new())
var _combat: PlayerCombat
var _respawn_remaining := 0.0
var _spawn: Vector3

@onready var _monster: Monster = $Monster
@onready var _player_sprite: Sprite3D = $Actor/CharacterSprite
@onready var _guard_marker: MeshInstance3D = $GuardMarker
@onready var _aim_marker: MeshInstance3D = $AimMarker
@onready var _training_station: TrainingStation = $TrainingStation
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

	_hud.bind(character_state, TRAINING_SLASH, camera, actor, player_fighter, _monster)
	if connect_test_regions:
		_regions.build($Terrain)
		_regions.region_changed.connect(_hud.show_region)
		_regions.update_player_position(actor.global_position)
	_player_input.configure(player_fighter, character_state.skills, TRAINING_SLASH.skill_id, _hud.is_over_panel)
	_combat = PlayerCombat.new(actor, camera, _monster, player_fighter,
		character_state.skills, $Actor/AttackMotion, TRAINING_SLASH)
	_combat.result_changed.connect(_hud.refresh_health)
	player_fighter.defeated.connect(_on_player_defeated)


func _physics_process(delta: float) -> void:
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
	_training_station.update_interaction(actor, character_state.skills, _player_input.training_requested)
	_player_input.training_requested = false

	var facing := _combat.shown_facing()
	_aim_marker.global_position = actor.global_position + Vector3(facing.x, 0.08, facing.y) * 0.88
	_combat.update_motion()
	_guard_marker.visible = player_fighter.guarding
	_guard_marker.global_position = actor.global_position + Vector3(facing.x * 0.72, 0.58, facing.y * 0.72)
	_guard_marker.rotation.y = atan2(-facing.x, -facing.y)
	_player_sprite.modulate = Color("#9be8ff") if player_fighter.evading else Color.WHITE


func _on_player_defeated() -> void:
	_respawn_remaining = RESPAWN_DELAY
	_combat.cancel_on_defeat()
	_player_input.clear_requests()
	actor.velocity = Vector3.ZERO
	_guard_marker.hide()
	_aim_marker.hide()
	_training_station.prompt.hide()
	_player_sprite.modulate = Color("#625662")


func _respawn() -> void:
	actor.global_position = _spawn
	actor.reset_physics_interpolation()
	player_fighter.restore()
	_player_sprite.modulate = Color.WHITE
	_aim_marker.show()
	_follow_actor()
	if connect_test_regions:
		_regions.update_player_position(actor.global_position)
	_hud.refresh_health()
