extends RefCounted

const Site = preload("res://scripts/gathering/gathering_resource.gd")
const Inventory = preload("res://scripts/inventory/inventory.gd")
const Settings = preload("res://scripts/gathering/gathering_settings.gd")
const PlayerInput = preload("res://scripts/game/player_input.gd")
const Item = preload("res://data/items/item_definition.gd")

signal gathered(item: Item, quantity: int)
signal payout_failed

var target: Site
var _elapsed := 0.0
var _actor: CharacterBody3D
var _inventory: Inventory
var _settings: Settings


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
	var item := target.item
	var quantity := target.harvest(_inventory)
	if quantity == 0:
		stop()
		payout_failed.emit()
		return
	if not target.can_harvest():
		stop()
	gathered.emit(item, quantity)
