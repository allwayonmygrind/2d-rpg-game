extends SceneTree

const Main = preload("res://scenes/main.tscn")
const Monster = preload("res://scripts/combat/test_monster.gd")
const Player = preload("res://scripts/player.gd")

var failures := 0


func _initialize() -> void:
	run_checks.call_deferred()


func run_checks() -> void:
	var world := Main.instantiate()
	root.add_child(world)
	var player := world.get_node("Player") as Player
	var monster := world.get_node("TestMonster") as Monster
	var combat := monster.combat
	var collision := monster.get_node("CollisionShape2D") as CollisionShape2D
	var home := monster.global_position
	var definition := player.training_slash
	var skills := player.character_state.skills
	var station := world.get_node("TrainingStation")
	for step in range(definition.required_learning_progress):
		station.train(skills, station.global_position)
	skills.record_skill_experience(definition.skill_id, 12)

	check(combat.max_health == 300 and combat.health == 300, "Only test monster starts with 300 HP")
	check(player.combat.max_health == 100, "Player max health stays unchanged")
	check(monster.respawn_delay == 3.0, "Configured delay is three seconds")

	for cycle in range(2):
		player.global_position = home - Vector2(420, 0)
		monster.global_position = home + Vector2(75, 0)
		var death_position := monster.global_position
		combat.try_attack()
		monster.velocity = Vector2.RIGHT * 100.0
		combat.take_hit(combat.health, player.global_position)
		check(monster.state == Monster.State.DEFEATED and combat.health == 0, "Death sets defeated state")
		check(not combat.try_attack() and combat.take_hit(20, player.global_position) == 0, "Defeated monster cannot attack or take a hit")
		var duration_frames := roundi(3.0 * Engine.physics_ticks_per_second)
		for frame in range(duration_frames - 2):
			await physics_frame
		check(collision.disabled, "Dead monster has no collision")
		check(monster.state == Monster.State.DEFEATED and combat.health == 0, "Monster stays down until the delay ends")
		check(monster.global_position == death_position and monster.velocity == Vector2.ZERO, "Dead monster stays still")

		for frame in range(6):
			await physics_frame
			if combat.is_alive():
				break
		check(combat.health == 300 and monster.global_position == home, "Respawn at home with full health")
		check(not collision.disabled and monster.state == Monster.State.IDLE, "Respawn restores collision and idle")
		check(combat.can_attack() and monster.velocity == Vector2.ZERO, "Respawn resets combat cooldown and velocity")
		check(skills.get_skill_experience(definition.skill_id) == 12, "Respawn does not reset player skill XP")
		check(skills.get_field_experience(definition.field) == 12 and skills.get_subfield_experience(definition.field, definition.subfield) == 12 and skills.get_function_experience(definition.functions[0]) == 12, "Respawn preserves category XP")

		for frame in range(40):
			await physics_frame
		check(monster.state == Monster.State.WANDER and monster.global_position.distance_to(home) > 0.0, "Wandering resumes")
		player.global_position = monster.global_position - Vector2(160, 0)
		for frame in range(2):
			await physics_frame
		check(monster.state == Monster.State.ALERT, "Respawned monster detects player")
		var before := monster.global_position.distance_to(player.global_position)
		for frame in range(25):
			await physics_frame
		check(monster.state == Monster.State.CHASE and monster.global_position.distance_to(player.global_position) < before, "Respawned monster chases again")

	print("Monster respawn checks finished with %d failure(s)." % failures)
	quit(0 if failures == 0 else 1)


func check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		push_error(description)
