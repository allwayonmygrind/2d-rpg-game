extends Node3D

const Item = preload("res://data/items/item_definition.gd")
const Inventory = preload("res://scripts/inventory/inventory.gd")
const Space = preload("res://scripts/experiments/hybrid_combat_space.gd")

const INTERACTION_RADIUS := 1.45

@export var item: Item
@export var marker_color := Color.WHITE

@onready var prompt: Label3D = $Prompt


func _ready() -> void:
	if item == null:
		return
	var material := StandardMaterial3D.new()
	material.albedo_color = marker_color
	$Marker.material_override = material
	prompt.text = "E  %s 획득" % item.display_name


func can_reach(actor: CharacterBody3D) -> bool:
	return item != null and actor.global_position.distance_to(global_position) <= INTERACTION_RADIUS and \
		Space.trace_world(actor, global_position + Space.HIT_HEIGHT, [actor.get_rid()]).is_empty()


func collect(inventory: Inventory) -> bool:
	return item != null and inventory.add_item(item.item_id, 1)
