extends SceneTree

const Scene = preload("res://scenes/experiments/hybrid_combat.tscn")
const World = preload("res://scripts/experiments/hybrid_combat.gd")
const Monster = preload("res://scripts/experiments/hybrid_monster.gd")
const Rules = preload("res://scripts/combat/combat_rules.gd")

var failures := 0


func _initialize() -> void:
	run_tests.call_deferred()


func run_tests() -> void:
	var world := Scene.instantiate() as World
	root.add_child(world)
	var actor := world.actor
	var monster := world.get_node("Monster") as Monster
	monster.set_physics_process(false)
	var skills := world.character_state.skills
	var definition := World.TRAINING_SLASH
	var id: StringName = definition.skill_id
	var hud := world.get_node("HUD/Controls/SkillStatus") as Label
	var motion := actor.get_node("AttackMotion") as Node3D
	var trail := motion.get_node("Trail") as MeshInstance3D
	var feedback := world.get_node("HUD/HitText")
	var station := world.get_node("TrainingStation")
	for step in range(definition.required_learning_progress):
		station.train(skills)
	check(skills.has_skill(id) and hud.text.contains("Lv.1") and hud.text.contains("누적 0 XP"), "Training unlocks the existing skill for combat regression checks")
	await ticks(3)

	monster.global_position = actor.global_position + Vector3(2.65, 0, 0)
	aim(world, monster.global_position)
	key(KEY_Q)
	await ticks(3)
	check(motion.visible and (-motion.global_basis.z).dot(Vector3.RIGHT) > 0.98, "Q begins a swing aimed at the mouse")
	check(trail.scale.x > 1.0 and (trail.material_override as StandardMaterial3D).albedo_color.r > 0.9, "Skill has distinct trail styling")
	check(monster.fighter.health == 300 and skills.get_skill_experience(id) == 0, "Windup applies no premature damage or XP")
	aim(world, actor.global_position + Vector3.LEFT)
	await ticks(8)
	check(monster.fighter.health == 272 and skills.get_skill_experience(id) == 5, "Locked aim hits beyond basic reach and awards 5 XP")
	check(feedback.get_child_count() == 1 and (feedback.get_child(0) as Label).text == "28", "Existing numbers show actual HP loss")

	monster.global_position = actor.global_position + Vector3(1.5, 0, 0)
	click(world, monster.global_position)
	await ticks(19)
	check(monster.fighter.health == 272 - Rules.BASIC_DAMAGE and skills.get_skill_experience(id) == 5, "Basic attack works during the skill cooldown")
	aim(world, monster.global_position)
	key(KEY_Q)
	await ticks(11)
	check(monster.fighter.health == 272 - Rules.BASIC_DAMAGE and skills.get_skill_experience(id) == 5, "Skill observes its own cooldown")

	await ticks(18)
	aim(world, actor.global_position + Vector3.LEFT)
	key(KEY_Q)
	await ticks(11)
	check(skills.get_skill_experience(id) == 6 and monster.fighter.health == 272 - Rules.BASIC_DAMAGE, "Empty swing awards 1 XP")
	await ticks(50)
	key(KEY_Q, true, true)
	await ticks(11)
	check(skills.get_skill_experience(id) == 6, "Held Q key echo cannot start another attack")
	key(KEY_Q, false)

	actor.global_position = Vector3(0, 0.02, 1.05)
	monster.global_position = Vector3(0, 0, -1.0)
	await ticks(3)
	aim(world, monster.global_position)
	key(KEY_Q)
	await ticks(11)
	check(monster.fighter.health == 272 - Rules.BASIC_DAMAGE and skills.get_skill_experience(id) == 7, "Wall blocks damage and awards only practice XP")

	await ticks(50)
	monster.global_position = actor.global_position + Vector3(1.5, 0, 0)
	aim(world, monster.global_position)
	Input.action_press(&"combat_guard")
	key(KEY_Q)
	await ticks(11)
	Input.action_release(&"combat_guard")
	check(skills.get_skill_experience(id) == 7 and not motion.visible, "Guard prevents skill cast")
	key(KEY_SPACE)
	key(KEY_Q)
	await ticks(11)
	check(skills.get_skill_experience(id) == 7 and not motion.visible, "Dodge prevents skill cast")
	await ticks(12)

	monster.global_position = actor.global_position + Vector3(1.5, 0, 0)
	aim(world, monster.global_position)
	key(KEY_Q)
	await ticks(11)
	check(skills.get_skill_level(id) == 2 and skills.get_skill_experience(id) == 12 and hud.text.contains("Lv.2"), "Second effective hit advances skill level")
	check(skills.get_field_experience(definition.field) == 12 and skills.get_subfield_experience(definition.field, definition.subfield) == 12, "Major and minor categories receive XP")
	for category in definition.functions:
		check(skills.get_function_experience(category) == 12 and hud.text.contains("%s 12 XP" % category), "Every function category gains XP and appears in HUD")
	check(hud.text.contains("%s 12 XP" % definition.field) and hud.text.contains("%s 12 XP" % definition.subfield), "Both field axes appear in HUD")

	skills.record_skill_experience(id, 5950 - skills.get_skill_experience(id))
	world.player_fighter.take_hit(100, Vector2.RIGHT)
	check(not world.player_fighter.is_alive(), "Player is defeated")
	await ticks(78)
	check(world.player_fighter.is_alive() and world.character_state.skills == skills and skills.get_skill_level(id) == 35, "Respawn keeps ownership and capped skill level")
	aim(world, actor.global_position + Vector3.LEFT)
	key(KEY_Q)
	await ticks(11)
	check(skills.get_skill_level(id) == 35 and skills.get_skill_experience(id) == 5951 and skills.get_field_experience(definition.field) == 5951, "Practice XP keeps accumulating past level cap")

	print("Hybrid training slash checks finished with %d failure(s)." % failures)
	quit(0 if failures == 0 else 1)


func aim(world: World, point: Vector3) -> void:
	var event := InputEventMouseMotion.new()
	event.position = world.camera.unproject_position(point + World.HIT_HEIGHT)
	root.push_input(event, true)


func click(world: World, point: Vector3) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.position = world.camera.unproject_position(point + World.HIT_HEIGHT)
	root.push_input(event, true)


func key(code: Key, pressed := true, echo := false) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = pressed
	event.echo = echo
	root.push_input(event, true)


func ticks(count: int) -> void:
	for frame in range(count):
		await physics_frame


func check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		push_error(description)
