extends PanelContainer

const TOGGLE_ACTION := &"toggle_character_menu"

@onready var tabs: TabContainer = $MainLayout/LeftContent
@onready var _character_page: ScrollContainer = $MainLayout/LeftContent/Character


func _ready() -> void:
	for page in tabs.get_children():
		tabs.set_tab_title(page.get_index(), page.get_meta(&"title", page.name))


func _input(event: InputEvent) -> void:
	# GUI 포커스 이동과 LineEdit의 입력 처리보다 먼저 메뉴 키를 소비한다.
	if event.is_action(TOGGLE_ACTION):
		get_viewport().set_input_as_handled()
		if event.is_action_pressed(TOGGLE_ACTION):
			if visible:
				hide()
			else:
				tabs.current_tab = _character_page.get_index()
				show()
	elif visible and event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		hide()


func is_editing_text() -> bool:
	var focused := get_viewport().gui_get_focus_owner()
	return visible and focused is LineEdit and is_ancestor_of(focused)
