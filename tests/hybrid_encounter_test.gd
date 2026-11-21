extends SceneTree

const Scene = preload("res://scenes/experiments/hybrid_combat.tscn")
const World = preload("res://scripts/experiments/hybrid_combat.gd")
const Monster = preload("res://scripts/experiments/hybrid_monster.gd")
const Space = preload("res://scripts/experiments/hybrid_combat_space.gd")
const AttackWarning = preload("res://scripts/experiments/hybrid_attack_warning.gd")

var failures := 0


func _initialize() -> void:
	run_tests.call_deferred()


func run_tests() -> void:
	await test_monster()
	await test_player_defense()
	await test_warning_clipping()
	print("Hybrid encounter checks finished with %d failure(s)." % failures)
	quit(0 if failures == 0 else 1)


func test_monster() -> void:
	var world := Scene.instantiate() as World
	root.add_child(world)
	var actor := world.actor
	var monster := world.get_node("Monster") as Monster
	var home := monster.global_position
	var collision := monster.get_node("Collision") as CollisionShape3D
	var warning := monster.get_node("AttackWarning") as MeshInstance3D
	var player := world.player_fighter
	player.hit_resolved.connect(func(_damage, _outcome):
		check(not warning.visible, "Warning has ended when damage is applied"))
	actor.global_position = Vector3(-7, 0.02, 4.5)
	check(monster.fighter.max_health == 300 and monster.state == Monster.State.IDLE, "Monster starts idle with 300 HP")
	await ticks(45)
	check(monster.state == Monster.State.WANDER and monster.global_position.distance_to(home) > 0.1, "Monster wanders after waiting")

	actor.global_position = Vector3(1.25, 0.02, -1.0)
	await ticks(20)
	check(monster.state in [Monster.State.IDLE, Monster.State.WANDER] and monster.global_position.z > 0.45, "Wall blocks discovery and monster stays on its side")

	actor.global_position = Vector3(1.25, 0.02, 4.4)
	await ticks(3)
	check(monster.state == Monster.State.ALERT, "Open sight triggers alert")
	await ticks(20)
	check(monster.state == Monster.State.CHASE, "Alert progresses to chase")
	for frame in range(90):
		if monster.state == Monster.State.ATTACK:
			break
		await physics_frame
	check(monster.state == Monster.State.ATTACK and monster.sprite.position.y > Space.HIT_HEIGHT.y and monster.sprite.modulate.is_equal_approx(Color("#fff3aa")), "Monster approaches and telegraphs")
	check(player.health == player.max_health, "Telegraph has no immediate damage")
	check(warning.visible and warning.mesh != null, "Directional sector is drawn during windup")
	var mesh_center := warning.mesh.get_aabb().get_center()
	check(Space.horizontal(mesh_center).dot(monster.fighter.facing) > 0.1, "Warning points along the locked attack direction")

	actor.global_position = Vector3(1.25, 0.02, -1.0)
	await ticks(4)
	check(monster.state == Monster.State.RETURN and player.health == player.max_health and not warning.visible, "Wall cancels both the attack and warning")
	actor.global_position = Vector3(-7, 0.02, 4.5)
	for frame in range(100):
		if monster.state == Monster.State.IDLE:
			break
		await physics_frame
	check(monster.state == Monster.State.IDLE and Space.horizontal(monster.global_position - home).length() < 0.14, "Monster retreats to its spawn")

	actor.global_position = monster.global_position + Vector3(0, 0, 1.0)
	for frame in range(45):
		if warning.visible:
			break
		await physics_frame
	check(warning.visible, "A clear approach telegraphs another attack")
	var windup_frames := 0
	while warning.visible and windup_frames < 35:
		check(player.health == player.max_health, "No damage during displayed warning")
		windup_frames += 1
		await physics_frame
	check(absi(windup_frames - ceili(Monster.WINDUP * Engine.physics_ticks_per_second)) <= 1, "Warning lasts until the configured impact frame")
	check(player.health == player.max_health - Monster.ATTACK_DAMAGE, "Monster attack reduces actual player HP")
	var fight_position := monster.global_position
	actor.global_position = Vector3(-7, 0.02, 4.5)
	monster.fighter.take_hit(300, Vector2.ZERO)
	await ticks(3)
	check(monster.state == Monster.State.DEFEATED and not monster.visible and collision.disabled, "Death disables AI and collision")
	await ticks(174)
	check(monster.state == Monster.State.DEFEATED and monster.global_position == fight_position, "Monster stays down about three seconds")
	await ticks(9)
	check(monster.state == Monster.State.IDLE and monster.fighter.health == 300 and monster.visible and not collision.disabled, "Respawn restores health, collision and idle")
	check(monster.global_position.distance_to(home) < 0.08, "Respawn takes place at the original spawn")
	actor.global_position = monster.global_position + Vector3(0, 0, 1.0)
	await ticks(3)
	check(monster.state == Monster.State.ALERT, "Respawned monster detects the player again")
	world.free()


