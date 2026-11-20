extends PanelContainer

const CharacterSkills = preload("res://scripts/skills/character_skills.gd")
const Definition = preload("res://data/skills/skill_definition.gd")

var _skills: CharacterSkills
var _listed_ids: Array[StringName] = []
var _selected_id: StringName

@onready var _list: ItemList = %SkillList
@onready var _empty: Label = %Empty
@onready var _details: Label = %Details
@onready var _mastery: Label = %Mastery


func _ready() -> void:
	_list.item_selected.connect(_on_skill_selected)
	visibility_changed.connect(_refresh)


func bind_skills(skills: CharacterSkills) -> void:
	if _skills != null:
		_skills.changed.disconnect(_refresh)
	_skills = skills
	if _skills != null:
		_skills.changed.connect(_refresh)
	_refresh()


func _refresh() -> void:
	if not is_visible_in_tree():
		return
	var ids: Array[StringName] = []
	if _skills != null:
		ids = _skills.get_owned_skill_ids()
	ids.sort_custom(_id_comes_first)
	if ids != _listed_ids:
		_list.clear()
		for id in ids:
			_list.add_item(String(id))
		_listed_ids = ids
		if _selected_id not in ids:
			_selected_id = ids[0] if not ids.is_empty() else &""
		if not _selected_id.is_empty():
			_list.select(ids.find(_selected_id))

	_empty.visible = ids.is_empty()
	_list.visible = not ids.is_empty()
	for index in range(ids.size()):
		var id := ids[index]
		var definition := _skills.get_skill_definition(id)
		var kind := "액티브" if definition.kind == Definition.Kind.ACTIVE else "패시브"
		_list.set_item_text(index, "%s  ·  %s  ·  Lv.%d  ·  %d XP" % [
			definition.display_name, kind, _skills.get_skill_level(id), _skills.get_skill_experience(id),
		])
	_refresh_details()
	_refresh_mastery()


func _on_skill_selected(index: int) -> void:
	_selected_id = _listed_ids[index]
	_refresh_details()


func _refresh_details() -> void:
	if _selected_id.is_empty():
		_details.text = ""
		_details.hide()
		return
	var definition := _skills.get_skill_definition(_selected_id)
	var field := String(definition.field) if not definition.field.is_empty() else "—"
	var subfield := String(definition.subfield) if not definition.subfield.is_empty() else "—"
	var functions := PackedStringArray()
	for category in definition.functions:
		if not category.is_empty() and String(category) not in functions:
			functions.append(String(category))
	_details.text = "대분류  %s\n하위 분류  %s\n기능  %s" % [
		field, subfield, ", ".join(functions) if not functions.is_empty() else "—",
	]
	_details.show()


func _refresh_mastery() -> void:
	# 소속 대분류별로 하위 분류를 모으므로 이름이 같은 하위 분류도 구분된다.
	var fields: Dictionary[StringName, Dictionary] = {}
	var functions: Dictionary[StringName, bool] = {}
	for id in _listed_ids:
		var definition := _skills.get_skill_definition(id)
		if not definition.field.is_empty():
			if not fields.has(definition.field):
				fields[definition.field] = {}
			if not definition.subfield.is_empty():
				fields[definition.field][definition.subfield] = true
		for category in definition.functions:
			if not category.is_empty():
				functions[category] = true

	var field_lines := PackedStringArray()
	var subfield_lines := PackedStringArray()
	var function_lines := PackedStringArray()
	var field_ids := fields.keys()
	field_ids.sort_custom(_id_comes_first)
	for field in field_ids:
		field_lines.append(_mastery_line(String(field), _skills.get_field_experience(field)))
		var subfield_ids: Array = fields[field].keys()
		subfield_ids.sort_custom(_id_comes_first)
		for subfield in subfield_ids:
			subfield_lines.append(_mastery_line("%s / %s" % [field, subfield],
				_skills.get_subfield_experience(field, subfield)))

	var function_ids := functions.keys()
	function_ids.sort_custom(_id_comes_first)
	for category in function_ids:
		function_lines.append(_mastery_line(String(category), _skills.get_function_experience(category)))

	_mastery.text = "분야 대분류\n%s\n\n분야 하위 분류\n%s\n\n기능 카테고리\n%s" % [
		_section_text(field_lines), _section_text(subfield_lines), _section_text(function_lines),
	]


func _mastery_line(category: String, experience: int) -> String:
	return "%s  ·  %d XP  ·  %d단계" % [category, experience, _skills.get_mastery_rank(experience)]


func _section_text(lines: PackedStringArray) -> String:
	return "\n".join(lines) if not lines.is_empty() else "—"


func _id_comes_first(first: StringName, second: StringName) -> bool:
	return String(first) < String(second)
