extends MarginContainer
## 인벤토리와 장착 상태를 표시하고 장착·해제 요청을 전달한다.

const Inventory = preload("res://scripts/inventory/inventory.gd")
const Equipment = preload("res://scripts/equipment/equipment_state.gd")
const STACK_BELOW_WIDTH := 540.0
const CARDS_MAX_WIDTH := 960.0
const SIDE_PADDING := 12
const CATEGORIES := {
	&"": "전체",
	&"weapon": "무기",
	&"defense_equipment": "방어장비",
	&"armor": "방어구",
	&"accessory": "장신구",
}

var _inventory: Inventory
var _equipment: Equipment
var _category_id := &""
var _inspected_slot := &""
var _menu_item := {}
var _drag_item := {}
var _slot_styles: Dictionary[PanelContainer, StyleBox] = {}
var _drop_outline := StyleBoxFlat.new()
var _reject_outline := StyleBoxFlat.new()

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
@onready var _slots: Control = %Slots
@onready var _accessory_info: PanelContainer = %AccessoryInfo
@onready var _mounted_count: Label = %MountedCount
@onready var _mounted_names: Dictionary[StringName, Label] = {
	&"weapon": %WeaponSummary,
	&"defense_equipment": %DefenseSummary,
}
@onready var _search: LineEdit = %Search
@onready var _context: PanelContainer = %Context
@onready var _transfer: Button = %Transfer


func _ready() -> void:
	var group := ButtonGroup.new()
	for id in CATEGORIES:
		var button := Button.new()
		button.name = &"All" if id.is_empty() else id
		button.set_meta(&"category_id", id)
		button.text = CATEGORIES[id]
		button.toggle_mode = true
		button.button_group = group
		button.flat = id != _category_id
		button.set_pressed_no_signal(id == _category_id)
		button.pressed.connect(_change_category.bind(id))
		_categories.add_child(button)
	_items.item_selected.connect(_show_details)
	_items.item_activated.connect(_equip_item_at)
	_items.gui_input.connect(_on_list_input)
	_items.set_drag_forwarding(_drag_owned, _can_return_to_list, _drop_on_list)
	_empty.set_drag_forwarding(Callable(), _can_return_to_list, _drop_on_list)
	_search.text_changed.connect(_refresh.unbind(1))
	_equip.pressed.connect(_equip_selected)
	_transfer.pressed.connect(_transfer_context_item)
	(%Inspect as Button).pressed.connect(_inspect_context_item)
	(%Dismiss as Button).pressed.connect(close_context_menu)
	(%GearPage as Button).pressed.connect(_show_accessory_page.bind(false))
	(%AccessoryPage as Button).pressed.connect(_show_accessory_page.bind(true))
	visibility_changed.connect(close_context_menu)
	_prepare_slots()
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
	if get_theme_constant(&"margin_left") != margin:
		add_theme_constant_override(&"margin_left", margin)
		add_theme_constant_override(&"margin_right", margin)
	_cards.vertical = width < STACK_BELOW_WIDTH
	if _context.visible:
		_clamp_context(_context.position)


func _show_accessory_page(show_accessories: bool) -> void:
	_slots.visible = not show_accessories
	_accessory_info.visible = show_accessories


func _change_category(id: StringName) -> void:
	if id == _category_id:
		return
	_category_id = id
	_inspected_slot = &""
	for button: Button in _categories.get_children():
		button.flat = button.get_meta(&"category_id") != id
	_items.deselect_all()
	_refresh()


func _refresh() -> void:
	close_context_menu()
	var selected_id := &""
	var selected := _items.get_selected_items()
	if not selected.is_empty():
		selected_id = _items.get_item_metadata(selected[0])
	_items.clear()

	var total := 0
	var overflowed := false
	var query := _search.text.strip_edges()
	if _inventory != null:
		var ids := _inventory.get_item_ids()
		ids.sort()
		for id in ids:
			var item := _inventory.get_definition(id)
			if item == null or item.category.is_empty() or not CATEGORIES.has(item.category):
				continue
			if not _category_id.is_empty() and item.category != _category_id:
				continue
			if not query.is_empty() and item.display_name.findn(query) < 0:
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
	if not selected.is_empty():
		_show_details(selected[0])
	elif _inspected_slot.is_empty():
		_clear_details()
	_refresh_slots()


func _show_details(index: int) -> void:
	_inspected_slot = &""
	_show_item_details(_items.get_item_metadata(index), true)


func _show_item_details(item_id: StringName, owned: bool) -> void:
	var item := _inventory.get_definition(item_id)
	var slot := _equipment.get_slot_for_item(item_id) if _equipment != null else &""
	_selection_hint.hide()
	_details.show()
	_detail_name.text = item.display_name
	_detail_type.text = "분류 · %s" % CATEGORIES[item.category]
	if item.category == &"armor" and not slot.is_empty():
		_detail_type.text += " · " + (_mounted_names[slot].get_meta(&"caption") as Label).text
	_description.text = item.description if not item.description.is_empty() else "설명 정보 없음"
	_equip.visible = owned and not slot.is_empty()
	_equip.disabled = _equipment == null or not _equipment.can_equip(slot, item_id)
	_equip.tooltip_text = "현재 장비를 먼저 해제하세요." if _equip.disabled else ""


