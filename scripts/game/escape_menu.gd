extends Control

const Settings = preload("res://scripts/gathering/gathering_settings.gd")
const CameraZoom = preload("res://scripts/game/camera_zoom.gd")

signal mode_requested(mode: Settings.Mode)

@onready var _panel: PanelContainer = $Panel
@onready var _pages: VBoxContainer = $Panel/Scroll/Pages
@onready var _root: VBoxContainer = _pages.get_node("Root")
@onready var _settings: VBoxContainer = _pages.get_node("Settings")
@onready var _detail: VBoxContainer = _pages.get_node("Detail")
@onready var _main: VBoxContainer = _pages.get_node("Main")
@onready var _mode: OptionButton = _detail.get_node("Mode")
@onready var _zoom_options: VBoxContainer = _detail.get_node("CameraZoom")
@onready var _zoom_slider: HSlider = _zoom_options.get_node("Slider")
@onready var _zoom_value: Label = _zoom_options.get_node("Header/Value")
@onready var _zoom_status: Label = _zoom_options.get_node("Status")
var _camera_zoom: CameraZoom
var _current: VBoxContainer


func _ready() -> void:
	_root.get_node("Resume").pressed.connect(hide)
	_root.get_node("OpenSettings").pressed.connect(_show_page.bind(_settings))
	_root.get_node("OpenMain").pressed.connect(_show_page.bind(_main))
	for category in ["Graphics", "Sound", "Controls", "Gameplay"]:
		var button := _settings.get_node(category) as Button
		button.pressed.connect(_open_category.bind(button.text, category))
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


func bind_camera_zoom(zoom: CameraZoom) -> void:
	_camera_zoom = zoom
	_zoom_slider.min_value = CameraZoom.MIN_PERCENT
	_zoom_slider.max_value = CameraZoom.MAX_PERCENT
	_zoom_slider.value_changed.connect(zoom.set_target)
	_zoom_options.get_node("Reset").pressed.connect(zoom.set_target.bind(CameraZoom.DEFAULT_PERCENT))
	zoom.target_changed.connect(_show_zoom)
	zoom.save_finished.connect(_show_zoom_save_result)
	_show_zoom(zoom.target_percent)


func _show_zoom(percent: float) -> void:
	_zoom_slider.set_value_no_signal(percent)
	var displayed := snappedf(percent, 0.01)
	_zoom_value.text = "%d%%" % int(displayed) if displayed == floorf(displayed) else "%.2f%%" % displayed


func _show_zoom_save_result(saved: bool) -> void:
	_zoom_status.visible = not saved


func _open_category(title: String, category: String) -> void:
	var controls := category == "Controls"
	var graphics := category == "Graphics" and _camera_zoom != null
	_detail.get_node("Title").text = title
	_detail.get_node("Unavailable").visible = not controls and not graphics
	_zoom_options.visible = graphics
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
