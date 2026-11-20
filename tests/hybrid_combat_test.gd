extends SceneTree

const Experiment = preload("res://scenes/experiments/hybrid_combat.tscn")
const HybridCombat = preload("res://scripts/experiments/hybrid_combat.gd")
const Rules = preload("res://scripts/combat/combat_rules.gd")
const Monster = preload("res://scripts/experiments/hybrid_monster.gd")

var failures := 0


func _initialize() -> void:
	run_tests.call_deferred()


func run_tests() -> void:
	var world := Experiment.instantiate() as HybridCombat
	root.add_child(world)
	var actor := world.actor
	var camera := world.camera
	var monster := world.get_node("Monster") as Monster
	monster.set_physics_process(false)
	var feedback := world.get_node("HUD/HitText")
	var status := world.get_node("HUD/Controls/CombatStatus") as Label
	var motion := actor.get_node("AttackMotion") as Node3D
	var weapon := motion.get_node("Weapon") as Node3D
	var trail := motion.get_node("Trail") as MeshInstance3D
	await ticks(3)

	var offset := camera.global_position - actor.global_position - Vector3.UP * 0.55
	check(camera.projection == Camera3D.PROJECTION_ORTHOGONAL and is_equal_approx(rad_to_deg(atan2(offset.y, offset.z)), 55.0), "Combat starts at a 55 degree orthographic angle")
	check(world.character_state != null and world.character_state.level == 1, "Experiment uses the existing CharacterState")
	check(actor.get_node("CharacterSprite") is Sprite3D and monster.get_node("CharacterSprite") is Sprite3D, "Actor and monster use Sprite3D")

	var start := actor.global_position
	Input.action_press(&"move_up")
	await ticks(18)
	Input.action_release(&"move_up")
	check(actor.global_position.z < start.z and camera.global_position.distance_to(actor.global_position + Vector3.UP * 0.55 + offset) < 0.04, "Movement and camera follow also work in the combat scene")

	var aim_left := camera.unproject_position(actor.global_position + HybridCombat.HIT_HEIGHT + Vector3(-2, 0, 0))
	click(aim_left)
	await ticks(2)
	var first_yaw := motion.rotation.y
	var starting_pose := weapon.rotation.y
	check(motion.visible and not trail.visible and (-motion.global_basis.z).dot(Vector3.LEFT) > 0.98, "Click starts a visible windup aimed left")
	press_v()
	check(motion.visible and is_equal_approx(motion.rotation.y, first_yaw) and camera_pitch(camera, actor) > 71.0, "V changes camera angle without changing the active swing")
	press_v()
	check(camera_pitch(camera, actor) < 41.0, "V still reaches the shallow comparison angle")
	press_v()
	await ticks(3)
	check(weapon.rotation.y < starting_pose and monster.fighter.health == monster.fighter.max_health, "Windup turns the blade before impact")
	await ticks(6)
	check(monster.fighter.health == monster.fighter.max_health and status.text.contains("빗나감"), "Clicking away from the monster misses")
	check(feedback.get_child_count() == 0, "Miss generates no damage label")
	check(trail.visible and weapon.rotation.y > starting_pose, "Blade sweeps forward with an active trail")
	await ticks(4)
	check(motion.visible and not trail.visible and weapon.rotation.y > 0.0, "Recovery retracts the blade and hides the trail")
	await ticks(25)
	check(not motion.visible, "Weapon hides after recovery")
	click(camera.unproject_position(monster.global_position + HybridCombat.HIT_HEIGHT))
	await ticks(2)
	check(motion.visible and not is_equal_approx(motion.rotation.y, first_yaw), "Next attack follows the new aim")
	check(monster.fighter.health == monster.fighter.max_health and feedback.get_child_count() == 0, "Aimed attack causes no damage before the swing")
	click(aim_left)
	await ticks(9)
	check(monster.fighter.health == monster.fighter.max_health - Rules.BASIC_DAMAGE and status.text.contains("적중"), "Clicking toward the monster applies damage")
	check(feedback.get_child_count() == 1 and (feedback.get_child(0) as Label).text == str(Rules.BASIC_DAMAGE), "Hit shows the actual HP loss")
	click(camera.unproject_position(monster.global_position + HybridCombat.HIT_HEIGHT))
	await ticks(2)
	check(monster.fighter.health == monster.fighter.max_health - Rules.BASIC_DAMAGE, "Shared attack interval prevents rapid damage")

	await ticks(25)
	actor.global_position = Vector3(0, 0.02, 1.05)
	monster.global_position = Vector3(0, 0, -1.0)
	await ticks(3)
	click(camera.unproject_position(monster.global_position + HybridCombat.HIT_HEIGHT))
	await ticks(11)
	check(monster.fighter.health == monster.fighter.max_health - Rules.BASIC_DAMAGE and status.text.contains("엄폐"), "Wall blocks an in-range hit")

	await ticks(25)
	monster.fighter.health = 7
	monster.global_position = Vector3(1.7, 0, 1.05)
	await ticks(2)
	click(camera.unproject_position(monster.global_position + HybridCombat.HIT_HEIGHT))
	await ticks(11)
	var last_popup := feedback.get_child(feedback.get_child_count() - 1) as Label
	check(monster.fighter.health == 0 and last_popup.text == "7", "Lethal hit shows only remaining HP")
	check(not monster.visible and (monster.get_node("Collision") as CollisionShape3D).disabled, "Defeated target is removed from view and collision")

	await ticks(25)
	var attack_frames: Array[int] = []
	var was_visible := false
	Input.action_press(&"basic_attack")
	for frame in range(64):
		await physics_frame
		if motion.visible and not was_visible:
			attack_frames.append(frame)
		was_visible = motion.visible
	Input.action_release(&"basic_attack")
	check(attack_frames.size() >= 3, "Holding attack repeats the complete motion")
	var expected_frames := ceili(Rules.BASIC_INTERVAL * Engine.physics_ticks_per_second)
	for index in range(1, attack_frames.size()):
		check(absi(attack_frames[index] - attack_frames[index - 1] - expected_frames) <= 1, "Held motion repeats at the shared attack interval")
	await ticks(25)
	check(not motion.visible, "Releasing held attack stops new swings")

	print("Hybrid combat checks finished with %d failure(s)." % failures)
	quit(0 if failures == 0 else 1)


func click(point: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.position = point
	root.push_input(event, true)


func press_v() -> void:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_V
	event.pressed = true
	root.push_input(event, true)


func camera_pitch(camera: Camera3D, actor: CharacterBody3D) -> float:
	var offset := camera.global_position - actor.global_position - Vector3.UP * 0.55
	return rad_to_deg(atan2(offset.y, offset.z))


func ticks(count: int) -> void:
	for frame in range(count):
		await physics_frame


func check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		push_error(description)
