extends RefCounted
## 캐릭터마다 실제 XP가 쌓인 ID만 보관한다.

const Registry = preload("res://data/mastery/mastery_registry.gd")
const DEFAULT_REGISTRY = preload("res://data/mastery/test_mastery_catalog.tres")
const Progression = preload("res://scripts/mastery/mastery_progression.gd")
const SaveValues = preload("res://scripts/save/save_values.gd")
const MAX_XP := 9223372036854775807

signal changed
## 향후 경지 보상 및 초월 이후 보상의 연결 지점. 로드할 때에는 발행하지 않는다.
signal advanced(mastery_id: StringName, previous_level: int, new_level: int, previous_rank: int, new_rank: int)

var registry: Registry
var _xp: Dictionary[StringName, int] = {}


func _init(catalog: Registry = DEFAULT_REGISTRY) -> void:
	registry = catalog


func get_experience(mastery_id: StringName) -> int:
	return _xp.get(mastery_id, 0)


func get_level(mastery_id: StringName) -> int:
	return Progression.level(get_experience(mastery_id), registry.xp_per_level)


func get_rank(mastery_id: StringName) -> int:
	var definition := registry.get_definition(mastery_id)
	return Progression.rank_at(get_level(mastery_id), definition.category.rank_levels) if definition != null else Progression.NO_RANK


## 한 행동의 모든 XP 변경을 검증하고 한 번에 적용한다.
func award_action(awards: Dictionary) -> bool:
	if awards.is_empty():
		return false
	var totals: Dictionary[StringName, int] = {}
	for id in awards:
		var amount: Variant = awards[id]
		if not (id is String or id is StringName) or not amount is int or amount <= 0:
			return false
		var mastery_id := StringName(id)
		var current := get_experience(mastery_id)
		if registry.get_definition(mastery_id) == null or totals.has(mastery_id) or amount > MAX_XP - current:
			return false
		totals[mastery_id] = current + amount

	var advances := {}
	for mastery_id in totals:
		var old_level := get_level(mastery_id)
		var new_level := Progression.level(totals[mastery_id], registry.xp_per_level)
		if old_level != new_level:
			advances[mastery_id] = [old_level, new_level, get_rank(mastery_id)]
		_xp[mastery_id] = totals[mastery_id]
	changed.emit()
	for mastery_id in advances:
		var step: Array = advances[mastery_id]
		var definition := registry.get_definition(mastery_id)
		advanced.emit(mastery_id, step[0], step[1], step[2], Progression.rank_at(step[1], definition.category.rank_levels))
	return true


func save_snapshot() -> Dictionary:
	return SaveValues.encode_totals(_xp)


func validate_snapshot(snapshot: Variant) -> Variant:
	if not snapshot is Dictionary:
		return null
	var totals: Dictionary[StringName, int] = {}
	for id in snapshot:
		if not id is String or not SaveValues.is_integer(snapshot[id], 1):
			return null
		var mastery_id := StringName(id)
		if registry.get_definition(mastery_id) == null:
			return null
		totals[mastery_id] = int(snapshot[id])
	return totals


func apply_validated_snapshot(totals: Dictionary[StringName, int]) -> void:
	_xp = totals
