extends PanelContainer

const Masteries = preload("res://scripts/mastery/character_masteries.gd")
const Definition = preload("res://data/mastery/mastery_definition.gd")
const Progression = preload("res://scripts/mastery/mastery_progression.gd")
const PAGE_SIZE := 100

var _masteries: Masteries
var _matches: Array[Definition] = []
var _page := 0

@onready var _search: LineEdit = $Content/Search
@onready var _category: OptionButton = $Content/Category
@onready var _list: ItemList = $Content/Rows
@onready var _details: Label = $Content/Details
@onready var _previous: Button = $Content/Paging/Previous
@onready var _next: Button = $Content/Paging/Next
@onready var _page_status: Label = $Content/Paging/Status


func bind_masteries(masteries: Masteries) -> void:
	_masteries = masteries
	_category.add_item("모든 카테고리")
	_category.set_item_metadata(0, &"")
	for category in masteries.registry.get_categories():
		_category.add_item(category.display_name)
		_category.set_item_metadata(_category.item_count - 1, category.category_id)
	_search.text_changed.connect(_apply_filters.unbind(1))
	_search.text_submitted.connect(_search.release_focus.unbind(1))
	_category.item_selected.connect(_apply_filters.unbind(1))
	_previous.pressed.connect(_change_page.bind(-1))
	_next.pressed.connect(_change_page.bind(1))
	_list.item_selected.connect(_show_details)
	masteries.changed.connect(_refresh_visible_rows)
	visibility_changed.connect(_refresh_visible_rows)
	_apply_filters()


func _apply_filters() -> void:
	_matches = _masteries.registry.search(_search.text, _category.get_selected_metadata())
	_page = 0
	_render_page()


func _change_page(direction: int) -> void:
	_page += direction
	_render_page()


func _render_page() -> void:
	_list.clear()
	var first := _page * PAGE_SIZE
	var end := mini(first + PAGE_SIZE, _matches.size())
	for index in range(first, end):
		_list.add_item("")
		_list.set_item_metadata(_list.item_count - 1, _matches[index].mastery_id)
	_previous.disabled = _page == 0
	_next.disabled = end == _matches.size()
	_page_status.text = "%d–%d / %d" % [first + 1, end, _matches.size()] if end > 0 else "검색 결과 없음"
	_details.text = "목록에서 숙련도를 선택하세요." if end > 0 else ""
	_refresh_visible_rows()


func _refresh_visible_rows() -> void:
	if not is_visible_in_tree():
		return
	var colors := _masteries.registry.rank_colors
	var default_color := _list.get_theme_color("font_color")
	for index in range(_list.item_count):
		var id: StringName = _list.get_item_metadata(index)
		var definition := _masteries.registry.get_definition(id)
		var rank := _masteries.get_rank(id)
		var rank_name: String = Progression.RANK_NAMES[rank] if rank != Progression.NO_RANK else "경지 미도달"
		_list.set_item_text(index, "%s  ·  %s  ·  Lv.%d  ·  %d XP  ·  %s" % [
			definition.display_name, definition.category.display_name, _masteries.get_level(id),
			_masteries.get_experience(id), rank_name,
		])
		var ranked_color := rank != Progression.NO_RANK and colors.size() == Progression.RANK_NAMES.size()
		_list.set_item_custom_fg_color(index, colors[rank] if ranked_color else default_color)
	var selected := _list.get_selected_items()
	if not selected.is_empty():
		_show_details(selected[0])


func _show_details(index: int) -> void:
	var id: StringName = _list.get_item_metadata(index)
	var definition := _masteries.registry.get_definition(id)
	var rank := _masteries.get_rank(id)
	_details.text = definition.description
	if rank != Progression.NO_RANK:
		_details.text += "\n%s · 이 카테고리에서 Lv.%d에 도달한 경지" % [
			Progression.RANK_NAMES[rank], definition.category.rank_levels[rank],
		]
