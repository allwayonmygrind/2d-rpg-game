extends SceneTree

const World = preload("res://scripts/game/game_world.gd")
const Scene = preload("res://scenes/game/game_world.tscn")
const Settings = preload("res://scripts/gathering/gathering_settings.gd")
const Slot = preload("res://scripts/save/save_slot.gd")

class BlockedSettings extends Settings:
	func _init() -> void:
		_path = "user://missing_settings_%s/controls.cfg" % Time.get_ticks_usec()

class MenuTestSlot extends Slot:
	const FILE := "user://escape_menu_test.json"
	func _init() -> void:
		_path = FILE

var failures := 0

func _initialize() -> void:
	run_checks.call_deferred()

func run_checks() -> void:
	var phases := OS.get_cmdline_user_args()
	if not phases.is_empty():
		check_restart(phases[0])
		return
	root.size = Vector2i(1152, 648)
	var world := Scene.instantiate() as World
	world.gathering_settings = BlockedSettings.new()
	world.save_slot = MenuTestSlot.new()
	root.add_child(world)
	world.get_node("Monster").set_physics_process(false)
	var menu := world.get_node("HUD/EscapeMenu") as Control
	var character := world.get_node("HUD/UnifiedCharacterMenu") as Control
	var controls := world.get_node("HUD/GameplayHUD") as Control
	var save_status := world.get_node("HUD/LeftFooter/SaveStatus") as Label
	var hit_text := world.get_node("HUD/HitText") as Node2D
	var panel := menu.get_node("Panel") as PanelContainer
	var scroll := panel.get_node("Scroll") as ScrollContainer
	var pages := menu.get_node("Panel/Scroll/Pages")
	var mode := pages.get_node("Detail/Mode") as OptionButton
	check(not save_status.visible and not pages.has_node("Root/OpenSave") and not pages.has_node("Save"),
		"Game starts without a permanent save hint or Escape save page")
	for action in ["Resume", "OpenSettings", "OpenMain"]:
		check(pages.has_node("Root/" + action), "Escape keeps " + action)
	world.get_node("HUD").show_save_status("저장 완료")
	var inventory := character.get_node("MainLayout/LeftContent/Inventory/Content/InventoryPanel")
	check(not inventory.has_node("Content/GatheringMode"), "Inventory no longer owns gathering settings")
	tap(KEY_TAB)
	var tabs := character.get_node("MainLayout/LeftContent") as TabContainer
	tabs.current_tab = 3
	(tabs.get_node("Masteries/MasteryPanel").get_node("%Search") as LineEdit).grab_focus()
	tap(KEY_ESCAPE)
	check(not menu.visible and not character.visible, "Esc closes only the character menu, even when searching")
	tap(KEY_ESCAPE)
	tap(KEY_TAB)
	check(menu.visible and not character.visible and pages.get_node("Root").visible, "Esc opens its own menu and blocks Tab")
	check(not paused, "The menu leaves the world clock running")
	check(not controls.visible and not hit_text.visible and save_status.visible and
		(menu.get_node("Shade") as ColorRect).mouse_filter == Control.MOUSE_FILTER_STOP,
		"Esc shades the world, hides debug HUD and keeps save feedback")
	var root_width := panel.size.x
	var scale_mode := root.content_scale_mode
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(640, 360)
	await process_frame
	check(root.get_visible_rect().encloses(panel.get_global_rect()) and
		panel.get_global_rect().get_center().distance_to(root.get_visible_rect().get_center()) < 2.0,
		"Top-level menu stays centered at 640x360")
	pages.get_node("Root/OpenSettings").pressed.emit()
	await process_frame
	await process_frame
	var back := pages.get_node("Settings/Back") as Button
	check(panel.size.x > root_width and root.get_visible_rect().encloses(panel.get_global_rect()) and
		scroll.get_global_rect().encloses(back.get_global_rect()), "Wider settings and Back fit at 640x360")
	root.size = Vector2i(480, 220)
	await process_frame
	await process_frame
	check(scroll.get_v_scroll_bar().visible, "Short windows can scroll the settings categories")
	back.grab_focus()
	await process_frame
	await process_frame
	check(scroll.scroll_vertical > 0 and scroll.get_global_rect().encloses(back.get_global_rect()),
		"Keyboard focus scrolls the Back button into reach")
	root.size = Vector2i(1152, 648)
	root.content_scale_mode = scale_mode
	pages.get_node("Settings/Graphics").pressed.emit()
	check(pages.get_node("Detail/Unavailable").is_visible_in_tree() and not mode.is_visible_in_tree(), "Unimplemented category has no fake option")
	tap(KEY_ESCAPE)
	check(pages.get_node("Settings").visible, "Esc from a category returns to settings")
	pages.get_node("Settings/Controls").pressed.emit()
	mode.select(mode.get_item_index(Settings.Mode.HOLD))
	mode.item_selected.emit(mode.selected)
	check(world.gathering_settings.mode == Settings.Mode.TOGGLE and mode.get_selected_id() == Settings.Mode.TOGGLE and
		pages.get_node("Detail/ModeStatus").text.contains("저장 실패"), "Failed write restores the shown selection and reports the error")
	tap(KEY_ESCAPE)
	tap(KEY_ESCAPE)
	check(pages.get_node("Root").visible, "Esc backs out one page at a time")
	pages.get_node("Root/OpenMain").pressed.emit()
	check(pages.get_node("Main/Unavailable").is_visible_in_tree(), "Main menu destination explicitly pending")
	tap(KEY_ESCAPE)
	tap(KEY_ESCAPE)
	check(not menu.visible and controls.visible and hit_text.visible and save_status.visible,
		"Esc from top-level resumes gameplay and restores HUD and hit text")

	var wood := world.get_node("GatheringSites/Wood") as Node3D
	world.actor.global_position = wood.global_position + Vector3.BACK * 0.5
	var skill := World.TRAINING_SLASH
	var skills := world.character_state.skills
	skills.add_learning_progress(skill, skill.required_learning_progress)
	skills.try_acquire(skill)
	await ticks(4)
	tap(KEY_E)
	await ticks(3)
	check(world.gathering.target == wood, "Gathering can start before opening")
	tap(KEY_ESCAPE)
	var start := world.actor.global_position
	tap(KEY_E)
	tap(KEY_SPACE)
	tap(KEY_Q)
	Input.action_press(&"move_right")
	Input.action_press(&"combat_guard")
	pointer(Vector2(300, 150), true)
	Input.action_press(&"basic_attack")
	await ticks(15)
	var motion := world.actor.get_node("AttackMotion") as Node3D
	check(world.actor.global_position.distance_to(start) < 0.02 and not motion.visible and
		not world.player_fighter.guarding and not world.player_fighter.evading and
		world.gathering.target == null and skills.get_skill_experience(skill.skill_id) == 0,
		"Esc blocks world movement, attacks, guard, dodge, skill and gathering")
	Input.action_release(&"move_right")
	Input.action_release(&"combat_guard")
	tap(KEY_ESCAPE)
	await ticks(12)
	check(not motion.visible, "A drag started inside Esc stays blocked after closing")
	pointer(Vector2(15, 120), false)
	Input.action_release(&"basic_attack")
	Input.action_press(&"move_right")
	await ticks(5)
	Input.action_release(&"move_right")
	check(world.actor.global_position.x > start.x, "Movement resumes after closing Esc")
	tap(KEY_E)
	await ticks(3)
	check(world.gathering.target == wood, "E resumes after closing Esc")
	tap(KEY_ESCAPE)
	world.character_state.level = 3
	tap(KEY_F9)
	await ticks(3)
	check(save_status.visible and save_status.text.contains("저장 완료") and FileAccess.file_exists(MenuTestSlot.FILE),
		"Developer F9 uses the existing save slot and shows feedback over Esc")
	world.character_state.level = 4
	tap(KEY_F10)
	await ticks(3)
	check(save_status.text.contains("불러오기 완료") and world.character_state.level == 3,
		"Developer F10 restores character data even from Esc")
	for suffix in ["", ".tmp", ".bak"]:
		var path: String = MenuTestSlot.FILE + suffix
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	print("Escape menu checks finished with %d failure(s)." % failures)
	quit(0 if failures == 0 else 1)

