extends Node
## 데스크톱 창의 일반 모드와 비독점 전체화면을 전환한다.

const WINDOW_MARGIN := Vector2i(32, 64)
const MIN_FONT_OVERSAMPLING := 0.85

var _windowed_size := Vector2i.ZERO
var _windowed_position := Vector2i.ZERO


func _ready() -> void:
	var window := get_window()
	if not _supports_window_mode(window):
		return
	if window.mode == Window.MODE_WINDOWED:
		_fit_window_to_screen(window)
	window.size_changed.connect(_refresh_font_oversampling)
	_refresh_font_oversampling()


func _input(event: InputEvent) -> void:
	if not event.is_action_pressed(&"toggle_window_mode", false, true):
		return
	var window := get_window()
	if not _supports_window_mode(window):
		return
	get_viewport().set_input_as_handled()
	var work_area := DisplayServer.screen_get_usable_rect(window.current_screen)
	if window.mode == Window.MODE_FULLSCREEN or window.mode == Window.MODE_EXCLUSIVE_FULLSCREEN:
		window.mode = Window.MODE_WINDOWED
		var preferred := _windowed_size
		if preferred == Vector2i.ZERO:
			preferred = Vector2i(
				ProjectSettings.get_setting("display/window/size/window_width_override"),
				ProjectSettings.get_setting("display/window/size/window_height_override")
			)
		window.size = preferred
		if _windowed_size != Vector2i.ZERO:
			window.position = _windowed_position
		else:
			window.position = work_area.position + (work_area.size - window.size) / 2
		_fit_window_to_screen(window)
		return

	_windowed_size = window.size
	_windowed_position = window.position
	window.mode = Window.MODE_FULLSCREEN


func _refresh_font_oversampling() -> void:
	var window := get_window()
	var stretch := window.get_stretch_transform().get_scale()
	# 작은 창에서 로컬 UI 배율을 보정해도 글리프가 낮은 해상도로 래스터화되지 않게 한다.
	var target := MIN_FONT_OVERSAMPLING if minf(stretch.x, stretch.y) < MIN_FONT_OVERSAMPLING else 0.0
	if not is_equal_approx(window.oversampling_override, target):
		window.oversampling_override = target


func _supports_window_mode(window: Window) -> bool:
	return OS.has_feature("pc") and DisplayServer.get_name() != "headless" and not window.is_embedded()


func _fit_window_to_screen(window: Window) -> void:
	var work_area := DisplayServer.screen_get_usable_rect(window.current_screen)
	window.size = window.size.min((work_area.size - WINDOW_MARGIN).max(Vector2i.ONE))
	var minimum := work_area.position + Vector2i(8, 32)
	var maximum := work_area.end - window.size - Vector2i(8, 8)
	window.position = window.position.clamp(minimum, maximum.max(minimum))
