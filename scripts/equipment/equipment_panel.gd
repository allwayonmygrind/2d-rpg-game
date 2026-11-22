extends MarginContainer
## 인벤토리와 장착 상태를 표시하고 장착·해제 요청을 전달한다.

const Inventory = preload("res://scripts/inventory/inventory.gd")
const Equipment = preload("res://scripts/equipment/equipment_state.gd")
const STACK_BELOW_WIDTH := 540.0
const CARDS_MAX_WIDTH := 840.0
const SIDE_PADDING := 12
const CATEGORIES := {
	&"weapon": "무기",
	&"defense_equipment": "방어장비",
	&"armor": "방어구",
	&"accessory": "장신구",
}

var _inventory: Inventory
var _equipment: Equipment
var _category_id := &"weapon"

@onready var _cards: BoxContainer = %Cards
@onready var _categories: HFlowContainer = %Categories
@onready var _items: ItemList = %Items
@onready var _summary: Label = %Summary
@onready var _empty: Label = %Empty
@onready var _selection_hint: Label = %SelectionHint
@onready var _details: VBoxContainer = %Details
@onready var _detail_name: Label = %DetailName
@onready var _detail_type: Label = %DetailType
@onready var _description: Label = %Description
@onready var _equip: Button = %Equip
@onready var _slots: VBoxContainer = %Slots


func _ready() -> void:
	var group := ButtonGroup.new()
	for id in CATEGORIES:
		var button := Button.new()
		button.name = id
		button.text = CATEGORIES[id]
		button.toggle_mode = true
		button.button_group = group
		button.flat = id != _category_id
		button.set_pressed_no_signal(id == _category_id)
		button.pressed.connect(_change_category.bind(id))
		_categories.add_child(button)
	_items.item_selected.connect(_show_details)
	_equip.pressed.connect(_equip_selected)
	for row in _slots.get_children():
		row.get_node("Row/Unequip").pressed.connect(_unequip.bind(row.get_meta(&"slot_id")))
	var page := get_parent() as ScrollContainer
	if page != null:
		page.resized.connect(_layout_cards)
	else:
		resized.connect(_layout_cards)
	_layout_cards()
	_refresh()


func bind_equipment(inventory: Inventory, equipment: Equipment) -> void:
	if _inventory != null:
		_inventory.changed.disconnect(_refresh)
	if _equipment != null:
		_equipment.changed.disconnect(_refresh_slots)
	_inventory = inventory
	_equipment = equipment
	_inventory.changed.connect(_refresh)
	_equipment.changed.connect(_refresh_slots)
	_refresh()


func _layout_cards() -> void:
	var page := get_parent() as ScrollContainer
	var width := page.size.x if page != null else size.x
	var margin := maxi(SIDE_PADDING, floori((width - CARDS_MAX_WIDTH) * 0.5))
	add_theme_constant_override(&"margin_left", margin)
	add_theme_constant_override(&"margin_right", margin)
	_cards.vertical = width < STACK_BELOW_WIDTH


func _change_category(id: StringName) -> void:
	if id == _category_id:
		return
	_category_id = id
	for button: Button in _categories.get_children():
		button.flat = button.name != id
	_items.deselect_all()
	_refresh()


func _refresh() -> void:
	var selected_id := &""
	var selected := _items.get_selected_items()
	if not selected.is_empty():
		selected_id = _items.get_item_metadata(selected[0])
	_items.clear()

	var total := 0
	var overflowed := false
	if _inventory != null:
		var ids := _inventory.get_item_ids()
		ids.sort()
		for id in ids:
			var item := _inventory.get_definition(id)
			if item == null or item.category != _category_id:
				continue
			var quantity := _inventory.get_quantity(id)
			var index := _items.add_item("%s × %d" % [item.display_name, quantity])
			_items.set_item_metadata(index, id)
			if id == selected_id:
				_items.select(index)
			if quantity > Inventory.MAX_QUANTITY - total:
				overflowed = true
			else:
				total += quantity

	var quantity_text := "%d개" % total if not overflowed else "%d개 초과" % Inventory.MAX_QUANTITY
	_summary.text = "종류 %d종 · 총수량 %s" % [_items.item_count, quantity_text]
	_items.visible = _items.item_count > 0
	_empty.visible = not _items.visible
	selected = _items.get_selected_items()
	_selection_hint.visible = selected.is_empty()
	_details.visible = not selected.is_empty()
	if _details.visible:
		_show_details(selected[0])
	_refresh_slots()


func _show_details(index: int) -> void:
	var item := _inventory.get_definition(_items.get_item_metadata(index))
	_selection_hint.hide()
	_details.show()
	_detail_name.text = item.display_name
	_detail_type.text = "분류 · %s" % CATEGORIES[item.category]
	_description.text = item.description if not item.description.is_empty() else "설명 정보 없음"
	_refresh_equip_button(item.item_id)


func _refresh_equip_button(item_id: StringName) -> void:
	_equip.visible = Equipment.SLOT_CATEGORIES.has(_category_id)
	_equip.disabled = _equipment == null or not _equipment.can_equip(_category_id, item_id)
	_equip.tooltip_text = "현재 장비를 먼저 해제하세요." if _equip.disabled else ""


func _refresh_slots() -> void:
	if _equipment == null:
		return
	var selected := _items.get_selected_items()
	if not selected.is_empty():
		_refresh_equip_button(_items.get_item_metadata(selected[0]))
	for row in _slots.get_children():
		var slot: StringName = row.get_meta(&"slot_id")
		var item := _inventory.get_definition(_equipment.get_item_id(slot))
		var status := row.get_node("Row/Status") as Label
		var unequip := row.get_node("Row/Unequip") as Button
		status.text = item.display_name if item != null else "미장착"
		status.tooltip_text = item.display_name if item != null else ""
		unequip.visible = item != null
		unequip.disabled = not _equipment.can_unequip(slot)
		unequip.tooltip_text = "인벤토리 수량 한도에 도달했습니다." if unequip.disabled else ""


func _equip_selected() -> void:
	var selected := _items.get_selected_items()
	if _equipment != null and not selected.is_empty():
		_equipment.equip(_category_id, _items.get_item_metadata(selected[0]))


func _unequip(slot: StringName) -> void:
	if _equipment != null:
		_equipment.unequip(slot)
