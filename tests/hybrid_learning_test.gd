extends SceneTree

const Scene = preload("res://scenes/game/game_world.tscn")
const World = preload("res://scripts/game/game_world.gd")
const Monster = preload("res://scripts/experiments/hybrid_monster.gd")
const Station = preload("res://scripts/experiments/hybrid_training_station.gd")

var failures := 0


func _initialize() -> void:
	run_checks.call_deferred()


func run_checks() -> void:
	var world := Scene.instantiate() as World
	root.add_child(world)
	var actor := world.actor
	var monster := world.get_node("Monster") as Monster
	var station := world.get_node("TrainingStation") as Station
	var status := world.get_node("HUD/GameplayHUD/StatusStack/Missions/Entry/SkillStatus") as Label
	var motion := actor.get_node("AttackMotion") as Node3D
	var skills := world.character_state.skills
	var id: StringName = World.TRAINING_SLASH.skill_id
	var station_spawn := station.global_position
	monster.set_physics_process(false)
	await ticks(3)
	check(not skills.has_skill(id) and status.text.contains("0 / 3"), "Initial state is unlearned")
	key(KEY_Q)
	key(KEY_E)
	await ticks(11)
	check(not motion.visible and skills.get_skill_experience(id) == 0 and monster.fighter.health == 300, "Q is blocked while unlearned")
	check(not station.prompt.visible and skills.get_learning_progress(id) == 0, "Distant E does nothing")

	station.global_position = Vector3(0, 0, -0.78)
	actor.global_position = Vector3(0, 0.02, 0.79)
	await ticks(3)
	check(actor.global_position.distance_to(station.global_position) < station.interaction_radius, "Wall test stays inside interaction radius")
	key(KEY_E)
	await ticks(3)
	check(not station.prompt.visible and skills.get_learning_progress(id) == 0, "Wall blocks prompt and training")
	station.global_position = station_spawn
	actor.global_position = Vector3(0, 0.02, 3.8)
	Input.action_press(&"move_left")
	await ticks(32)
	Input.action_release(&"move_left")
	check(station.prompt.visible and station.prompt.text.contains("E"), "Walking toward station shows E prompt")

	key(KEY_E)
	await ticks(3)
	check(skills.get_learning_progress(id) == 1 and status.text.contains("1 / 3"), "First E updates progress")
	key(KEY_E)
	await ticks(3)
	check(skills.get_learning_progress(id) == 2 and not skills.has_skill(id), "Second E keeps the skill locked")
	world.player_fighter.take_hit(100, Vector2.RIGHT)
	key(KEY_E)
	await ticks(3)
	check(not station.prompt.visible and skills.get_learning_progress(id) == 2, "Defeated player cannot train")
	await ticks(75)
	check(world.player_fighter.is_alive() and status.text.contains("2 / 3"), "Respawn preserves partial progress")

	actor.global_position = station_spawn + Vector3.RIGHT
	await ticks(3)
	key(KEY_E)
	await ticks(3)
	check(skills.has_skill(id) and skills.get_learning_progress(id) == 3 and status.text.contains("Lv.1"), "Third E unlocks existing skill and updates HUD")
	key(KEY_E)
	await ticks(3)
	check(not station.prompt.visible and skills.get_learning_progress(id) == 3 and skills.get_owned_skill_ids().size() == 1, "Training cannot be repeated after acquisition")

	monster.global_position = actor.global_position + Vector3.RIGHT * 1.9
	await ticks(3)
	var event := InputEventMouseMotion.new()
	event.position = world.camera.unproject_position(monster.global_position + World.HIT_HEIGHT)
	root.push_input(event, true)
	key(KEY_Q)
	await ticks(11)
	check(monster.fighter.health == 272 and skills.get_skill_experience(id) == 5 and status.text.contains("누적 5 XP"), "Learned skill hits and rewards XP")
	world.player_fighter.take_hit(100, Vector2.RIGHT)
	await ticks(78)
	check(world.player_fighter.is_alive() and world.character_state.skills == skills and skills.has_skill(id) and skills.get_learning_progress(id) == 3 and skills.get_skill_experience(id) == 5, "Respawn preserves ownership, progress and XP")

	print("Hybrid learning checks finished with %d failure(s)." % failures)
	quit(0 if failures == 0 else 1)


func key(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.pressed = pressed
		root.push_input(event, true)


func ticks(count: int) -> void:
	for frame in range(count):
		await physics_frame


func check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		push_error(description)
