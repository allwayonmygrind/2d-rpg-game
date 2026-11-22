extends PanelContainer

const Masteries = preload("res://scripts/mastery/character_masteries.gd")
const Definition = preload("res://data/mastery/mastery_definition.gd")
const Progression = preload("res://scripts/mastery/mastery_progression.gd")
const Card = preload("res://scenes/mastery_card.tscn")
const Icons = preload("res://scripts/mastery/mastery_icons.gd")
const PAGE_SIZE := 100
const CARD_MIN_WIDTH := 178.0
const CARD_MAX_WIDTH := 200.0
const SCROLLBAR_SPACE := 16.0

var _masteries: Masteries
var _matches: Array[Definition] = []
var _cards: Dictionary[StringName, Button] = {}
var _page := 0
var _selected_id := &""

@onready var _search: LineEdit = %Search
@onready var _category: OptionButton = %Category
@onready var _grid: GridContainer = %Cards
@onready var _card_scroll: ScrollContainer = %CardScroll
@onready var _previous: Button = %Previous
@onready var _next: Button = %Next
@onready var _page_status: Label = %Status
@onready var _detail_scroll: ScrollContainer = %DetailScroll
@onready var _empty_hint: Label = %EmptyHint
@onready var _clear_selection_button: Button = %Close
@onready var _title: Label = %DetailTitle
@onready var _detail_icon: TextureRect = %DetailIcon
@onready var _detail_category: Label = %DetailCategory
@onready var _level: Label = %DetailLevel
@onready var _rank: Label = %Rank
@onready var _total_xp: Label = %TotalXP
@onready var _level_progress: VBoxContainer = %LevelProgress
@onready var _progress: ProgressBar = %Progress
@onready var _progress_xp: Label = %ProgressXP
@onready var _description: Label = %Description


func _ready() -> void:
	_clear_selection_button.pressed.connect(_clear_selection)
	_card_scroll.resized.connect(_layout_cards)
	get_window().size_changed.connect(_layout_cards)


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
	masteries.changed.connect(_refresh_visible_cards)
	visibility_changed.connect(_refresh_visible_cards)
	_apply_filters()


func _apply_filters() -> void:
	_matches = _masteries.registry.search(_search.text, _category.get_selected_metadata())
	_page = 0
	_render_page()


func _change_page(direction: int) -> void:
	_page += direction
	_render_page()


func _render_page() -> void:
	for child in _grid.get_children():
		_grid.remove_child(child)
		child.queue_free()
	_cards.clear()
	var first := _page * PAGE_SIZE
	var end := mini(first + PAGE_SIZE, _matches.size())
	for index in range(first, end):
		var id := _matches[index].mastery_id
		var card := Card.instantiate() as Button
		card.set_meta(&"mastery_id", id)
		card.get_node("Content/Header/MasteryIcon").texture = Icons.for_id(id)
		card.pressed.connect(_select_card.bind(id))
		_grid.add_child(card)
		_cards[id] = card
	if not _cards.has(_selected_id):
		_clear_selection()
	_card_scroll.scroll_vertical = 0
	_previous.disabled = _page == 0
	_next.disabled = end == _matches.size()
	_page_status.text = "%d–%d / %d" % [first + 1, end, _matches.size()] if end > 0 else "검색 결과 없음 · 0개"
	_layout_cards()
	_refresh_visible_cards()


func _layout_cards() -> void:
	var width := _card_scroll.size.x
	if width <= SCROLLBAR_SPACE:
		return
	var gap := _grid.get_theme_constant("h_separation")
	var usable := width - SCROLLBAR_SPACE
	var columns := maxi(1, floori((usable + gap) / (CARD_MIN_WIDTH + gap)))
	_grid.columns = columns
	var card_width := minf(CARD_MAX_WIDTH, floorf((usable - gap * (columns - 1)) / columns))
	for card: Button in _cards.values():
		card.custom_minimum_size.x = card_width


func _refresh_visible_cards() -> void:
	if not is_visible_in_tree():
		return
	var requirement := _masteries.registry.xp_per_level
	for id: StringName in _cards:
		var card := _cards[id]
		var definition := _masteries.registry.get_definition(id)
		var level := _masteries.get_level(id)
		var progress := card.get_node("Content/Progress") as ProgressBar
		card.get_node("Content/Header/Title").text = definition.display_name
		card.get_node("Content/Level").text = "Lv.%d" % level
		card.tooltip_text = "%s · Lv.%d" % [definition.display_name, level]
		card.set_pressed_no_signal(id == _selected_id)
		progress.visible = requirement > 0
		if progress.visible:
			progress.value = float(_xp_into_level(id, level, requirement)) / float(requirement)
	_show_details()


func _select_card(id: StringName) -> void:
	if _cards.has(_selected_id):
		_cards[_selected_id].set_pressed_no_signal(false)
	if _selected_id != id:
		_detail_scroll.scroll_vertical = 0
	_selected_id = id
	_cards[id].set_pressed_no_signal(true)
	_show_details()


func _clear_selection() -> void:
	if _cards.has(_selected_id):
		_cards[_selected_id].set_pressed_no_signal(false)
	_selected_id = &""
	_title.text = "숙련도 상세"
	_title.tooltip_text = ""
	_detail_icon.hide()
	_clear_selection_button.hide()
	_detail_scroll.hide()
	_empty_hint.show()


func _xp_into_level(id: StringName, level: int, requirement: int) -> int:
	# 현재 레벨 시작 XP는 누적 XP 이하이므로 다음 총량을 계산하지 않아도 된다.
	return _masteries.get_experience(id) - level * requirement


func _show_details() -> void:
	if _selected_id.is_empty():
		return
	var definition := _masteries.registry.get_definition(_selected_id)

	var xp := _masteries.get_experience(_selected_id)
	var level := _masteries.get_level(_selected_id)
	var rank := _masteries.get_rank(_selected_id)
	_title.text = definition.display_name
	_title.tooltip_text = definition.display_name
	_detail_icon.texture = Icons.for_id(_selected_id)
	_detail_icon.show()
	_detail_category.text = "카테고리 · " + definition.category.display_name
	_level.text = "Lv.%d" % level
	_total_xp.text = str(xp)
	_rank.visible = rank != Progression.NO_RANK
	if _rank.visible:
		_rank.text = "경지 · %s (도달 기준 Lv.%d)" % [Progression.RANK_NAMES[rank], definition.category.rank_levels[rank]]
	_description.text = definition.description

	var requirement := _masteries.registry.xp_per_level
	_level_progress.visible = requirement > 0
	if requirement > 0:
		var xp_into_level := _xp_into_level(_selected_id, level, requirement)
		_progress.value = float(xp_into_level) / float(requirement)
		_progress_xp.text = "%d / %d XP" % [xp_into_level, requirement]
	_empty_hint.hide()
	_detail_scroll.show()
	_clear_selection_button.show()
