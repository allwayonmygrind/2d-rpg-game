extends RefCounted

const Site = preload("res://scripts/gathering/gathering_resource.gd")
const Inventory = preload("res://scripts/inventory/inventory.gd")
const Settings = preload("res://scripts/gathering/gathering_settings.gd")
const PlayerInput = preload("res://scripts/game/player_input.gd")
const Item = preload("res://data/items/item_definition.gd")
const Profile = preload("res://data/gathering/gathering_profile.gd")
const MeleeEffect = preload("res://data/skills/melee_skill_effect.gd")
const Rules = preload("res://scripts/combat/combat_rules.gd")
const Space = preload("res://scripts/experiments/hybrid_combat_space.gd")

const INTERACTION_PREVIEW_XP := 3
enum Method { INTERACTION, BASIC, SKILL }

## 시험용 XP는 성공한 지급을 비교하기 위한 값이며 캐릭터에 기록하지 않는다.
signal gathered(item: Item, quantity: int, preview_xp: int)
signal harvest_completed(item_id: StringName, method: Method)
signal payout_failed

var target: Site
var _elapsed := 0.0
var _actor: CharacterBody3D
var _inventory: Inventory
var _settings: Settings
var _basic_profile := Profile.new(1, 1, 2)
var _skill_profile := Profile.new(1, 4, 1)


func _init(actor: CharacterBody3D, inventory: Inventory, settings: Settings) -> void:
	_actor = actor
	_inventory = inventory
	_settings = settings


func stop() -> void:
	target = null
	_elapsed = 0.0


func advance(delta: float, offered: Site, input: PlayerInput, interrupted: bool) -> void:
	var hold := _settings.mode == Settings.Mode.HOLD
	if interrupted or (hold and not input.interaction_held):
		stop()
		return
	if hold and input.interaction_released:
		stop()
	if target == null:
		if input.interaction_requested and offered != null and offered.can_harvest():
			target = offered
		return
	if (not hold and input.interaction_requested) or not target.can_harvest() or not target.can_reach(_actor):
		stop()
		return

	_elapsed += delta
	if _elapsed < target.action_interval:
		return
	_elapsed -= target.action_interval
	if not _grant(target, target.units_per_action, 0, INTERACTION_PREVIEW_XP, Method.INTERACTION) or not target.can_harvest():
		stop()


func harvest_impact(facing: Vector2, reach: float, half_angle: float, effect: MeleeEffect, sites: Node3D) -> void:
	stop()
	var profile := _basic_profile
	var method := Method.BASIC
	if effect != null:
		profile = effect.gathering_profile if effect.gathering_profile != null else _skill_profile
		method = Method.SKILL
	var minimum_dot := cos(deg_to_rad(half_angle))
	for site: Site in sites.get_children():
		var offset := Space.horizontal(site.global_position - _actor.global_position)
		if site.has_resources() and Rules.is_in_melee_arc(offset, facing, reach, minimum_dot) and site.has_clear_path_from(_actor):
			_grant(site, profile.quantity, profile.loss, profile.preview_xp, method)


func _grant(site: Site, requested_quantity: int, loss: int, preview_xp: int, method: Method) -> bool:
	var quantity := site.harvest(_inventory, requested_quantity, loss)
	if quantity == 0:
		payout_failed.emit()
		return false
	gathered.emit(site.item, quantity, preview_xp)
	harvest_completed.emit(site.item.item_id, method)
	return true
