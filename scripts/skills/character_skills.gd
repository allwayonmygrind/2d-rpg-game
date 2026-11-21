extends RefCounted
## 캐릭터 한 명의 영구 성장 데이터. 공유 Resource에는 진행 상태를 쓰지 않는다.

const Definition = preload("res://data/skills/skill_definition.gd")
const SaveValues = preload("res://scripts/save/save_values.gd")
const MAX_SKILL_LEVEL := 35
const MAX_INT := 9223372036854775807

# 성장 흐름 확인용 임시 수치. 공식 밸런스가 아니다.
const TEST_SKILL_XP_PER_LEVEL := 10
const TEST_CATEGORY_XP_PER_RANK := 1000

signal changed

var _owned: Dictionary[StringName, Definition] = {}
var _skill_xp: Dictionary[StringName, int] = {}
var _learning_progress: Dictionary[StringName, int] = {}
var _field_xp: Dictionary[StringName, int] = {}
var _subfield_xp: Dictionary[StringName, Dictionary] = {}
var _function_xp: Dictionary[StringName, int] = {}


func has_skill(skill_id: StringName) -> bool:
	return _owned.has(skill_id)


func get_skill_definition(skill_id: StringName) -> Definition:
	return _owned.get(skill_id)


## 호출자가 정렬해도 내부 보유 목록은 바뀌지 않는다.
func get_owned_skill_ids() -> Array[StringName]:
	return _owned.keys()


func get_learning_progress(skill_id: StringName) -> int:
	return _learning_progress.get(skill_id, 0)


func add_learning_progress(definition: Definition, amount: int, condition_met := false) -> bool:
	if definition == null or definition.skill_id.is_empty() or amount <= 0:
		return false
	var id := definition.skill_id
	if has_skill(id) or (not definition.allows_partial_learning and not _can_meet_condition(definition, condition_met)):
		return false
	_learning_progress[id] = _add_without_overflow(get_learning_progress(id), amount)
	changed.emit()
	return true


func try_acquire(definition: Definition, condition_met := false) -> bool:
	if definition == null or definition.skill_id.is_empty() or has_skill(definition.skill_id):
		return false
	if not _can_meet_condition(definition, condition_met):
		return false
	if get_learning_progress(definition.skill_id) < definition.required_learning_progress:
		return false
	_owned[definition.skill_id] = definition
	changed.emit()
	return true


func get_skill_experience(skill_id: StringName) -> int:
	return _skill_xp.get(skill_id, 0)


func get_skill_level(skill_id: StringName) -> int:
	if not has_skill(skill_id):
		return 0
	var remaining_xp := get_skill_experience(skill_id)
	for level in range(1, MAX_SKILL_LEVEL):
		var required_xp := level * TEST_SKILL_XP_PER_LEVEL
		if remaining_xp < required_xp:
			return level
		remaining_xp -= required_xp
	return MAX_SKILL_LEVEL


## 성공한 액티브 효과는 호출자가 처리한다. 핸들러는 성공 여부를 bool로 반환한다.
func try_use_skill(skill_id: StringName, experience: int, effect_handler: Callable) -> bool:
	var definition := get_skill_definition(skill_id)
	if definition == null or definition.kind != Definition.Kind.ACTIVE or experience < 0:
		return false
	if not effect_handler.is_valid():
		return false
	if effect_handler.call(definition, get_skill_level(skill_id)) != true:
		return false
	if experience > 0:
		record_skill_experience(skill_id, experience)
	return true


## 수련이나 다른 시스템에서 검증한 행동의 경험치를 반영한다.
func record_skill_experience(skill_id: StringName, amount: int) -> bool:
	var definition := get_skill_definition(skill_id)
	if definition == null or amount <= 0:
		return false
	_skill_xp[skill_id] = _add_without_overflow(get_skill_experience(skill_id), amount)

	if not definition.field.is_empty():
		_add_category_experience(_field_xp, definition.field, amount)
		if not definition.subfield.is_empty():
			if not _subfield_xp.has(definition.field):
				_subfield_xp[definition.field] = {}
			_add_category_experience(_subfield_xp[definition.field], definition.subfield, amount)

	var seen_functions := {}
	for category in definition.functions:
		if not category.is_empty() and not seen_functions.has(category):
			_add_category_experience(_function_xp, category, amount)
			seen_functions[category] = true
	changed.emit()
	return true


