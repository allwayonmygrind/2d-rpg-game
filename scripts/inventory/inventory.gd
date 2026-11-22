extends RefCounted

const Item = preload("res://data/items/item_definition.gd")
const SaveValues = preload("res://scripts/save/save_values.gd")
const MAX_QUANTITY := 9223372036854775807

signal changed

var _definitions: Dictionary[StringName, Item] = {}
var _quantities: Dictionary[StringName, int] = {}


func _init(definitions: Array[Item]) -> void:
	for item in definitions:
		if item != null and not item.item_id.is_empty():
			_definitions[item.item_id] = item


func add_item(item_id: StringName, amount: int, notify := true) -> bool:
	if not _definitions.has(item_id) or amount <= 0:
		return false
	var current := get_quantity(item_id)
	if amount > MAX_QUANTITY - current:
		return false
	_quantities[item_id] = current + amount
	if notify:
		changed.emit()
	return true


func remove_item(item_id: StringName, amount: int, notify := true) -> bool:
	if not has_item(item_id, amount):
		return false
	var remaining := get_quantity(item_id) - amount
	if remaining == 0:
		_quantities.erase(item_id)
	else:
		_quantities[item_id] = remaining
	if notify:
		changed.emit()
	return true


func get_quantity(item_id: StringName) -> int:
	return _quantities.get(item_id, 0)


func has_item(item_id: StringName, amount: int = 1) -> bool:
	return amount > 0 and get_quantity(item_id) >= amount


func get_item_ids() -> Array[StringName]:
	return _quantities.keys()


func get_definition(item_id: StringName) -> Item:
	return _definitions.get(item_id)


func save_snapshot() -> Dictionary:
	return SaveValues.encode_totals(_quantities)


## 잘못된 항목이 하나라도 있으면 기존 보유량을 유지한다.
func restore_snapshot(snapshot: Variant) -> bool:
	var quantities: Variant = validate_snapshot(snapshot)
	if quantities == null:
		return false
	apply_validated_snapshot(quantities)
	return true


func validate_snapshot(snapshot: Variant) -> Variant:
	if not snapshot is Dictionary or snapshot.size() > _definitions.size():
		return null
	var quantities: Dictionary[StringName, int] = {}
	for key in snapshot:
		if not key is String or not SaveValues.is_integer(snapshot[key], 1):
			return null
		var item_id := StringName(key)
		if not _definitions.has(item_id):
			return null
		quantities[item_id] = int(snapshot[key])
	return quantities


## validate_snapshot이 반환한 별도의 Dictionary를 적용한다.
func apply_validated_snapshot(quantities: Dictionary[StringName, int], notify := true) -> bool:
	if _quantities == quantities:
		return false
	_quantities = quantities.duplicate()
	if notify:
		changed.emit()
	return true
