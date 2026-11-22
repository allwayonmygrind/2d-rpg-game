extends MarginContainer
## 인벤토리에 명시된 장비 분류만 조회한다. 장착 상태와 효과 계산은 별도 시스템에서 연결한다.

const Inventory = preload("res://scripts/inventory/inventory.gd")
const STACK_BELOW_WIDTH := 540.0
const CATEGORIES := {
	&"weapon": "무기",
	&"defense_equipment": "방어장비",
	&"armor": "방어구",
	&"accessory": "장신구",
}

var _inventory: Inventory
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
	resized.connect(_layout_cards)
	_layout_cards()
	_refresh()


func bind_inventory(inventory: Inventory) -> void:
	if _inventory != null:
		_inventory.changed.disconnect(_refresh)
	_inventory = inventory
	_inventory.changed.connect(_refresh)
	_refresh()


func _layout_cards() -> void:
	_cards.vertical = size.x < STACK_BELOW_WIDTH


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


func _show_details(index: int) -> void:
	var item := _inventory.get_definition(_items.get_item_metadata(index))
	_selection_hint.hide()
	_details.show()
	_detail_name.text = item.display_name
	_detail_type.text = "분류 · %s" % CATEGORIES[item.category]
	_description.text = item.description if not item.description.is_empty() else "설명 정보 없음"