func get_field_experience(field: StringName) -> int:
	return _field_xp.get(field, 0)


func get_subfield_experience(field: StringName, subfield: StringName) -> int:
	return _subfield_xp.get(field, {}).get(subfield, 0)


func get_function_experience(category: StringName) -> int:
	return _function_xp.get(category, 0)


## 위의 카테고리 경험치에 공통으로 쓰는 임시 숙련도 환산.
@warning_ignore("integer_division")
func get_mastery_rank(category_experience: int) -> int:
	return maxi(0, category_experience) / TEST_CATEGORY_XP_PER_RANK


func _can_meet_condition(definition: Definition, condition_met: bool) -> bool:
	return definition.acquisition_condition_id.is_empty() or condition_met


func _add_category_experience(totals: Dictionary, id: StringName, amount: int) -> void:
	totals[id] = _add_without_overflow(totals.get(id, 0), amount)


func _add_without_overflow(current: int, amount: int) -> int:
	return current + mini(MAX_INT - current, amount)


func save_snapshot() -> Dictionary:
	var owned: Array[String] = []
	for id in _owned:
		owned.append(String(id))
	var subfields := {}
	for field in _subfield_xp:
		subfields[String(field)] = SaveValues.encode_totals(_subfield_xp[field])
	return {
		"owned": owned, "xp": SaveValues.encode_totals(_skill_xp),
		"learning": SaveValues.encode_totals(_learning_progress),
		"fields": SaveValues.encode_totals(_field_xp), "subfields": subfields,
		"functions": SaveValues.encode_totals(_function_xp),
	}


## 정의는 호출자가 제공한 ID 목록에서만 연결한다. 전체 캐릭터 적용 후 변경 신호가 발행된다.
func restore_snapshot(snapshot: Dictionary, definitions: Dictionary) -> bool:
	var progress: Variant = SaveValues.decode_totals(snapshot.get("learning"), 0, definitions.keys())
	var ids: Variant = snapshot.get("owned")
	if progress == null or not ids is Array:
		return false
	var owned: Dictionary[StringName, Definition] = {}
	var fields := {}
	var functions := {}
	for id in ids:
		if not id is String:
			return false
		var key := StringName(id)
		var definition := definitions.get(key) as Definition
		if definition == null or owned.has(key) or progress.get(key, 0) < definition.required_learning_progress:
			return false
		owned[key] = definition
		if not definition.field.is_empty():
			if not fields.has(definition.field):
				fields[definition.field] = []
			fields[definition.field].append(definition.subfield)
		for category in definition.functions:
			if not category.is_empty():
				functions[category] = true

	var skill_xp: Variant = SaveValues.decode_totals(snapshot.get("xp"), 0, owned.keys())
	var field_xp: Variant = SaveValues.decode_totals(snapshot.get("fields"), 0, fields.keys())
	var function_xp: Variant = SaveValues.decode_totals(snapshot.get("functions"), 0, functions.keys())
	var raw_subfields: Variant = snapshot.get("subfields")
	if skill_xp == null or field_xp == null or function_xp == null or not raw_subfields is Dictionary:
		return false
	var subfield_xp: Dictionary[StringName, Dictionary] = {}
	for field in raw_subfields:
		if not field is String:
			return false
		var field_id := StringName(field)
		if not fields.has(field_id):
			return false
		var totals: Variant = SaveValues.decode_totals(raw_subfields[field], 0, fields[field])
		if totals == null:
			return false
		subfield_xp[field_id] = totals

	_owned = owned
	_learning_progress = progress
	_skill_xp = skill_xp
	_field_xp = field_xp
	_subfield_xp = subfield_xp
	_function_xp = function_xp
	return true