func _clear_details() -> void:
	_details.hide()
	_selection_hint.show()


func _refresh_slots() -> void:
	close_context_menu()
	if _equipment == null:
		_mounted_count.text = "0 / %d" % Equipment.SLOT_CATEGORIES.size()
		return
	var selected := _items.get_selected_items()
	if not selected.is_empty():
		_show_details(selected[0])
	elif not _inspected_slot.is_empty():
		var inspected := _equipment.get_item_id(_inspected_slot)
		if inspected.is_empty():
			_inspected_slot = &""
			_clear_details()
		else:
			_show_item_details(inspected, false)
	var mounted := 0
	for row in _slot_styles:
		var slot: StringName = row.get_meta(&"slot_id")
		var item := _inventory.get_definition(_equipment.get_item_id(slot))
		var status := row.get_node("Row/Status") as Label
		var unequip := row.get_node("Row/Unequip") as Button
		status.text = item.display_name if item != null else "미장착"
		var summary_label := _mounted_names[slot]
		summary_label.text = status.text
		summary_label.tooltip_text = status.text if item != null else ""
		if Equipment.SLOT_CATEGORIES[slot] == &"armor":
			var title := summary_label.get_meta(&"caption") as Label
			title.visible = item != null
			summary_label.visible = item != null
		if item != null:
			mounted += 1
		row.tooltip_text = item.display_name if item != null else ""
		unequip.visible = item != null
		unequip.disabled = not _equipment.can_unequip(slot)
		unequip.tooltip_text = "인벤토리 수량 한도에 도달했습니다." if unequip.disabled else ""
	_mounted_count.text = "%d / %d" % [mounted, Equipment.SLOT_CATEGORIES.size()]


func _equip_selected() -> void:
	var selected := _items.get_selected_items()
	if not selected.is_empty():
		_equip_item_at(selected[0])


func _equip_item_at(index: int) -> void:
	if _equipment == null or index < 0 or index >= _items.item_count:
		return
	var item_id: StringName = _items.get_item_metadata(index)
	_equipment.equip(_equipment.get_slot_for_item(item_id), item_id)


func _unequip(slot: StringName) -> void:
	if _equipment != null:
		_equipment.unequip(slot)


func _prepare_slots() -> void:
	for child in _slots.get_children():
		var slot := child as PanelContainer
		if slot == null or not slot.has_meta(&"slot_id"):
			continue
		_slot_styles[slot] = slot.get_theme_stylebox(&"panel")
		var id: StringName = slot.get_meta(&"slot_id")
		var title: String = slot.get_meta(&"slot_title")
		(slot.get_node("Row/Type") as Label).text = title
		if Equipment.SLOT_CATEGORIES[id] == &"armor":
			_add_armor_summary(id, title)
		slot.get_node("Row/Unequip").pressed.connect(_unequip.bind(id))
		slot.gui_input.connect(_on_slot_input.bind(id, slot))
		slot.set_drag_forwarding(_drag_equipped.bind(id, slot), _can_drop_on_slot.bind(id), _drop_on_slot.bind(id))
	var base := _slot_styles[_slots.get_node("Weapon") as PanelContainer] as StyleBoxFlat
	_drop_outline = base.duplicate()
	_reject_outline = base.duplicate()
	_drop_outline.border_color = Color("#80cbb7")
	_drop_outline.bg_color = Color("#204741")
	_reject_outline.border_color = Color("#98656c")


func _add_armor_summary(id: StringName, title: String) -> void:
	var caption := Label.new()
	caption.text = title
	caption.theme_type_variation = &"MutedLabel"
	caption.hide()
	%Rows.add_child(caption)
	var name_label := Label.new()
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.mouse_filter = Control.MOUSE_FILTER_PASS
	name_label.set_meta(&"caption", caption)
	name_label.hide()
	%Rows.add_child(name_label)
	_mounted_names[id] = name_label


func _on_slot_input(event: InputEvent, slot: StringName, control: Control) -> void:
	if not (event is InputEventMouseButton and event.pressed) or _equipment == null:
		return
	var item_id := _equipment.get_item_id(slot)
	if item_id.is_empty():
		return
	if event.button_index == MOUSE_BUTTON_LEFT and event.double_click:
		_unequip(slot)
	elif event.button_index == MOUSE_BUTTON_RIGHT:
		_open_context(item_id, slot, control.get_global_transform() * event.position)


func _drag_owned(point: Vector2) -> Variant:
	var index := _items.get_item_at_position(point, true)
	return null if index < 0 else _start_drag(_items.get_item_metadata(index), &"", _items)


