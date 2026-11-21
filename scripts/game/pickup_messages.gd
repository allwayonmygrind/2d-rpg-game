extends VBoxContainer

const STACK_WINDOW_MS := 1500
const FADE_DURATION := 0.25

class MessageRow extends Label:
	var count := 0
	var expires_at_ms := 0
	var fade: Tween

var _rows: Dictionary[StringName, MessageRow] = {}


func record_pickup(item_id: StringName, display_name: String, quantity: int) -> void:
	var row := _get_row(item_id)
	var now := Time.get_ticks_msec()
	row.count = row.count + quantity if now < row.expires_at_ms else quantity
	row.expires_at_ms = now + STACK_WINDOW_MS
	row.text = "%s +%d" % [display_name, row.count]
	_restart_fade(item_id, row)


func show_pickup_failure() -> void:
	var row := _get_row(&"")
	row.text = "아이템을 추가할 수 없습니다"
	_restart_fade(&"", row)


func _get_row(item_id: StringName) -> MessageRow:
	if _rows.has(item_id):
		return _rows[item_id]
	var row := MessageRow.new()
	row.name = String(item_id) if not item_id.is_empty() else "PickupFailure"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	_rows[item_id] = row
	return row


func _restart_fade(item_id: StringName, row: MessageRow) -> void:
	if row.fade != null:
		row.fade.kill()
	row.modulate.a = 1.0
	row.fade = create_tween().set_ignore_time_scale(true)
	row.fade.tween_interval(STACK_WINDOW_MS / 1000.0)
	row.fade.tween_property(row, "modulate:a", 0.0, FADE_DURATION)
	row.fade.tween_callback(_remove_row.bind(item_id, row))


func _remove_row(item_id: StringName, row: MessageRow) -> void:
	_rows.erase(item_id)
	remove_child(row)
	row.queue_free()
