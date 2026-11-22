extends SceneTree
## godot --headless --path . --script res://tests/character_panel_test.gd

const Main = preload("res://scenes/main.tscn")
const Definition = preload("res://data/character_definition.gd")
const CharacterState = preload("res://scripts/character_state.gd")
const TOGGLE := &"toggle_character_panel"

var failures: int = 0


func _initialize() -> void:
	run_tests.call_deferred()


func run_tests() -> void:
	var main := Main.instantiate()
	root.add_child(main)
	var player := main.get_node("Player") as CharacterBody2D
	var panel := main.get_node("HUD/CharacterPanel") as PanelContainer
	var state: CharacterState = player.character_state

	check(not panel.visible, "Panel starts closed")
	check(not InputMap.event_is_action(make_key(KEY_C), TOGGLE), "C is not assigned")
	send_key(KEY_C)
	check(not panel.visible, "C leaves the panel closed")

	state.level = 7
	state.current_experience = 135
	state.grant_stat_points(12)
	state.invest_stat_points(&"STR", 3)
	for index in range(Definition.STAT_NAMES.size()):
		state.set_stat_adjustment(Definition.STAT_NAMES[index], CharacterState.Source.TRAINING, index + 1)

	check(InputMap.event_is_action(make_key(KEY_K), TOGGLE), "K is assigned")
	send_key(KEY_K)
	check(panel.visible, "K opens the panel")
	send_key(KEY_C)
	check(panel.visible, "C leaves the panel open")
	root.push_input(make_key(KEY_K, true, true))
	check(panel.visible, "Holding K does not toggle the panel again")
	check((panel.get_node("%LevelValue") as Label).text == "7", "Shows level")
	check((panel.get_node("%ExperienceValue") as Label).text == "135", "Shows experience")
	check((panel.get_node("%UnspentPointsValue") as Label).text == "9", "Shows unspent points")

	var stats := panel.get_node("%Stats")
	for stat in Definition.STAT_NAMES:
		var name_label := stats.get_node("%s/StatName" % stat) as Label
		var value_label := stats.get_node("%s/Total" % stat) as Label
		check(name_label.text.ends_with("(%s)" % stat), "Shows %s name" % stat)
		check(value_label.text == str(state.get_total_stat(stat)), "Shows %s total" % stat)

	state.current_experience = 136
	state.set_stat_adjustment(&"LUCK", CharacterState.Source.TEMPORARY_MODIFIER, -3)
	var start := player.position
	send_key(KEY_W, true)
	send_key(KEY_D, true)
	await physics_frame
	await physics_frame
	send_key(KEY_W, false)
	send_key(KEY_D, false)
	check(player.position.x > start.x and player.position.y < start.y, "WASD moves while open")
	check(is_equal_approx(player.velocity.length(), 240.0), "Diagonal speed remains unchanged")
	var camera := player.get_node("Camera2D") as Camera2D
	camera.force_update_scroll()
	check(root.get_camera_2d() == camera and camera.get_screen_center_position().is_equal_approx(player.global_position), "Camera follows while open")
	await process_frame
	await process_frame
	check((panel.get_node("%ExperienceValue") as Label).text == "136", "Updates experience while open")
	check((stats.get_node("LUCK/Total") as Label).text == str(state.get_total_stat(&"LUCK")), "Updates stat total while open")

	send_key(KEY_K)
	check(not panel.visible, "K closes the panel")
	for cycle in range(3):
		send_key(KEY_K)
		check(panel.visible, "Repeated open")
		send_key(KEY_K)
		check(not panel.visible, "Repeated close")

	InputMap.action_erase_events(TOGGLE)
	InputMap.action_add_event(TOGGLE, make_key(KEY_P))
	send_key(KEY_K)
	check(not panel.visible, "Old key stops opening the panel after remapping")
	send_key(KEY_P)
	check(panel.visible, "New Input Map binding opens the panel")
	InputMap.load_from_project_settings()

	print("Character panel checks finished with %d failure(s)." % failures)
	quit(0 if failures == 0 else 1)


func make_key(key: Key, pressed: bool = true, echo: bool = false) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = pressed
	event.echo = echo
	return event


func send_key(key: Key, pressed: bool = true) -> void:
	Input.parse_input_event(make_key(key, pressed))
	Input.flush_buffered_events()
	# Release toggle keys immediately to make each call a separate key press.
	if pressed and key in [KEY_C, KEY_K, KEY_P]:
		Input.parse_input_event(make_key(key, false))
		Input.flush_buffered_events()


func check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		push_error(label)
