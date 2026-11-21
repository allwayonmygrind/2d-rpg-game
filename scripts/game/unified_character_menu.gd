extends PanelContainer

const MENU_FRACTION := Vector2(0.92, 0.90)
const MIN_UI_SCALE := 0.78

@onready var tabs: TabContainer = $MainLayout/LeftContent
@onready var _character_page: ScrollContainer = $MainLayout/LeftContent/Character


func _ready() -> void:
	get_viewport().size_changed.connect(_layout_menu)
	_layout_menu()
	for page in tabs.get_children():
		tabs.set_tab_title(page.get_index(), page.get_meta(&"title", page.name))


func _layout_menu() -> void:
	var viewport_size := get_viewport_rect().size
	var stretch := get_viewport().get_stretch_transform().get_scale()
	var ui_scale := maxf(1.0, MIN_UI_SCALE / maxf(0.01, minf(stretch.x, stretch.y)))
	var screen_rect_size := viewport_size * MENU_FRACTION
	scale = Vector2.ONE * ui_scale
	size = screen_rect_size / ui_scale
	# 하단에 획득 알림과 저장 결과가 표시될 여백을 남겨 둔다.
	position = Vector2((viewport_size.x - screen_rect_size.x) * 0.5, viewport_size.y * 0.018)


func open() -> void:
	tabs.current_tab = _character_page.get_index()
	show()


func is_editing_text() -> bool:
	var focused := get_viewport().gui_get_focus_owner()
	return visible and focused is LineEdit and is_ancestor_of(focused)
