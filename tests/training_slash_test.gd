extends SceneTree

const Main = preload("res://scenes/main.tscn")
const Player = preload("res://scripts/player.gd")
const Combatant = preload("res://scripts/combat/combatant.gd")
const MeleeSkillEffect = preload("res://data/skills/melee_skill_effect.gd")

var failures := 0


func _initialize() -> void:
	run_checks.call_deferred()


func run_checks() -> void:
	var main := Main.instantiate()
	root.add_child(main)
	var player := main.get_node("Player") as Player
	var monster := main.get_node("TestMonster") as CharacterBody2D
	monster.set_physics_process(false)
	var enemy := monster.get_node("Combat") as Combatant
	var feedback := enemy.get_node("HitFeedback")
	var label := main.get_node("HUD/TrainingSlashStatus") as Label
	var definition := player.training_slash
	var effect := definition.effects[0] as MeleeSkillEffect
	var skills := player.character_state.skills
	var id := definition.skill_id
	var station := main.get_node("TrainingStation")
	for step in range(definition.required_learning_progress):
		station.train(skills, station.global_position)
	check(skills.has_skill(id) and label.text.contains("Lv.1") and label.text.contains("XP 0"), "Learning unlocks skill and updates HUD")
	await ticks(2)

	var aim := player.combat.facing
	monster.global_position = player.global_position - aim * 55.0
	press_q()
	await ticks(2)
	check(enemy.health == enemy.max_health and skills.get_skill_experience(id) == effect.practice_xp, "Q aimed away awards practice XP without damage")
	press_q()
	await ticks(2)
	check(skills.get_skill_experience(id) == effect.practice_xp, "Cooldown prevents spam XP")
	await ticks(50)

	monster.global_position = player.global_position + aim * 90.0
	var before := enemy.health
	press_q()
	await ticks(2)
	check(before - enemy.health == effect.damage, "Skill hits in the aim direction at skill reach")
	check(feedback.get_child_count() == 1 and (feedback.get_child(0) as Label).text == str(before - enemy.health), "Skill uses existing damage popup")
	var total := effect.practice_xp + effect.hit_xp
	check(skills.get_skill_experience(id) == total and label.text.contains("XP %d" % total), "Hit gives extra XP and updates HUD")

	monster.global_position = player.global_position + aim * 50.0
	before = enemy.health
	Input.action_press(&"basic_attack")
	await ticks(2)
	Input.action_release(&"basic_attack")
	check(before - enemy.health == player.combat.attack_damage and skills.get_skill_experience(id) == total, "Basic attack works during skill cooldown and gives no skill XP")
	await ticks(50)

	enemy.take_hit(enemy.health - effect.damage, player.global_position)
	before = enemy.health
	press_q()
	await ticks(2)
	total += effect.hit_xp
	check(before > 0 and not enemy.is_alive(), "Skill damage can defeat target")
	check(skills.get_skill_experience(id) == total and label.text.contains("Lv.2"), "Skill levels up and refreshes HUD")
	check(skills.get_field_experience(definition.field) == total, "Field XP increases")
	check(skills.get_subfield_experience(definition.field, definition.subfield) == total, "Subfield XP increases")
	check(skills.get_function_experience(definition.functions[0]) == total, "Function XP increases")

	print("Training slash checks finished with %d failure(s)." % failures)
	quit(0 if failures == 0 else 1)


func press_q() -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = KEY_Q
		event.pressed = pressed
		Input.parse_input_event(event)
	Input.flush_buffered_events()


func ticks(count: int) -> void:
	for frame in range(count):
		await physics_frame


func check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		push_error(description)
