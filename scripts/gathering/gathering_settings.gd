extends RefCounted

enum Mode { TOGGLE, HOLD }

const PATH := "user://gathering_controls.cfg"
const TEST_PATH := "user://gathering_controls_test.cfg"

var mode := Mode.TOGGLE
var _path: String


func _init(test_slot := false) -> void:
	_path = TEST_PATH if test_slot else PATH
	var config := ConfigFile.new()
	if config.load(_path) == OK and config.get_value("gathering", "mode", "") == "hold":
		mode = Mode.HOLD


func set_mode(next_mode: Mode) -> bool:
	var config := ConfigFile.new()
	config.set_value("gathering", "mode", "hold" if next_mode == Mode.HOLD else "toggle")
	if config.save(_path) != OK:
		return false
	mode = next_mode
	return true
