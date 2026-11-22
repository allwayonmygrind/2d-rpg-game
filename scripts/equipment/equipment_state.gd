extends RefCounted
## 캐릭터 한 명의 장착 상태. 장착품은 인벤토리 스택과 별도로 보관한다.

const Inventory = preload("res://scripts/inventory/inventory.gd")
const SLOT_CATEGORIES := {
	&"weapon": &"weapon",
	&"defense_equipment": &"defense_equipment",
	&"head": &"armor",
	&"torso": &"armor",
	&"shoulders": &"armor",
	&"arms": &"armor",
	&"wrists": &"armor",
	&"hands": &"armor",
	&"waist": &"armor",
	&"legs": &"armor",
	&"feet": &"armor",
}

signal changed

var _inventory: Inventory
# 각 슬롯에 한 개의 실물을 보관한다. 같은 정의의 나머지 실물은 인벤토리에 남는다.
var _equipped: Dictionary[StringName, StringName] = {}


func _init(inventory: Inventory) -> void:
	_inventory = inventory


func get_item_id(slot: StringName) -> StringName:
	return _equipped.get(slot, &"")


func get_slot_for_item(item_id: StringName) -> StringName:
	var item := _inventory.get_definition(item_id)
	if item == null:
		return &""
	var slot := item.armor_part if item.category == &"armor" else item.category
	return slot if SLOT_CATEGORIES.get(slot, &"") == item.category else &""


func can_equip(slot: StringName, item_id: StringName) -> bool:
	return not slot.is_empty() and get_item_id(slot).is_empty() and \
		get_slot_for_item(item_id) == slot and _inventory.has_item(item_id)


func equip(slot: StringName, item_id: StringName) -> bool:
	if not can_equip(slot, item_id) or not _inventory.remove_item(item_id, 1, false):
		return false
	_equipped[slot] = item_id
	_notify_transfer()
	return true


func can_unequip(slot: StringName) -> bool:
	var item_id := get_item_id(slot)
	return not item_id.is_empty() and _inventory.get_quantity(item_id) < Inventory.MAX_QUANTITY


func unequip(slot: StringName) -> bool:
	if not can_unequip(slot) or not _inventory.add_item(get_item_id(slot), 1, false):
		return false
	_equipped.erase(slot)
	_notify_transfer()
	return true


func save_snapshot() -> Dictionary:
	var snapshot := {}
	for slot in _equipped:
		snapshot[String(slot)] = String(_equipped[slot])
	return snapshot


## 각 슬롯의 문자열 ID가 1개 장착을 뜻한다. 저장 데이터에 별도 수량 필드는 없다.
func validate_snapshot(snapshot: Variant, allow_armor := true) -> Variant:
	if not snapshot is Dictionary or snapshot.size() > SLOT_CATEGORIES.size():
		return null
	var restored: Dictionary[StringName, StringName] = {}
	for key in snapshot:
		var value: Variant = snapshot[key]
		if not key is String or not value is String or value.is_empty():
			return null
		var slot := StringName(key)
		var item_id := StringName(value)
		if slot.is_empty() or get_slot_for_item(item_id) != slot:
			return null
		if not allow_armor and SLOT_CATEGORIES[slot] == &"armor":
			return null
		restored[slot] = item_id
	return restored


func apply_validated_snapshot(restored: Dictionary[StringName, StringName], notify := true) -> bool:
	if _equipped == restored:
		return false
	_equipped = restored.duplicate()
	if notify:
		changed.emit()
	return true


func _notify_transfer() -> void:
	# 두 모델이 모두 갱신된 뒤 알린다. 각 신호에서 일관된 상태를 조회할 수 있다.
	_inventory.changed.emit()
	changed.emit()
