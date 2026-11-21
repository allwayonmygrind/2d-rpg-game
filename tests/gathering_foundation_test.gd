extends SceneTree

const Scene = preload("res://scenes/game/game_world.tscn")
const World = preload("res://scripts/game/game_world.gd")
const Site = preload("res://scripts/gathering/gathering_resource.gd")
const Settings = preload("res://scripts/gathering/gathering_settings.gd")
const Inventory = preload("res://scripts/inventory/inventory.gd")

var failures := 0


func _initialize() -> void:
	run_checks.call_deferred()


func run_checks() -> void:
	root.size = Vector2i(1152, 648)
	var world := Scene.instantiate() as World
	world.gathering_settings = Settings.new(true)
	world.gathering_settings.mode = Settings.Mode.TOGGLE
	root.add_child(world)
	world.get_node("Monster").set_physics_process(false)
	var wood := world.get_node("GatheringSites/Wood") as Site
	var ore := world.get_node("GatheringSites/Stone") as Site
	wood.action_interval = 0.12
	ore.action_interval = 0.12
	await check_modes(world, wood)
	await check_ore(world, ore)
	await check_interruptions(world, wood)
	print("Gathering foundation checks finished with %d failure(s)." % failures)
	quit(0 if failures == 0 else 1)


func check_modes(world: World, wood: Site) -> void:
	var pages := world.get_node("HUD/EscapeMenu/Panel/Scroll/Pages")
	var mode := pages.get_node("Detail/Mode") as OptionButton
	check(mode.get_selected_id() == Settings.Mode.TOGGLE, "The settings menu exposes the default toggle setting")
	world.actor.global_position = wood.global_position + Vector3.UP * 0.02 + Vector3.RIGHT * (wood.interaction_radius + 0.1)
	await ticks(3)
	tap(KEY_E)
	await ticks(3)
	check(not wood.prompt.visible and world.gathering.target == null, "Out of range does not show or start gathering")
	world.actor.global_position = wood.global_position + Vector3.BACK * 0.5
	await ticks(3)
	check(wood.prompt.visible and wood.prompt.text.begins_with("E"), "Within reach displays E")
	tap(KEY_E)
	await ticks(4)
	check(world.gathering.target == wood and wood.remaining == 10, "Toggled gathering waits for a full action after E release")
	await ticks(7)
	check(wood.remaining == 8 and world.inventory.get_quantity(&"test_wood") == 2, "One action grants two wood")
	tap(KEY_E)
	await ticks(12)
	check(world.gathering.target == null and wood.remaining == 8, "Second tap cancels without payout")

	choose_gathering_mode(pages, mode, Settings.Mode.HOLD)
	check(mode.get_selected_id() == Settings.Mode.HOLD and Settings.new(true).mode == Settings.Mode.HOLD, "Changing the setting persists independently")
	key(KEY_E, true)
	await ticks(4)
	key(KEY_E, false)
	await ticks(12)
	check(world.gathering.target == null and wood.remaining == 8, "Releasing hold discards partial progress")
	key(KEY_E, true)
	await ticks(11)
	check(wood.remaining == 6 and world.inventory.get_quantity(&"test_wood") == 4, "Holding E grants each completed action")
	key(KEY_E, false)
	await ticks(2)
	check(world.gathering.target == null, "E release stops a live hold")
	choose_gathering_mode(pages, mode, Settings.Mode.TOGGLE)
	check(mode.get_selected_id() == Settings.Mode.TOGGLE and Settings.new(true).mode == Settings.Mode.TOGGLE, "Toggle mode survives opening the settings file again")
	DirAccess.remove_absolute(Settings.TEST_PATH)


func choose_gathering_mode(pages: Node, mode: OptionButton, selected: Settings.Mode) -> void:
	tap(KEY_ESCAPE)
	pages.get_node("Root/OpenSettings").pressed.emit()
	pages.get_node("Settings/Controls").pressed.emit()
	check(mode.is_visible_in_tree(), "The option is visible in the Controls settings page")
	mode.item_selected.emit(mode.get_item_index(selected))
	for step in range(3):
		tap(KEY_ESCAPE)


