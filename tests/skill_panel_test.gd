extends SceneTree

const Main = preload("res://scenes/main.tscn")
const Player = preload("res://scripts/player.gd")
const Skills = preload("res://scripts/skills/character_skills.gd")
const Active = preload("res://tests/fixtures/test_active_skill.tres")
const Passive = preload("res://tests/fixtures/test_passive_skill.tres")

var failures := 0


func _initialize() -> void:
	run_checks.call_deferred()


func run_checks() -> void:
	var main := Main.instantiate()
	root.add_child(main)
	var player := main.get_node("Player") as Player
	var panel := main.get_node("HUD/SkillPanel")
	var character_panel := main.get_node("HUD/CharacterPanel") as Control
	var hud := main.get_node("HUD/TrainingSlashStatus") as Label
	var list := panel.get_node("%SkillList") as ItemList
	var details := panel.get_node("%Details") as Label
	var mastery := panel.get_node("%Mastery") as Label
	var skills := player.character_state.skills
	var training := player.training_slash
	var station := main.get_node("TrainingStation")
	for step in range(training.required_learning_progress):
		station.train(skills, station.global_position)

	check(not panel.visible and not character_panel.visible, "Both panels start closed")
	tap(KEY_J)
	check(panel.visible and not character_panel.visible, "J opens only the skill panel")
	tap(KEY_K)
	check(panel.visible and character_panel.visible, "K opens independently")
	check(list.item_count == 1 and list.get_item_text(0).contains("훈련 베기  ·  액티브  ·  Lv.1  ·  0 XP"), "Initial skill row")
	check(details.text.contains(String(training.field)) and details.text.contains(String(training.functions[0])), "Initial selection shows categories")
	check(mastery.text.contains("test_combat  ·  0 XP  ·  0단계"), "Owned skill category starts at zero")

	tap(KEY_Q)
	await physics_frame
	await physics_frame
	check(list.get_item_text(0).contains("Lv.1  ·  1 XP"), "Q updates the list live")
	check(hud.text.contains("XP 1"), "Existing training HUD still updates")
	check(mastery.text.contains("test_swordsmanship  ·  1 XP") and mastery.text.contains("test_swordsmanship / test_melee_slash  ·  1 XP") and mastery.text.contains("test_combat  ·  1 XP"), "Q updates all three category types")

	tap(KEY_J)
	check(not panel.visible and character_panel.visible, "J closes only the skill panel")
	skills.record_skill_experience(training.skill_id, 9)
	tap(KEY_J)
	check(list.get_item_text(0).contains("Lv.2  ·  10 XP"), "Reopening reads current level and XP")

	skills.add_learning_progress(Active, 5)
	skills.try_acquire(Active, true)
	skills.record_skill_experience(Active.skill_id, 1250)
	skills.add_learning_progress(Passive, 3, true)
	skills.try_acquire(Passive, true)
	skills.record_skill_experience(Passive.skill_id, 12)
	check(list.item_count == 3, "Acquired skills appear live")
	list.select(1)
	list.item_selected.emit(1)
	check(list.get_item_text(1).contains("패시브") and details.text.contains("test_other_field"), "Selecting passive shows its own category")
	check(mastery.text.contains("test_field / test_subfield  ·  1250 XP  ·  1단계"), "First subfield shows XP and rank")
	check(mastery.text.contains("test_other_field / test_subfield  ·  12 XP  ·  0단계"), "Same subfield name under another field is separate")
	check(mastery.text.count("test_support  ·  1250 XP  ·  1단계") == 1, "Duplicate function displays a single row")
	check(mastery.text.count("test_field  ·  1250 XP  ·  1단계") == 2, "Same ID is shown separately in field and function sections")
	check(skills.get_function_experience(&"test_support") == 1250, "UI refresh does not change XP")
	var listed_ids := skills.get_owned_skill_ids()
	listed_ids.clear()
	check(skills.get_owned_skill_ids().size() == 3, "Owned IDs query returns a copy")

	var previous := mastery.text
	player.combat.take_hit(player.combat.health, player.global_position + Vector2.RIGHT)
	check(not player.combat.is_alive(), "Player is defeated")
	for frame in range(100):
		if player.combat.is_alive():
			break
		await physics_frame
	tap(KEY_J)
	tap(KEY_J)
	check(player.combat.is_alive() and mastery.text == previous, "Respawn preserves mastery display")
	check(list.get_item_text(2).contains("Lv.2  ·  10 XP") and list.is_selected(1), "Respawn preserves skill data and selected row")

	panel.bind_skills(Skills.new())
	check(list.item_count == 0 and (panel.get_node("%Empty") as Label).visible, "Empty list is handled")
	check(not details.visible, "No details for empty list")

	print("Skill panel checks finished with %d failure(s)." % failures)
	quit(0 if failures == 0 else 1)


func tap(key: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()


func check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		push_error(description)
