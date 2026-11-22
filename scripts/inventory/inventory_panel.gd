extends PanelContainer

const Inventory = preload("res://scripts/inventory/inventory.gd")
const ITEM_ROW_BACKGROUND := Color(0.095, 0.135, 0.205, 0.86)

var _inventory: Inventory
var _item_ids: Array[StringName] = []

@onready var _list: ItemList = $Content/Items
@onready var _description: Label = $Content/Description


func bind_inventory(inventory: Inventory) -> void:
	_inventory = inventory
	_inventory.changed.connect(_refresh)
	_list.item_selected.connect(_show_description)
	_refresh()


func _refresh() -> void:
	var ids := _inventory.get_item_ids()
	ids.sort()
	var selected: StringName = &""
	var selection := _list.get_selected_items()
	if not selection.is_empty():
		selected = _item_ids[selection[0]]
	if ids != _item_ids:
		_list.clear()
		_item_ids = ids
		for item_id in _item_ids:
			var index := _list.add_item("")
			_list.set_item_custom_bg_color(index, ITEM_ROW_BACKGROUND)
	for index in range(_item_ids.size()):
		var item_id := _item_ids[index]
		var item := _inventory.get_definition(item_id)
		var text := "%s × %d" % [item.display_name, _inventory.get_quantity(item_id)]
		_list.set_item_text(index, text)
		_list.set_item_tooltip(index, text)
	if _item_ids.is_empty():
		_description.text = "보유한 아이템이 없습니다."
		return
	var index := maxi(0, _item_ids.find(selected))
	_list.select(index)
	_show_description(index)


func _show_description(index: int) -> void:
	_description.text = _inventory.get_definition(_item_ids[index]).description
