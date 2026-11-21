extends Node3D

const Item = preload("res://data/items/item_definition.gd")
const Inventory = preload("res://scripts/inventory/inventory.gd")
const Space = preload("res://scripts/experiments/hybrid_combat_space.gd")
const SaveValues = preload("res://scripts/save/save_values.gd")

enum Kind { TREE, ORE }

@export var save_id: String
@export var kind := Kind.TREE
@export var item: Item
@export var marker_color := Color.WHITE
@export var max_quantity := 10
@export var units_per_action := 2
@export var action_interval := 0.8
@export var interaction_radius := 1.45

var remaining := 0
var _material := StandardMaterial3D.new()

@onready var prompt: Label3D = $Prompt


func _ready() -> void:
	$Trunk.material_override = _material
	$Ore.material_override = _material
	$Trunk.visible = kind == Kind.TREE
	$Ore.visible = kind == Kind.ORE
	restore_remaining(max_quantity)


func can_reach(actor: CharacterBody3D) -> bool:
	return item != null and actor.global_position.distance_to(global_position) <= interaction_radius and \
		has_clear_path_from(actor)


func has_clear_path_from(actor: CharacterBody3D) -> bool:
	return Space.trace_world(actor, global_position + Space.HIT_HEIGHT, [actor.get_rid()]).is_empty()


func has_resources() -> bool:
	return item != null and remaining > 0


func can_harvest() -> bool:
	return has_resources() and units_per_action > 0 and action_interval > 0.0


func harvest(inventory: Inventory, requested_quantity: int, requested_loss := 0) -> int:
	if not has_resources() or requested_quantity <= 0 or requested_loss < 0:
		return 0
	# 마지막 타격에서는 실제 획득분을 먼저 배정하고 남는 양에서만 손실을 뺀다.
	var amount := mini(remaining, requested_quantity)
	var loss := mini(remaining - amount, requested_loss)
	if not inventory.add_item(item.item_id, amount):
		return 0
	restore_remaining(remaining - amount - loss)
	return amount


func show_prompt(shown: bool, active := false) -> void:
	prompt.visible = shown
	if shown:
		var resource_name := "나무" if kind == Kind.TREE else "광석"
		if remaining == 0:
			prompt.text = "%s 고갈" % resource_name
		elif active:
			prompt.text = "%s 채집 중 · 남은 양 %d" % [resource_name, remaining]
		else:
			prompt.text = "E  %s 채집 · 남은 양 %d" % [resource_name, remaining]


func is_valid_saved_quantity(value: Variant) -> bool:
	return SaveValues.is_integer(value, 0) and int(value) <= max_quantity


func restore_remaining(quantity: int) -> void:
	remaining = quantity
	_material.albedo_color = marker_color if remaining > 0 else marker_color.darkened(0.55)
	$Crown.visible = kind == Kind.TREE and remaining > 0
