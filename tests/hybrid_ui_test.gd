extends SceneTree

const Scene = preload("res://scenes/game/game_world.tscn")
const World = preload("res://scripts/game/game_world.gd")
const Monster = preload("res://scripts/experiments/hybrid_monster.gd")
const State = preload("res://scripts/character_state.gd")
const Definition = preload("res://data/character_definition.gd")

var failures := 0


func _initialize() -> void:
	run_checks.call_deferred()


func run_checks() -> void:
	var scale_mode := root.content_scale_mode
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1280, 720)
	var world := Scene.instantiate() as World
	root.add_child(world)
	var monster := world.get_node("Monster") as Monster
	monster.set_physics_process(false)
	var menu := world.get_node("HUD/UnifiedCharacterMenu") as Control
	var shade := world.get_node("HUD/CharacterMenuShade") as ColorRect
	var controls := world.get_node("HUD/Controls") as Control
	var save_status := world.get_node("HUD/SaveStatus") as Label
	var tabs := menu.get_node("MainLayout/LeftContent") as TabContainer
	var right_inventory := menu.get_node("MainLayout/RightInventory") as ScrollContainer
	var equipment_status := tabs.get_node("Equipment/EquipmentStatus") as Label
	var currency_area := right_inventory.get_node("Content/CurrencyArea") as Label
	var skill_panel := tabs.get_node("Skills/SkillPanel") as Control
	var character_panel := tabs.get_node("Character/CharacterPanel") as Control
	var list := skill_panel.get_node("%SkillList") as ItemList
	var mastery := skill_panel.get_node("%Mastery") as Label
	var details := skill_panel.get_node("%Details") as Label
	var motion := world.actor.get_node("AttackMotion") as Node3D
	var state := world.character_state
	var skill := World.TRAINING_SLASH
	var id: StringName = skill.skill_id

	check(not menu.visible, "Menu starts closed")
	for legacy_key in [KEY_I, KEY_J, KEY_K, KEY_M]:
		tap(legacy_key)
		check(not menu.visible, "Legacy keys do not open a 3D menu")
	for name in ["InventoryPanel", "CharacterPanel", "SkillPanel", "MasteryPanel"]:
		check(not world.has_node("HUD/" + name), "No standalone 3D panel: " + name)
	tap(KEY_TAB)
	check(menu.visible and tabs.current_tab == 0 and character_panel.is_visible_in_tree(), "Tab opens character first")
	check(shade.visible and not controls.visible and save_status.visible, "Tab dims the world and hides debug HUD while keeping save feedback")
	check(shade.mouse_filter == Control.MOUSE_FILTER_STOP and shade.focus_mode == Control.FOCUS_NONE, "The overlay intercepts mouse presses without taking focus")
	var repeated_tab := InputEventKey.new()
	repeated_tab.keycode = KEY_TAB
	repeated_tab.physical_keycode = KEY_TAB
	repeated_tab.pressed = true
	repeated_tab.echo = true
	root.push_input(repeated_tab, true)
	check(menu.visible and tabs.current_tab == 0, "Holding Tab does not toggle repeatedly")
	await process_frame
	await process_frame
	check(root.get_visible_rect().encloses(menu.get_global_rect()) and tabs.size.x > right_inventory.size.x and
		tabs.get_global_rect().end.x <= right_inventory.get_global_rect().position.x, "Wide content and narrow inventory fit side by side")
	check(currency_area.is_visible_in_tree() and currency_area.text == "재화 시스템 준비 중", "Currency area displays its implementation status")
	for index in [1, 2, 3, 0, 3]:
		click_tab(tabs, index)
		check(tabs.current_tab == index, "The top tab responds to mouse clicks")
		for page in tabs.get_children():
			check(page.is_visible_in_tree() == (page.get_index() == index), "Only the selected page is visible")
		check(right_inventory.is_visible_in_tree(), "Right inventory stays visible after switching left pages")
		if index == 1:
			check(equipment_status.is_visible_in_tree() and equipment_status.text == "장비 시스템 준비 중" and
				equipment_status.get_parent().get_child_count() == 1, "Equipment shows only an inactive status")
	await ticks(10)
	check(not motion.visible, "Tab clicks do not cause a world attack")
	var search := tabs.get_node("Masteries/MasteryPanel/Content/Search") as LineEdit
	search.grab_focus()
	check(search.has_focus(), "Mastery search receives GUI focus")
	var start := world.actor.global_position
	Input.action_press(&"move_right")
	await ticks(5)
	Input.action_release(&"move_right")
	check(absf(world.actor.global_position.x - start.x) < 0.01, "Text editing does not also move the player")
	tap(KEY_TAB)
	check(not menu.visible and not search.has_focus(), "Focused search does not consume Tab or retain focus")
	check(not shade.visible and controls.visible and save_status.visible, "Closing Tab restores the gameplay HUD")
	tap(KEY_TAB)
	check(tabs.current_tab == 0, "Reopen from the mastery page resets to character")
	click_tab(tabs, 3)
	search.grab_focus()
	tap(KEY_ESCAPE)
	check(not menu.visible, "Escape closes despite search focus")

	root.size = Vector2i(640, 360)
	tap(KEY_TAB)
	await process_frame
	await process_frame
	var character_scroll := tabs.get_node("Character") as ScrollContainer
	var viewport_rect := root.get_visible_rect()
	check(viewport_rect.encloses(menu.get_global_rect()),
		"Compact viewport %s encloses the menu %s" % [viewport_rect, menu.get_global_rect()])
	check(character_scroll.get_v_scroll_bar().visible,
		"Tall content %s scrolls inside the compact page %s" % [character_panel.size, character_scroll.size])
	character_scroll.scroll_vertical = 48
	click_tab(tabs, 1)
	click_tab(tabs, 0)
	check(character_scroll.scroll_vertical == 48, "Switching tabs keeps the character scroll position")
	check(viewport_rect.encloses(right_inventory.get_global_rect()), "Compact viewport also encloses the inventory")
	root.size = Vector2i(1280, 720)
	root.content_scale_mode = scale_mode
	await process_frame
	await process_frame
	var panel_rect := menu.get_global_rect()
	tap(KEY_V)
	check(menu.get_global_rect() == panel_rect and character_panel.is_visible_in_tree(), "Camera angle does not move the menu")
	tap(KEY_V)
	tap(KEY_V)

	state.level = 4
	state.current_experience = 87
	state.grant_stat_points(9)
	state.invest_stat_points(&"STR", 2)
	for index in range(Definition.STAT_NAMES.size()):
		state.set_stat_adjustment(Definition.STAT_NAMES[index], State.Source.TRAINING, index + 3)
	await process_frame
	await process_frame
	check((character_panel.get_node("%LevelValue") as Label).text == "4", "Character level is bound")
	check((character_panel.get_node("%ExperienceValue") as Label).text == "87", "Experience is bound")
	check((character_panel.get_node("%UnspentPointsValue") as Label).text == "7", "Point balance is bound")
	for stat in Definition.STAT_NAMES:
		var value := character_panel.get_node("%Stats").get_node(String(stat) + "Value") as Label
		check(value.text == str(state.get_total_stat(stat)), "Shows actual total for %s" % stat)

	click_tab(tabs, 2)
	check(skill_panel.is_visible_in_tree() and list.item_count == 0 and skill_panel.get_node("%Empty").visible,
		"Skills shows its original unlearned state")
	var station := world.get_node("TrainingStation") as Node3D
	world.actor.global_position = station.global_position + Vector3.RIGHT
	await ticks(3)
	for step in range(3):
		tap(KEY_E)
		await ticks(2)
	check(list.item_count == 1 and list.get_item_text(0).contains("훈련 베기  ·  액티브  ·  Lv.1  ·  0 XP"), "E unlocks a live skill row")
	check(details.text.contains(skill.field) and details.text.contains(skill.subfield), "Selected skill shows both fields")
	check(details.text.contains(skill.functions[0]), "Selected skill shows its function")

	await process_frame
	list.deselect_all()
	var row_point := list.get_global_rect().position + Vector2(12, 12)
	Input.action_press(&"basic_attack")
	pointer(row_point, true)
	await ticks(12)
	check(list.is_selected(0), "Mouse click selects the reused list row")
	check(not motion.visible, "Click and held action over the UI do not swing")
	var outside := Vector2(menu.get_global_rect().get_center().x, menu.get_global_rect().position.y - 12)
	move_mouse(outside)
	await ticks(12)
	check(not motion.visible, "Dragging a UI press off the panel still does not attack")
	pointer(outside, false)
	Input.action_release(&"basic_attack")

	pointer(outside, true)
	pointer(outside, false)
	await ticks(3)
	check(not motion.visible, "A fresh click on the shaded world does not attack")
	Input.action_press(&"combat_guard")
	pointer(outside, true, MOUSE_BUTTON_RIGHT)
	await ticks(3)
	check(not world.player_fighter.guarding, "Right-click on the shaded world does not guard")
	tap(KEY_TAB)
	await ticks(3)
	check(not world.player_fighter.guarding, "A held right-click started on the shade stays blocked after closing")
	pointer(outside, false, MOUSE_BUTTON_RIGHT)
	Input.action_release(&"combat_guard")
	pointer(outside, true)
	pointer(outside, false)
	await ticks(3)
	check(motion.visible, "A fresh click attacks again once the overlay closes")
	tap(KEY_TAB)
	await ticks(24)

	monster.global_position = world.actor.global_position + Vector3.RIGHT * 1.9
	click_tab(tabs, 3)
	search.grab_focus()
	tap(KEY_Q)
	await ticks(11)
	check(not motion.visible and state.skills.get_skill_experience(id) == 0 and monster.fighter.health == 300,
		"Typing the learned skill key in search does not activate it")
	click_tab(tabs, 2)
	for expected_xp in [5, 10]:
		move_mouse(world.camera.unproject_position(monster.global_position + World.HIT_HEIGHT))
		tap(KEY_Q)
		await ticks(11)
		check(list.get_item_text(0).contains("%d XP" % expected_xp), "Q updates open list immediately")
		check(mastery.text.contains("%s  ·  %d XP  ·  0단계" % [skill.field, expected_xp]), "Field mastery updates live")
		check(mastery.text.contains("%s / %s  ·  %d XP" % [skill.field, skill.subfield, expected_xp]), "Subfield mastery updates live")
		check(mastery.text.contains("%s  ·  %d XP" % [skill.functions[0], expected_xp]), "Function mastery updates live")
		await ticks(42)
	check(list.get_item_text(0).contains("Lv.2"), "Q advances the visible level")
	check(monster.fighter.health == 244, "Q still deals damage with the skill page open")

	var mastery_before := mastery.text
	world.player_fighter.take_hit(100, Vector2.RIGHT)
	await ticks(78)
	check(world.player_fighter.is_alive() and world.character_state == state, "Respawn retains same character state")
	check(state.skills.get_learning_progress(id) == 3 and state.skills.get_skill_experience(id) == 10, "Learning and XP survive")
	check(skill_panel.is_visible_in_tree() and mastery.text == mastery_before, "Skill page retains data after respawn")
	click_tab(tabs, 0)
	await process_frame
	check((character_panel.get_node("%LevelValue") as Label).text == "4", "Character level stays visible after respawn")
	tap(KEY_TAB)
	tap(KEY_TAB)
	click_tab(tabs, 2)
	check(list.get_item_text(0).contains("Lv.2  ·  10 XP"), "Reopening shows retained skill data")

	print("Hybrid UI checks finished with %d failure(s)." % failures)
	quit(0 if failures == 0 else 1)


func tap(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		root.push_input(event, true)


func click_tab(tabs: TabContainer, index: int) -> void:
	var bar := tabs.get_tab_bar()
	var point := bar.get_global_rect().position + bar.get_tab_rect(index).get_center()
	pointer(point, true)
	pointer(point, false)


func pointer(point: Vector2, pressed: bool, button := MOUSE_BUTTON_LEFT) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	event.position = point
	root.push_input(event, true)


func move_mouse(point: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = point
	root.push_input(event, true)


func ticks(count: int) -> void:
	for frame in range(count):
		await physics_frame


func check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		push_error(description)
