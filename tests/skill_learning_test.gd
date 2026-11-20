extends SceneTree

const Main = preload("res://scenes/main.tscn")
const Player = preload("res://scripts/player.gd")
const Monster = preload("res://scripts/combat/test_monster.gd")
const Station = preload("res://scripts/skills/training_station.gd")

var failures := 0


func _initialize() -> void:
	run_checks.call_deferred()


func run_checks() -> void:
	var world := Main.instantiate()
	root.add_child(world)
	var player := world.get_node("Player") as Player
	var station := world.get_node("TrainingStation") as Station
	var monster := world.get_node("TestMonster") as Monster
	monster.set_physics_process(false)
	var skills := player.character_state.skills
	var definition := player.training_slash
	var id := definition.skill_id
	var status := world.get_node("HUD/TrainingSlashStatus") as Label
	var list := world.get_node("HUD/SkillPanel").get_node("%SkillList") as ItemList
	await physics_frame
	await physics_frame

	check(not skills.has_skill(id) and status.text.contains("0 / 3"), "Training slash starts locked")
	tap(KEY_J)
	check(list.item_count == 0, "J list is empty before learning")
	tap(KEY_E)
	check(skills.get_learning_progress(id) == 0 and not station.prompt.visible, "Distant training is blocked")

	monster.global_position = player.global_position + player.combat.facing * 55.0
	tap(KEY_Q)
	await physics_frame
	await physics_frame
	check(monster.combat.health == monster.combat.max_health and skills.get_skill_experience(id) == 0, "Locked Q does no damage and awards no XP")

	player.global_position = station.global_position + Vector2(40, 0)
	await process_frame
	await process_frame
	check(station.prompt.visible and station.prompt.text.contains("E"), "Nearby interaction prompt")
	tap(KEY_E)
	check(skills.get_learning_progress(id) == 1 and status.text.contains("1 / 3"), "First training increases progress")
	tap(KEY_E)
	check(skills.get_learning_progress(id) == 2 and not skills.has_skill(id), "Second training preserves locked status")
	player.combat.take_hit(player.combat.health, station.global_position)
	tap(KEY_E)
	check(skills.get_learning_progress(id) == 2, "Defeated player cannot train")
	await wait_for_respawn(player)
	check(player.combat.is_alive() and skills.get_learning_progress(id) == 2 and not skills.has_skill(id), "Respawn preserves partial learning")
	tap(KEY_E)
	check(skills.get_learning_progress(id) == 2, "Respawn away from station cannot train")

	player.global_position = station.global_position + Vector2(40, 0)
	tap(KEY_E)
	check(skills.has_skill(id) and skills.get_learning_progress(id) == 3, "Threshold awards the skill")
	check(list.item_count == 1 and list.get_item_text(0).contains("훈련 베기") and status.text.contains("Lv.1"), "New skill appears in J and in HUD")
	tap(KEY_E)
	check(list.item_count == 1 and skills.get_learning_progress(id) == 3, "Repeated training cannot award duplicate skill")

	player.combat.take_hit(player.combat.health, station.global_position)
	await wait_for_respawn(player)
	check(player.combat.is_alive() and skills.has_skill(id) and skills.get_learning_progress(id) == 3, "Respawn preserves ownership and completed learning")

	monster.global_position = player.global_position + player.combat.facing * 55.0
	var health_before := monster.combat.health
	tap(KEY_Q)
	await physics_frame
	await physics_frame
	check(monster.combat.health < health_before and skills.get_skill_experience(id) == 5, "Unlocked Q deals damage and earns hit XP")
	check(skills.get_field_experience(definition.field) == 5 and skills.get_subfield_experience(definition.field, definition.subfield) == 5 and skills.get_function_experience(definition.functions[0]) == 5, "Unlocked Q grants category XP")

	print("Skill learning checks finished with %d failure(s)." % failures)
	quit(0 if failures == 0 else 1)


func wait_for_respawn(player: Player) -> void:
	for frame in range(100):
		if player.combat.is_alive():
			return
		await physics_frame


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
