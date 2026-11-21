extends SceneTree

const Scene = preload("res://scenes/experiments/hybrid_combat.tscn")
const World = preload("res://scripts/experiments/hybrid_combat.gd")
const Monster = preload("res://scripts/experiments/hybrid_monster.gd")
const State = preload("res://scripts/character_state.gd")
const Definition = preload("res://data/character_definition.gd")

var failures := 0


func _initialize() -> void:
	run_checks.call_deferred()


func run_checks() -> void:
	root.size = Vector2i(1152, 648)
	var world := Scene.instantiate() as World
	root.add_child(world)
	var monster := world.get_node("Monster") as Monster
	monster.set_physics_process(false)
	var skill_panel := world.get_node("HUD/SkillPanel") as Control
	var character_panel := world.get_node("HUD/CharacterPanel") as Control
	var list := skill_panel.get_node("%SkillList") as ItemList
	var mastery := skill_panel.get_node("%Mastery") as Label
	var details := skill_panel.get_node("%Details") as Label
	var motion := world.actor.get_node("AttackMotion") as Node3D
	var state := world.character_state
	var skill := World.TRAINING_SLASH
	var id: StringName = skill.skill_id

	check(not skill_panel.visible and not character_panel.visible, "Both panels start closed")
	tap(KEY_J)
	check(skill_panel.visible and not character_panel.visible and list.item_count == 0, "J opens the empty list independently")
	check((skill_panel.get_node("%Empty") as Label).visible, "Unlearned skill shows the empty state")
	tap(KEY_K)
	check(skill_panel.visible and character_panel.visible, "Both panels can be open")
	tap(KEY_J)
	check(not skill_panel.visible and character_panel.visible, "J closes only its own panel")
	tap(KEY_J)
	tap(KEY_K)
	check(skill_panel.visible and not character_panel.visible, "K closes only its own panel")
	tap(KEY_K)

	await process_frame
	await process_frame
	var panel_rect := skill_panel.get_global_rect()
	check(not panel_rect.intersects(character_panel.get_global_rect()), "Panels have separate screen areas")
	tap(KEY_V)
	check(skill_panel.get_global_rect() == panel_rect and skill_panel.visible and character_panel.visible, "Camera angle does not move HUD panels")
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
	var outside := Vector2(root.get_visible_rect().size.x * 0.56, 120)
	move_mouse(outside)
	await ticks(12)
	check(not motion.visible, "Dragging a UI press off the panel still does not attack")
	pointer(outside, false)
	Input.action_release(&"basic_attack")

	pointer(outside, true)
	pointer(outside, false)
	await ticks(3)
	check(motion.visible, "A fresh click outside the panels still attacks")
	await ticks(24)

	monster.global_position = world.actor.global_position + Vector3.RIGHT * 1.9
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
	check(monster.fighter.health == 244, "Q still deals damage with both panels open")

	var mastery_before := mastery.text
	world.player_fighter.take_hit(100, Vector2.RIGHT)
	await ticks(78)
	check(world.player_fighter.is_alive() and world.character_state == state, "Respawn retains same character state")
	check(state.skills.get_learning_progress(id) == 3 and state.skills.get_skill_experience(id) == 10, "Learning and XP survive")
	check(skill_panel.visible and character_panel.visible and mastery.text == mastery_before, "Both panels retain data after respawn")
	check((character_panel.get_node("%LevelValue") as Label).text == "4", "Character level stays visible after respawn")
	tap(KEY_J)
	tap(KEY_J)
	check(list.get_item_text(0).contains("Lv.2  ·  10 XP"), "Reopening shows retained skill data")

	print("Hybrid UI checks finished with %d failure(s)." % failures)
	quit(0 if failures == 0 else 1)


func tap(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.pressed = pressed
		root.push_input(event, true)


func pointer(point: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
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
