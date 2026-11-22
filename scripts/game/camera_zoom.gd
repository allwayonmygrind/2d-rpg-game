extends Node
## 화면의 직교 크기와 로컬 줌 설정만 관리한다.

signal target_changed(percent: float)
signal save_finished(saved: bool)

const MIN_PERCENT := 25.0
const MAX_PERCENT := 300.0
const DEFAULT_PERCENT := 100.0
const WHEEL_FACTOR := 1.1
const TRANSITION_SECONDS := 0.2
const SAVE_DELAY := 0.35
const SETTINGS_PATH := "user://camera_settings.cfg"

var target_percent := DEFAULT_PERCENT
var _camera: Camera3D
var _base_size: float
var _start_size: float
var _elapsed := TRANSITION_SECONDS
var _save_timer: Timer
var _save_pending := false
var _path: String


func _init(camera: Camera3D, path := SETTINGS_PATH) -> void:
	_camera = camera
	_base_size = camera.size
	_path = path
	process_priority = -10  # 월드 투영 HUD보다 먼저 카메라를 갱신한다.
	set_process(false)

	var config := ConfigFile.new()
	if config.load(_path) == OK:
		var value: Variant = config.get_value("camera", "zoom_percent", DEFAULT_PERCENT)
		if (value is float or value is int) and is_finite(float(value)):
			target_percent = clampf(float(value), MIN_PERCENT, MAX_PERCENT)
	_camera.size = _size_at_target()

	_save_timer = Timer.new()
	_save_timer.one_shot = true
	_save_timer.timeout.connect(_save)
	add_child(_save_timer)


func step(direction: int, factor: float) -> void:
	if not is_finite(factor) or factor <= 0.0:
		factor = 1.0
	# 32단계면 어느 쪽으로도 끝까지 이동하므로 큰 입력을 먼저 제한한다.
	set_target(target_percent * pow(WHEEL_FACTOR, direction * minf(factor, 32.0)))


func set_target(percent: float) -> void:
	if not is_finite(percent):
		return
	var bounded := clampf(percent, MIN_PERCENT, MAX_PERCENT)
	if is_equal_approx(target_percent, bounded):
		return
	target_percent = bounded
	_start_size = _camera.size
	_elapsed = 0.0
	set_process(true)
	_save_pending = true
	_save_timer.start(SAVE_DELAY)
	target_changed.emit(target_percent)


func _process(delta: float) -> void:
	_elapsed = minf(_elapsed + delta, TRANSITION_SECONDS)
	var progress := _elapsed / TRANSITION_SECONDS
	_camera.size = lerpf(_start_size, _size_at_target(), 1.0 - pow(1.0 - progress, 3.0))
	if _elapsed >= TRANSITION_SECONDS:
		set_process(false)


func _size_at_target() -> float:
	return _base_size / (target_percent / DEFAULT_PERCENT)


func _save() -> void:
	_save_pending = false
	var config := ConfigFile.new()
	config.set_value("camera", "zoom_percent", target_percent)
	save_finished.emit(config.save(_path) == OK)


func _exit_tree() -> void:
	# 마지막 조작 직후 종료해도 변경을 저장한다.
	if _save_pending:
		_save()