func check_ore(world: World, ore: Site) -> void:
	world.actor.global_position = ore.global_position + Vector3.BACK * 0.5
	await ticks(3)
	tap(KEY_E)
	for quantity in [3, 6, 7]:
		for frame in range(24):
			if world.inventory.get_quantity(&"test_stone") >= quantity:
				break
			await physics_frame
		var message := world.get_node_or_null("HUD/LeftFooter/PickupMessages/test_stone") as Label
		check(world.inventory.get_quantity(&"test_stone") == quantity and ore.remaining == 7 - quantity and
			message != null and message.text == "돌 +%d" % quantity, "Ore payout and HUD agree at %d" % quantity)
	check(world.gathering.target == null and ore.prompt.text.contains("고갈"), "Depletion stops automatically")
	tap(KEY_E)
	await ticks(12)
	check(ore.remaining == 0 and world.inventory.get_quantity(&"test_stone") == 7, "Depleted site cannot pay or regenerate")


func check_interruptions(world: World, wood: Site) -> void:
	var safe_position := wood.global_position + Vector3.BACK * 0.5
	var motion := world.actor.get_node("AttackMotion") as Node3D
	var skills := world.character_state.skills
	var slash := World.TRAINING_SLASH
	var baseline := wood.remaining
	wood.action_interval = 0.25
	for action in ["move", "attack", "skill", "dodge", "guard", "range", "death"]:
		world.actor.global_position = safe_position
		await ticks(3)
		tap(KEY_E)
		await ticks(14)
		check(world.gathering.target == wood and wood.remaining == baseline, "Action pending before %s" % action)
		match action:
			"move":
				Input.action_press(&"move_right")
			"attack":
				var away := world.camera.unproject_position(safe_position + Vector3.BACK * 2.0 + World.HIT_HEIGHT)
				mouse(MOUSE_BUTTON_LEFT, true, away)
				mouse(MOUSE_BUTTON_LEFT, false, away)
			"skill":
				var event := InputEventMouseMotion.new()
				event.position = world.camera.unproject_position(safe_position + Vector3.BACK * 2.0 + World.HIT_HEIGHT)
				root.push_input(event, true)
				tap(KEY_Q)
			"dodge":
				tap(KEY_SPACE)
			"guard":
				Input.action_press(&"combat_guard")
				mouse(MOUSE_BUTTON_RIGHT, true)
			"range":
				world.actor.global_position = safe_position + Vector3.RIGHT * 3.0
			"death":
				world.player_fighter.take_hit(100, Vector2.RIGHT)
		await ticks(3)
		check(world.gathering.target == null and wood.remaining == baseline and world.inventory.get_quantity(&"test_wood") == 4,
			"%s cancels without paying the unfinished action" % action)
		match action:
			"move":
				check(world.actor.global_position.x > safe_position.x, "Movement still executes")
				Input.action_release(&"move_right")
			"attack":
				check(motion.visible, "Basic attack still executes")
				skills.add_learning_progress(slash, slash.required_learning_progress)
				skills.try_acquire(slash)
			"skill":
				check(motion.visible, "Learned skill still executes")
			"dodge":
				check(world.player_fighter.evading, "Dodge still executes")
			"guard":
				check(world.player_fighter.guarding, "Guard still executes")
				mouse(MOUSE_BUTTON_RIGHT, false)
				Input.action_release(&"combat_guard")
		await ticks(80 if action == "death" else 30)
	check(world.player_fighter.is_alive() and skills.get_skill_experience(slash.skill_id) > 0, "Respawn and skill XP still work")

	world.actor.global_position = safe_position
	world.inventory.add_item(&"test_wood", Inventory.MAX_QUANTITY - 4)
	await ticks(3)
	tap(KEY_E)
	await ticks(20)
	check(world.gathering.target == null and wood.remaining == baseline and world.inventory.get_quantity(&"test_wood") == Inventory.MAX_QUANTITY,
		"An unsuccessful inventory grant leaves the resource unchanged")


func tap(code: Key) -> void:
	key(code, true)
	key(code, false)


func key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	root.push_input(event, true)


func mouse(button: MouseButton, pressed: bool, position := Vector2(655, 130)) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	event.position = position
	root.push_input(event, true)


func ticks(count: int) -> void:
	for frame in range(count):
		await physics_frame


func check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		push_error(description)
