extends SceneTree

const Scene = preload("res://scenes/game/game_world.tscn")
const World = preload("res://scripts/game/game_world.gd")
const Hud = preload("res://scripts/game/game_hud.gd")
const Overhead = preload("res://scripts/game/monster_overhead_ui.gd")
const Zoom = preload("res://scripts/game/camera_zoom.gd")
const Monster = preload("res://scripts/experiments/hybrid_monster.gd")
const Combat = preload("res://scripts/game/player_combat_3d.gd")
const Rules = preload("res://scripts/combat/combat_rules.gd")
const WORLD := Vector3(-4, 0.02, 4)

var failures := 0


func _initialize() -> void:
	run_checks.call_deferred()


func run_checks() -> void:
	var args := OS.get_cmdline_user_args()
	var phase := args[0] if not args.is_empty() else ""
	if phase == "restore":
		var restored := Scene.instantiate() as World
		root.add_child(restored)
		check(is_equal_approx(restored.camera.size, 13.0 / 1.72), "Zoom restores at startup in a second process")
		restored.free()
		finish()
		return

	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1280, 720)
	var world := Scene.instantiate() as World
	root.add_child(world)
	var camera := world.camera
	var monster := world.get_node("Monster") as Monster
	monster.set_physics_process(false)
	world.actor.global_position = WORLD
	monster.global_position = WORLD + Vector3.RIGHT * 1.5
	await ticks(3)
	world.set_physics_process(false)
	var zoom := world._camera_zoom
	var hud := world.get_node("HUD") as Hud
	var pages := hud.escape_menu.get_node("Panel/Scroll/Pages")
	var options := pages.get_node("Detail/CameraZoom")
	var slider := options.get_node("Slider") as HSlider
	var value := options.get_node("Header/Value") as Label
	var status := hud.get_node("GameplayHUD/StatusStack") as Control
	var hud_size := status.size
	var player_position := world.actor.global_position
	var monster_position := monster.global_position
	var camera_basis := camera.global_basis
	check(camera.projection == Camera3D.PROJECTION_ORTHOGONAL and is_equal_approx(rad_to_deg(-camera.rotation.x), 55.0) and
		camera.size == 13.0 and zoom.target_percent == 100.0, "Initial projection matches the original camera")

	var center := root.get_visible_rect().get_center()
	wheel(center, MOUSE_BUTTON_WHEEL_UP)
	check(is_equal_approx(slider.value, 110.0) and value.text == "110%" and camera.size == 13.0,
		"Wheel synchronizes UI and starts a smooth transition")
	zoom._process(0.05)
	check(camera.size < 13.0 and camera.size > 13.0 / 1.1, "Camera reaches an intermediate size")
	for step in 40:
		wheel(center, MOUSE_BUTTON_WHEEL_UP)
	await settle()
	check(zoom.target_percent == 300.0 and is_equal_approx(camera.size, 13.0 / 3.0), "Repeated wheel input clamps at 300%")
	for step in 40:
		wheel(center, MOUSE_BUTTON_WHEEL_DOWN)
	await settle()
	check(zoom.target_percent == 25.0 and camera.size == 52.0, "Repeated wheel input clamps at 25%")
	check(status.size == hud_size and camera.global_basis.is_equal_approx(camera_basis) and
		world.actor.global_position.is_equal_approx(player_position) and monster.global_position == monster_position,
		"Zoom preserves transform and screen HUD size")

	key(KEY_TAB)
	var tabs := hud.get_node("UnifiedCharacterMenu/MainLayout/LeftContent") as TabContainer
	for index in [0, 3, 4]:
		tabs.current_tab = index
		wheel(center, MOUSE_BUTTON_WHEEL_UP)
		check(zoom.target_percent == 25.0, "Character menu pages suppress world wheel")
	key(KEY_ESCAPE)
	key(KEY_ESCAPE)
	pages.get_node("Root/OpenSettings").pressed.emit()
	pages.get_node("Settings/Graphics").pressed.emit()
	check(slider.is_visible_in_tree() and slider.value == 25.0 and value.text == "25%", "Graphics displays wheel-selected zoom")
	wheel(slider.get_global_rect().get_center(), MOUSE_BUTTON_WHEEL_UP)
	check(zoom.target_percent == 25.0 and slider.value == 25.0, "Scrolling in Graphics does not change zoom")
	slider.value = 175.0
	await settle()
	check(is_equal_approx(camera.size, 13.0 / 1.75) and value.text == "175%", "Slider applies zoom while menu is open")
	options.get_node("Reset").pressed.emit()
	await settle()
	check(camera.size == 13.0 and slider.value == 100.0, "Reset returns to the original viewport")
	for step in 3:
		key(KEY_ESCAPE)
	check(not hud.escape_menu.visible, "Escape returns to world")
	world.set_physics_process(true)

	var site := world.get_node("GatheringSites").get_child(0)
	var near := world.actor.global_position + Vector3.LEFT
	var far := world.actor.global_position + Vector3.LEFT * 1.8
	for percent in [25.0, 300.0]:
		zoom.set_target(percent)
		await settle()
		site.global_position = near
		check(site.can_reach(world.actor), "Harvest in reach at %s%%" % percent)
		site.global_position = far
		check(not site.can_reach(world.actor), "Harvest out of reach at %s%%" % percent)
		monster.global_position = world.actor.global_position + Vector3.RIGHT * (Combat.ATTACK_REACH + 0.2)
		var before := monster.fighter.health
		world._combat._swing_facing = Vector2.RIGHT
		check(world._combat._strike(Rules.BASIC_DAMAGE, Combat.ATTACK_REACH, Rules.BASIC_HALF_ANGLE) == 0,
			"Strike beyond range at %s%%" % percent)
		monster.global_position = world.actor.global_position + Vector3.RIGHT * 1.5
		check(world._combat._strike(Rules.BASIC_DAMAGE, Combat.ATTACK_REACH, Rules.BASIC_HALF_ANGLE) == Rules.BASIC_DAMAGE and
			monster.fighter.health == before - Rules.BASIC_DAMAGE, "Strike in range at %s%%" % percent)

	zoom.set_target(100.0)
	await settle()
	monster.fighter.take_hit(1, Vector2.LEFT)
	var feedback := hud.get_node("HitText")
	var popup := feedback.get_child(feedback.get_child_count() - 1) as Label
	var hit := monster.global_position + World.HIT_HEIGHT
	var x_offset := popup.global_position.x - camera.unproject_position(hit).x
	var overhead := hud.get_node("GameplayHUD/MonsterOverheads").get_child(0) as Overhead
	zoom.set_target(160.0)
	await settle()
	check(is_instance_valid(popup) and popup.visible and
		is_equal_approx(popup.global_position.x - camera.unproject_position(hit).x, x_offset),
		"Already visible damage text reprojects its hit location during zoom")
	var head := camera.unproject_position(overhead.head_position())
	check(overhead.visible and absf(overhead.get_global_rect().get_center().x - head.x) < 1.0 and
		is_equal_approx(overhead.head_position().distance_to(monster.sprite.global_position), monster.sprite.get_aabb().end.y) and
		absf(overhead.get_global_rect().end.y + 5.0 - head.y) < 1.0,
		"Monster overhead aligns with the zoomed camera")
	var prior_offset := camera.global_position - world.actor.global_position
	world.actor.global_position += Vector3.FORWARD
	await ticks(3)
	check((camera.global_position - world.actor.global_position).is_equal_approx(prior_offset), "Camera keeps tracking the actor")
	await create_timer(Zoom.SAVE_DELAY).timeout
	var saved := ConfigFile.new()
	check(saved.load(Zoom.SETTINGS_PATH) == OK and saved.get_value("camera", "zoom_percent") == 160.0,
		"The settled value is saved without waiting for shutdown")

	check_setting("bad", 100.0)
	check_setting(0.0, 25.0)
	check_setting(501.0, 300.0)
	var corrupted := FileAccess.open("user://camera_zoom_validation.cfg", FileAccess.WRITE)
	corrupted.store_string("[broken")
	corrupted.close()
	check_setting_load(100.0)
	# 두 번째 프로세스는 종료 직전 저장된 값도 읽을 수 있어야 한다.
	zoom.set_target(172.0)
	world.free()
	finish()


func check_setting(value: Variant, expected: float) -> void:
	var config := ConfigFile.new()
	config.set_value("camera", "zoom_percent", value)
	check(config.save("user://camera_zoom_validation.cfg") == OK, "Write test setting")
	check_setting_load(expected)


func check_setting_load(expected: float) -> void:
	var camera := Camera3D.new()
	var zoom := Zoom.new(camera, "user://camera_zoom_validation.cfg")
	check(zoom.target_percent == expected, "Malformed or out-of-range setting is safe")
	zoom.free()
	camera.free()


func key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = true
	root.push_input(event, true)
	event.pressed = false
	root.push_input(event, true)


func wheel(point: Vector2, button: MouseButton) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.position = point
	event.global_position = point
	event.pressed = true
	root.push_input(event, true)


func ticks(count: int) -> void:
	for step in count:
		await physics_frame


func settle() -> void:
	await create_timer(0.23).timeout
	await process_frame


func check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		push_error(description)


func finish() -> void:
	print("Camera zoom checks finished with %d failure(s)." % failures)
	quit(1 if failures else 0)