func check_restart(phase: String) -> void:
	var world := Scene.instantiate() as World
	world.gathering_settings = Settings.new(true)
	root.add_child(world)
	var pages := world.get_node("HUD/EscapeMenu/Panel/Scroll/Pages")
	var mode := pages.get_node("Detail/Mode") as OptionButton
	tap(KEY_ESCAPE)
	pages.get_node("Root/OpenSettings").pressed.emit()
	pages.get_node("Settings/Controls").pressed.emit()
	if phase == "settings-write":
		mode.item_selected.emit(mode.get_item_index(Settings.Mode.HOLD))
		check(world.gathering_settings.mode == Settings.Mode.HOLD, "A process persists Hold via the UI")
	elif phase == "settings-read":
		check(world.gathering_settings.mode == Settings.Mode.HOLD and mode.get_selected_id() == Settings.Mode.HOLD,
			"A new process reads the config and shows Hold")
		DirAccess.remove_absolute(Settings.TEST_PATH)
	else:
		check(false, "Unknown settings test phase")
	print("Escape settings restart checks finished with %d failure(s)." % failures)
	quit(0 if failures == 0 else 1)

func tap(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		root.push_input(event, true)

func pointer(point: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	root.push_input(event, true)

func ticks(count: int) -> void:
	for frame in range(count):
		await physics_frame

func check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		push_error(description)
