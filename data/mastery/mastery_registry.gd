extends Resource
## 공통 정의를 한 번 인덱싱한다. 실행 중에는 등록 목록을 읽기 전용으로 다룬다.

const Definition = preload("res://data/mastery/mastery_definition.gd")
const Category = preload("res://data/mastery/mastery_category.gd")

@export var definitions: Array[Definition]
@export var xp_per_level: int
## 전체 카테고리가 공유한다. 공식 색상이 지정되기 전에는 비워 둔다.
@export var rank_colors: PackedColorArray

var _by_id: Dictionary[StringName, Definition] = {}
var _categories: Dictionary[StringName, Category] = {}
var _indexed := false


func _index() -> void:
	if _indexed:
		return
	_indexed = true
	for definition in definitions:
		if definition == null or definition.mastery_id.is_empty() or definition.category == null or definition.category.category_id.is_empty():
			continue
		if _by_id.has(definition.mastery_id):
			push_error("Duplicate mastery ID: " + String(definition.mastery_id))
			continue
		var category := definition.category
		if _categories.has(category.category_id) and _categories[category.category_id] != category:
			push_error("Conflicting mastery category: " + String(category.category_id))
			continue
		_by_id[definition.mastery_id] = definition
		_categories[category.category_id] = category


func get_definition(mastery_id: StringName) -> Definition:
	_index()
	return _by_id.get(mastery_id)


func get_categories() -> Array[Category]:
	_index()
	return _categories.values()


func search(query := "", category_id: StringName = &"") -> Array[Definition]:
	_index()
	var result: Array[Definition] = []
	var needle := query.strip_edges().to_lower()
	for definition: Definition in _by_id.values():
		if (category_id.is_empty() or definition.category.category_id == category_id) and \
				(needle.is_empty() or definition.display_name.to_lower().contains(needle)):
			result.append(definition)
	return result