func _drag_equipped(_point: Vector2, slot: StringName, origin: Control) -> Variant:
	return null if _equipment == null else _start_drag(_equipment.get_item_id(slot), slot, origin)


func _start_drag(item_id: StringName, slot: StringName, origin: Control) -> Variant:
	if _equipment == null or item_id.is_empty():
		return null
	close_context_menu()
	var item := _inventory.get_definition(item_id)
	var preview := PanelContainer.new()
	preview.theme = theme
	preview.scale = get_global_transform().get_scale()
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var label := Label.new()
	label.text = item.display_name
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview.add_child(label)
	origin.set_drag_preview(preview)
	_drag_item = {"panel": self, "id": item_id, "slot": slot}
	if slot.is_empty():
		for target in _slot_styles:
			var target_id: StringName = target.get_meta(&"slot_id", &"")
			var allowed := _can_drop_on_slot(Vector2.ZERO, _drag_item, target_id)
			target.add_theme_stylebox_override(&"panel", _drop_outline if allowed else _reject_outline)
	return _drag_item


func _can_drop_on_slot(_point: Vector2, data: Variant, slot: StringName) -> bool:
	return _is_own_drag(data) and data["slot"] == &"" and _equipment.can_equip(slot, data["id"])


func _drop_on_slot(point: Vector2, data: Variant, slot: StringName) -> void:
	if _can_drop_on_slot(point, data, slot):
		_equipment.equip(slot, data["id"])


func _can_return_to_list(_point: Vector2, data: Variant) -> bool:
	return _is_own_drag(data) and not data["slot"].is_empty() and \
		_equipment.get_item_id(data["slot"]) == data["id"] and _equipment.can_unequip(data["slot"])


func _drop_on_list(point: Vector2, data: Variant) -> void:
	if _can_return_to_list(point, data):
		_unequip(data["slot"])


func _is_own_drag(data: Variant) -> bool:
	return _equipment != null and data is Dictionary and not _drag_item.is_empty() and data == _drag_item


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END and not _drag_item.is_empty():
		for slot in _slot_styles:
			slot.add_theme_stylebox_override(&"panel", _slot_styles[slot])
		_drag_item = {}


func _on_list_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		var index := _items.get_item_at_position(event.position, true)
		if index >= 0:
			_open_context(_items.get_item_metadata(index), &"", _items.get_global_transform() * event.position)


func _open_context(item_id: StringName, slot: StringName, pointer: Vector2) -> void:
	if _equipment == null:
		return
	var owned := slot.is_empty()
	_menu_item = {"id": item_id, "slot": slot, "quantity": _inventory.get_quantity(item_id)}
	_transfer.text = "장착" if owned else "해제"
	var can_transfer := _equipment.can_equip(_equipment.get_slot_for_item(item_id), item_id) if owned \
		else _equipment.can_unequip(slot)
	_transfer.disabled = not can_transfer
	_context.scale = get_global_transform().get_scale()
	_context.size = _context.get_combined_minimum_size()
	_clamp_context(pointer + Vector2(6, 6))
	_context.show()


func _clamp_context(pointer: Vector2) -> void:
	var bounds := get_viewport().get_visible_rect()
	var end := (bounds.end - _context.size * _context.scale).max(bounds.position)
	_context.position = pointer.clamp(bounds.position, end)


func close_context_menu() -> bool:
	if not _context.visible:
		return false
	_context.hide()
	_menu_item = {}
	return true


func _input(event: InputEvent) -> void:
	if _context.visible and event is InputEventMouseButton and event.pressed and \
			not _context.get_global_rect().has_point(event.position):
		close_context_menu()
		get_viewport().set_input_as_handled()


func _context_item_is_current() -> bool:
	if _menu_item.is_empty():
		return false
	var slot: StringName = _menu_item["slot"]
	var id: StringName = _menu_item["id"]
	if not slot.is_empty():
		return _equipment.get_item_id(slot) == id
	return _inventory.get_quantity(id) == _menu_item["quantity"] and _inventory.has_item(id)


func _transfer_context_item() -> void:
	var data := _menu_item
	var current := _context_item_is_current()
	close_context_menu()
	if not current:
		return
	if data["slot"].is_empty():
		_equipment.equip(_equipment.get_slot_for_item(data["id"]), data["id"])
	else:
		_unequip(data["slot"])


func _inspect_context_item() -> void:
	var data := _menu_item
	var current := _context_item_is_current()
	close_context_menu()
	if not current:
		return
	_inspected_slot = data["slot"]
	_items.deselect_all()
	if _inspected_slot.is_empty():
		for index in _items.item_count:
			if _items.get_item_metadata(index) == data["id"]:
				_items.select(index)
				break
	_show_item_details(data["id"], _inspected_slot.is_empty())
	var page := get_parent() as ScrollContainer
	if page != null:
		page.ensure_control_visible.call_deferred(_details)
