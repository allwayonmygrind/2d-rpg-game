extends SceneTree

const Scene = preload("res://scenes/game/game_world.tscn")
const World = preload("res://scripts/game/game_world.gd")
const Monster = preload("res://scripts/experiments/hybrid_monster.gd")
const Rules = preload("res://scripts/combat/combat_rules.gd")
const Space = preload("res://scripts/experiments/hybrid_combat_space.gd")
const Overhead = preload("res://scripts/game/monster_overhead_ui.gd")

var failures := 0


func _initialize() -> void:
	run_checks.call_deferred()


func run_checks() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1280, 720)
	var world := Scene.instantiate() as World
	root.add_child(world)
	var hud := world.get_node("HUD")
	var gameplay := hud.get_node("GameplayHUD")
	var first := world.get_node("Monster") as Monster
	first.set_physics_process(false)
	first.global_position = world.actor.global_position + Vector3(1.8, 0, -0.7)
	var second := first.duplicate() as Monster
	second.name = "OtherMonster"
	second.position = world.actor.position + Vector3(-2, 0, -1)
	world.add_child(second)
	second.set_physics_process(false)
	hud.track_monster(second, "검증용 이름", 7)
	var layer := gameplay.get_node("MonsterOverheads")
	var first_ui := layer.get_node("Monster%d" % first.get_instance_id()) as Overhead
	var second_ui := layer.get_node("Monster%d" % second.get_instance_id()) as Overhead
	hud.track_monster(second)
	await frames()
	check(layer.get_child_count() == 2 and first_ui.visible and second_ui.visible,
		"Two live monsters have independent on-screen overheads without duplicate registration")
	check(not gameplay.has_node("MonsterPanel"), "There is no fixed single-monster panel")
	check(not first_ui.get_node("Content/Name").visible and not first_ui.get_node("Content/Level").visible and
		not first_ui.get_node("Content/Title").visible, "Missing metadata hides all three rows")
	check(second_ui.get_node("Content/Name").text == "검증용 이름" and second_ui.get_node("Content/Level").visible and
		not second_ui.get_node("Content/Title").visible, "Supplied metadata is shown without an empty title row")
	check(first_ui.mouse_filter == Control.MOUSE_FILTER_IGNORE and
		first_ui.get_node("Content/HealthBar").mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"World clicks can pass through overheads")
	first.fighter.take_hit(33, Vector2.LEFT)
	second.fighter.take_hit(10, Vector2.LEFT)
	check(first_ui.get_node("Content/Health").text == "267 / 300" and
		second_ui.get_node("Content/Health").text == "290 / 300", "Damage is rendered from each actual fighter")
	click_at(world.camera.unproject_position(first.global_position + Space.HIT_HEIGHT))
	for step in range(12):
		await physics_frame
	check(first.fighter.health == 267 - Rules.BASIC_DAMAGE and second.fighter.health == 290 and
		second_ui.get_node("Content/HealthBar").value == 290.0, "Attacking the first monster cannot change the second HP or UI")

	var initial := second_ui.position
	second.global_position += Vector3.RIGHT
	await frames()
	check(second_ui.position.distance_to(initial) > 4.0, "An overhead follows movement")
	initial = second_ui.position
	world.actor.global_position += Vector3.RIGHT
	await frames()
	check(second_ui.position.distance_to(initial) > 4.0, "An overhead follows the player camera")
	root.size = Vector2i(640, 360)
	await frames()
	check(first_ui.visible and second_ui.visible, "Both overheads fit at 640x360")
	var corner := gameplay.get_node("StatusStack") as Control
	check(not first_ui.get_global_rect().intersects(corner.get_global_rect()) and
		not second_ui.get_global_rect().intersects(corner.get_global_rect()), "Overheads keep corner HUD text clear")
	var on_screen := second.global_position
	second.global_position = on_screen + Vector3(200, 0, 0)
	await frames()
	check(not second_ui.visible, "Off-screen monster is hidden")
	second.global_position = world.camera.global_position + world.camera.global_transform.basis.z * 5.0
	await frames()
	check(not second_ui.visible, "Monster behind the camera is hidden")
	second.global_position = on_screen
	second.fighter.take_hit(999, Vector2.RIGHT)
	check(not second_ui.visible and second.state == Monster.State.DEFEATED, "Defeat hides only the defeated overhead")
	# Drive the existing respawn timer to its boundary in the test.
	second._physics_process(Monster.RESPAWN_DELAY + 0.01)
	await frames()
	check(second_ui.visible and second_ui.get_node("Content/HealthBar").ratio == 1.0 and first.fighter.health == 267 - Rules.BASIC_DAMAGE,
		"Actual respawn restores only its own overhead")
	second.queue_free()
	await frames()
	check(not is_instance_valid(second_ui) and layer.get_child_count() == 1, "Removing the monster frees its overhead")

	var learning := gameplay.get_node("StatusStack/Missions") as Control
	var header := learning.get_node("Header") as Button
	var details := learning.get_node("Entry") as Control
	var status := details.get_node("SkillStatus") as Label
	var remove := details.get_node("Remove") as Button
	var restore := learning.get_node("Restore") as Button
	var station := world.get_node("TrainingStation")
	var skills := world.character_state.skills
	var skill_id := World.TRAINING_SLASH.skill_id
	var chevron := header.get_node("Content/ArrowSlot/Chevron") as Node2D
	await check_mission_header(world, header, details, restore, Vector2i(1280, 720))
	await check_mission_header(world, header, details, restore, Vector2i(640, 360))
	check(details.visible and status.text.contains("0 / 3"), "Learning starts on the current progress")
	click(header)
	await frames()
	for step in range(3):
		station.train(skills)
	skills.record_skill_experience(skill_id, 12)
	click(header)
	await frames()
	check(details.visible and status.text.contains("Lv.") and status.text.contains("12 XP"),
		"Learning and XP continue while collapsed and show the newest values when expanded")
	var mission_id: StringName = hud.TRAINING_MISSION_ID
	click(remove)
	await frames()
	check(not details.visible and restore.visible and not hud.is_mission_tracked(mission_id) and
		skills.has_skill(skill_id) and skills.get_skill_experience(skill_id) == 12,
		"Removing the tracked ID hides only the HUD entry")
	click(header)
	await frames()
	check(is_zero_approx(chevron.rotation) and not restore.visible and not details.visible,
		"Only the arrow and title show when collapsed, including after untracking")
	hud.set_mission_tracked(mission_id, true)
	check(hud.is_mission_tracked(mission_id) and not details.visible, "Pin integration preserves the independent collapsed state")
	skills.record_skill_experience(skill_id, 3)
	click(header)
	await frames()
	check(details.visible and status.text.contains("15 XP"), "Re-tracking by ID displays current data once expanded")
	click(remove)
	await frames()
	click(restore)
	await frames()
	check(details.visible and not restore.visible and status.text.contains("15 XP"), "Expanded HUD still offers manual re-tracking")
	check(not world.actor.get_node("AttackMotion").visible and world.gathering.target == null,
		"Using mission buttons does not attack or start gathering")
	tap(KEY_TAB)
	check(not first_ui.is_visible_in_tree() and not learning.is_visible_in_tree(), "Tab hides world overheads and learning panel")
	tap(KEY_TAB)
	await frames()
	check(first_ui.is_visible_in_tree() and learning.is_visible_in_tree(), "Closing Tab restores the panels")
	print("HUD overhead and learning checks finished with %d failure(s)." % failures)
	quit(0 if failures == 0 else 1)


