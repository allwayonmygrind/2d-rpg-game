extends Control

const Settings = preload("res://scripts/gathering/gathering_settings.gd")

signal mode_requested(mode: Settings.Mode)

@onready var _panel: PanelContainer = $Panel
@onready var _pages: VBoxContainer = $Panel/Scroll/Pages
@onready var _root: VBoxContainer = _pages.get_node("Root")
@onready var _settings: VBoxContainer = _pages.get_node("Settings")
@onready var _detail: VBoxContainer = _pages.get_node("Detail")
@onready var _main: VBoxContainer = _pages.get_node("Main")
@onready var _mode: OptionButton = _detail.get_node("Mode")
var _current: VBoxContainer


func _ready() -> void:
	_root.get_node("Resume").pressed.connect(hide)
	_root.get_node("OpenSettings").pressed.connect(_show_page.bind(_settings))
	_root.get_node("OpenMain").pressed.connect(_show_page.bind(_main))
	for category in ["Graphics", "Sound", "Controls", "Gameplay"]:
		var button := _settings.get_node(category) as Button
		button.pressed.connect(_open_category.bind(button.text, category == "Controls"))
	for page in [_settings, _detail, _main]:
		page.get_node("Back").pressed.connect(go_back)
	_mode.add_item("토글형", Settings.Mode.TOGGLE)
	_mode.add_item("홀드형", Settings.Mode.HOLD)
	_mode.item_selected.connect(func(index: int): mode_requested.emit(_mode.get_item_id(index)))
	resized.connect(_layout_panel)
	get_viewport().size_changed.connect(_layout_panel)
	_show_page(_root)


func open() -> void:
	_show_page(_root)
	show()


func go_back() -> void:
	if _current == _root:
		hide()
	elif _current == _detail:
		_show_page(_settings)
	else:
		_show_page(_root)


func show_gathering_mode(mode: Settings.Mode, saved: bool) -> void:
	_mode.select(_mode.get_item_index(mode))
	_detail.get_node("ModeStatus").text = "" if saved else "저장 실패 · 기존 조작 설정을 유지합니다"


func _open_category(title: String, controls: bool) -> void:
	_detail.get_node("Title").text = title
	_detail.get_node("Unavailable").visible = not controls
	_detail.get_node("ModeLabel").visible = controls
	_mode.visible = controls
	_detail.get_node("ModeStatus").visible = controls
	_show_page(_detail)


func _show_page(page: VBoxContainer) -> void:
	for child in _pages.get_children():
		child.visible = child == page
	_current = page
	$Panel/Scroll.scroll_vertical = 0
	_layout_panel()


func _layout_panel() -> void:
	var preferred := Vector2(548, 280)
	if _current == _root:
		preferred = Vector2(320, 242)
	elif _current == _settings:
		preferred.y = 352
	var stretch := get_viewport().get_stretch_transform().get_scale()
	var ui_scale := maxf(1.0, 0.65 / maxf(0.01, minf(stretch.x, stretch.y)))
	_panel.scale = Vector2.ONE * ui_scale
	_panel.size = preferred.min((size - Vector2(32, 52)) / ui_scale)
	_panel.position = ((size - _panel.size * ui_scale) * 0.5).floor()