func test_player_defense() -> void:
	var world := Scene.instantiate() as World
	root.add_child(world)
	world.get_node("Monster").set_physics_process(false)
	var actor := world.actor
	var player := world.player_fighter
	var motion := actor.get_node("AttackMotion") as Node3D
	var guard := world.get_node("GuardMarker") as MeshInstance3D
	var feedback := world.get_node("HUD/HitText")
	await ticks(3)

	Input.action_press(&"combat_guard")
	click_toward(world, Vector3.RIGHT)
	await ticks(2)
	check(player.guarding and guard.visible and not motion.visible, "Right-click guard shows pose and suppresses attack")
	var front := player.facing
	player.take_hit(18, front)
	check(player.health == 93 and last_text(feedback) == "방어 7", "Front guard reuses DefenseProfile and reports reduced damage")
	player.take_hit(18, front.orthogonal())
	player.take_hit(18, -front)
	check(player.health == 57 and last_text(feedback) == "18", "Side and rear hits apply full damage")

	var start := actor.global_position
	Input.action_press(&"move_right")
	press_space()
	click_toward(world, Vector3.FORWARD)
	await ticks(3)
	Input.action_release(&"move_right")
	check(actor.global_position.x > start.x + 0.15 and is_equal_approx(actor.global_position.z, start.z), "Space uses movement input before aim")
	check(player.evading and not player.guarding and not guard.visible and not motion.visible, "Dodge suppresses guard and attacks")
	player.take_hit(18, front)
	check(player.health == 57 and last_text(feedback) == "회피", "Dodge avoids damage and displays feedback")
	Input.action_release(&"combat_guard")
	await ticks(42)

	actor.global_position = Vector3(0, 0.02, 1.32)
	await ticks(3)
	start = actor.global_position
	click_toward(world, Vector3.FORWARD)
	press_space()
	await ticks(3)
	var dodge_motion := actor.global_position - start
	check(dodge_motion.z < -0.15 and absf(dodge_motion.x) < 0.03, "Without WASD, Space uses mouse facing (displacement %s)" % dodge_motion)
	await ticks(12)
	check(actor.global_position.z > 0.7 and actor.global_position.z < 0.86, "Dodge cannot pass through a wall")
	player.take_hit(100, Vector2.RIGHT)
	world.character_state.level = 3
	await ticks(78)
	check(player.health == 100 and world.character_state.level == 3, "Player respawns with growth state intact")
	world.free()


func test_warning_clipping() -> void:
	var world := Scene.instantiate() as World
	root.add_child(world)
	var monster := world.get_node("Monster") as Monster
	var warning := monster.get_node("AttackWarning") as AttackWarning
	monster.set_physics_process(false)
	monster.global_position = Vector3(0, 0.02, 0.8)
	await ticks(3)
	warning.begin(monster, world.actor, Vector2(0, -1), Monster.ATTACK_REACH, Monster.ATTACK_HALF_ANGLE)
	var bounds := warning.mesh.get_aabb()
	check(bounds.position.z >= -0.36 and bounds.position.z < -0.2, "Warning mesh ends at the central wall")
	world.free()


func click_toward(world: World, direction: Vector3) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.position = world.camera.unproject_position(world.actor.global_position + World.HIT_HEIGHT + 2.0 * direction)
	root.push_input(event, true)


func press_space() -> void:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_SPACE
	event.pressed = true
	root.push_input(event, true)


func last_text(node: Node) -> String:
	return (node.get_child(node.get_child_count() - 1) as Label).text


func ticks(count: int) -> void:
	for frame in range(count):
		await physics_frame


func check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		push_error(description)
