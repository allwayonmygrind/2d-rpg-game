extends PanelContainer

@onready var tabs: TabContainer = $MainLayout/LeftContent
@onready var _character_page: ScrollContainer = $MainLayout/LeftContent/Character


func _ready() -> void:
	for page in tabs.get_children():
		tabs.set_tab_title(page.get_index(), page.get_meta(&"title", page.name))


func open() -> void:
	tabs.current_tab = _character_page.get_index()
	show()


func is_editing_text() -> bool:
	var focused := get_viewport().gui_get_focus_owner()
	return visible and focused is LineEdit and is_ancestor_of(focused)