func check_mission_header(world: World, header: Button, details: Control, restore: Button,
		window_size: Vector2i) -> void:
	root.size = window_size
	await frames()
	var viewport := root.get_visible_rect()
	var chevron := header.get_node("Content/ArrowSlot/Chevron") as Node2D
	var title := header.get_node("Content/Title") as Label
	var header_rect := header.get_global_rect()
	var title_rect := title.get_global_rect()
	var center := chevron.global_position
	var blank := Vector2(header_rect.end.x - 8.0, header_rect.get_center().y)
	check(header.text.is_empty() and title.text == "미션" and center.x < title_rect.position.x and
		viewport.encloses(header_rect) and header_rect.has_point(blank) and blank.x > title_rect.end.x,
		"Mission header encloses the arrow, label, and trailing space at %s" % window_size)
	for point: Vector2 in [center, title_rect.get_center(), blank]:
		check(is_equal_approx(chevron.rotation, PI * 0.5), "The open chevron faces down")
		Input.action_press(&"basic_attack")
		click_at(point)
		for frame in range(4):
			await physics_frame
		Input.action_release(&"basic_attack")
		check(is_zero_approx(chevron.rotation) and not details.visible and not restore.visible,
			"Each part of the header collapses the mission at %s" % window_size)
		check(chevron.global_position.is_equal_approx(center) and header.get_global_rect() == header_rect and
			title.get_global_rect() == title_rect, "Rotation leaves the icon center and header layout unchanged")
		check(not world.actor.get_node("AttackMotion").visible and world.gathering.target == null,
			"A header click and held attack cannot trigger gameplay")
		click_at(point)
		await frames()
		check(is_equal_approx(chevron.rotation, PI * 0.5) and details.visible and
			viewport.encloses(details.get_global_rect()), "Each part of the header also expands the mission")


func frames() -> void:
	for i in range(4):
		await process_frame


func click(button: Button) -> void:
	click_at(button.get_global_rect().get_center())


func click_at(point: Vector2) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = point
		event.pressed = pressed
		root.push_input(event, true)


func tap(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.pressed = pressed
		root.push_input(event, true)


func check(condition: bool, test_name: String) -> void:
	if not condition:
		failures += 1
		push_error(test_name)
