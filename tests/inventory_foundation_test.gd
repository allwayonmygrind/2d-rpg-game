extends SceneTree

const Scene = preload("res://scenes/game/game_world.tscn")
const World = preload("res://scripts/game/game_world.gd")
const Inventory = preload("res://scripts/inventory/inventory.gd")
const Site = preload("res://scripts/gathering/gathering_resource.gd")
const Settings = preload("res://scripts/gathering/gathering_settings.gd")
const WOOD := &"test_wood"
const STONE := &"test_stone"

var failures := 0


func _initialize() -> void:
	run_checks.call_deferred()


func run_checks() -> void:
	test_model()
	await test_world()
	print("Inventory foundation checks finished with %d failure(s)." % failures)
	quit(0 if failures == 0 else 1)


func test_model() -> void:
	var inventory := Inventory.new([World.TEST_WOOD, World.TEST_STONE])
	var other := Inventory.new([World.TEST_WOOD, World.TEST_STONE])
	var events := [0]
	inventory.changed.connect(func(): events[0] += 1)
	check(inventory.add_item(WOOD, 2) and inventory.add_item(WOOD, 3), "Known items can be added")
	check(inventory.get_quantity(WOOD) == 5 and inventory.has_item(WOOD, 5), "Repeated IDs accumulate")
	check(other.get_quantity(WOOD) == 0, "Inventories sharing definitions are independent")
	check(inventory.remove_item(WOOD, 4) and inventory.get_quantity(WOOD) == 1, "Removal subtracts quantity")
	check(not inventory.remove_item(WOOD, 2) and not inventory.remove_item(WOOD, -1), "Invalid removal is rejected")
	check(inventory.remove_item(WOOD, 1) and not inventory.has_item(WOOD) and inventory.get_item_ids().is_empty(), "Zero-quantity entry disappears")
	check(not inventory.add_item(&"unknown", 1) and not inventory.add_item(STONE, -1), "Unknown IDs and negative amounts are rejected")
	check(inventory.add_item(STONE, Inventory.MAX_QUANTITY) and not inventory.add_item(STONE, 1), "Overflow is refused without limiting valid 64-bit quantities")
	check(events[0] == 5, "Only successful changes emit signals")
	check(other.restore_snapshot(inventory.save_snapshot()) and other.get_quantity(STONE) == Inventory.MAX_QUANTITY, "Maximum quantity survives snapshot round trip")
	check(not other.restore_snapshot({"test_stone": "9223372036854775808"}) and other.get_quantity(STONE) == Inventory.MAX_QUANTITY, "An out-of-range save quantity leaves the model unchanged")


func test_world() -> void:
	root.size = Vector2i(1152, 648)
	var world := Scene.instantiate() as World
	world.gathering_settings.mode = Settings.Mode.HOLD
	root.add_child(world)
	world.get_node("Monster").set_physics_process(false)
	var wood := world.get_node("GatheringSites/Wood") as Site
	var stone := world.get_node("GatheringSites/Stone") as Site
	for site in [wood, stone]:
		site.units_per_action = 1
		site.action_interval = 0.05
	var station := world.get_node("TrainingStation") as Node3D
	var menu := world.get_node("HUD/UnifiedCharacterMenu") as Control
	var tabs := menu.get_node("MainLayout/LeftContent") as TabContainer
	var panel := menu.get_node("MainLayout/LeftContent/Inventory/Content/InventoryPanel") as Control
	var list := panel.get_node("Content/Items") as ItemList
	var description := panel.get_node("Content/Description") as Label
	var messages := world.get_node("HUD/LeftFooter/PickupMessages") as VBoxContainer
	var save_status := world.get_node("HUD/LeftFooter/SaveStatus") as Label
	world.get_node("HUD").show_save_status("저장 완료")
	var save_hint := save_status.text
	var motion := world.actor.get_node("AttackMotion") as Node3D
	var skills := world.character_state.skills
	var wood_position := wood.global_position
	tap(KEY_TAB)
	check(tabs.current_tab == 0 and not panel.is_visible_in_tree(), "Character opens without inventory")
	tabs.current_tab = 4
	check(panel.is_visible_in_tree() and list.item_count == 0 and description.text.contains("없습니다"), "The inventory tab shows the empty inventory")
	tabs.current_tab = 2
	check(not panel.is_visible_in_tree(), "A different tab hides the inventory")
	tap(KEY_TAB)
	check(not menu.visible, "Tab closes the menu from another page")
	tap(KEY_TAB)
	check(tabs.current_tab == 0 and not panel.is_visible_in_tree(), "Reopening shows character alone")
	tap(KEY_TAB)

	tap(KEY_E)
	await ticks(3)
	check(world.inventory.get_item_ids().is_empty(), "E away from test objects grants nothing")
	world.actor.global_position = station.global_position + Vector3.RIGHT
	wood.global_position = station.global_position
	await ticks(3)
	tap(KEY_E)
	await ticks(3)
	check(skills.get_learning_progress(World.TRAINING_SLASH.skill_id) == 1 and not world.inventory.has_item(WOOD), "Training wins a single E press when both are reachable")
	wood.global_position = wood_position
	world.actor.global_position = wood.global_position + Vector3.BACK * 0.5
	await ticks(3)
	check(wood.prompt.visible, "Nearby wood station shows its prompt")
	tap(KEY_TAB)
	tap(KEY_E)
	await ticks(3)
	check(world.gathering.target == null and not wood.prompt.visible, "Tab blocks gathering at a reachable resource")
	tap(KEY_TAB)
	var wood_message: Label
	for count in range(1, 6):
		await gather_once()
		var row := messages.get_node_or_null("test_wood") as Label
		if count == 1:
			wood_message = row
		check(row != null and row == wood_message and row.text == "나무 +%d" % count and row.visible and row.modulate.a == 1.0,
			"Rapid wood pickups update the same fully visible row through +%d" % count)
	check(world.inventory.get_quantity(WOOD) == 5 and skills.get_learning_progress(World.TRAINING_SLASH.skill_id) == 1, "Repeatable wood pickup never advances training")
	world.actor.global_position = stone.global_position + Vector3.BACK * 0.5
	await ticks(3)
	await gather_once()
	var stone_message := messages.get_node_or_null("test_stone") as Label
	check(stone_message != null and stone_message.text == "돌 +1" and wood_message.text == "나무 +5", "Wood and stone have independent rows")
	for other: Control in [menu, save_status, world.get_node("HUD/RegionStatus")]:
		check(not messages.get_global_rect().intersects(other.get_global_rect()), "Pickup rows avoid %s" % other.name)
	check(save_status.text == save_hint, "Pickup messages leave the save hint alone")
	tap(KEY_TAB)
	tabs.current_tab = 4
	check(world.inventory.get_quantity(STONE) == 1 and list.item_count == 2, "The inventory reflects both gathered items")
	check(list.get_item_text(0) == "돌 × 1" and list.get_item_text(1) == "나무 × 5", "Rows show actual quantities")
	list.select(1)
	list.item_selected.emit(1)
	tabs.current_tab = 1
	check(not panel.is_visible_in_tree(), "Equipment shows no inventory")
	tabs.current_tab = 4
	check(list.is_selected(1) and description.text == World.TEST_WOOD.description, "Equipment tab preserves the selected item and description")
	tap(KEY_TAB)
	world.actor.global_position = wood.global_position + Vector3.BACK * 0.5
	await ticks(3)
	await gather_once()
	check(wood_message.text == "나무 +6" and stone_message.text == "돌 +1", "Switching item types does not break the wood streak")
	check(list.is_selected(1) and list.get_item_text(1) == "나무 × 6" and description.text == World.TEST_WOOD.description,
		"Quantity updates retain the same selection in the inventory tab")

	for frame in range(120):
		if not is_instance_valid(wood_message) or wood_message.modulate.a < 0.98:
			break
		await physics_frame
	check(is_instance_valid(wood_message) and wood_message.visible and wood_message.modulate.a > 0.0 and wood_message.modulate.a < 1.0,
		"Idle message fades through an intermediate opacity")
	await gather_once()
	var new_wood_message := messages.get_node_or_null("test_wood") as Label
	check(new_wood_message != null and new_wood_message.text == "나무 +1" and new_wood_message.modulate.a == 1.0,
		"Pickup after the 1.5 second window starts at +1 even during a fade")
	check(world.inventory.get_quantity(WOOD) == 7, "Message reset does not reset inventory quantity")
	await create_timer(1.9).timeout
	check(messages.get_child_count() == 0, "Faded rows are removed")
	tap(KEY_TAB)
	tabs.current_tab = 4
	await process_frame
	await process_frame
	list.deselect_all()
	var row_point := list.get_global_rect().position + Vector2(12, 12)
	Input.action_press(&"basic_attack")
	pointer(row_point, true)
	await ticks(10)
	check(list.is_selected(0) and description.text == World.TEST_STONE.description and not motion.visible, "Inventory row selects a description without attacking")
	var outside := Vector2(menu.get_global_rect().get_center().x, menu.get_global_rect().position.y - 12)
	var move := InputEventMouseMotion.new()
	move.position = outside
	root.push_input(move, true)
	await ticks(10)
	check(not motion.visible, "Holding a click started in inventory cannot attack after dragging outside")
	pointer(outside, false)
	Input.action_release(&"basic_attack")
	pointer(outside, true)
	pointer(outside, false)
	await ticks(3)
	check(not motion.visible, "The menu backdrop blocks a separate click outside the panels")
	tap(KEY_TAB)
	pointer(outside, true)
	pointer(outside, false)
	await ticks(3)
	check(motion.visible, "A new click attacks after closing the menu")

	world.player_fighter.take_hit(100, Vector2.RIGHT)
	tap(KEY_E)
	await ticks(80)
	check(world.player_fighter.is_alive() and world.inventory.get_quantity(WOOD) == 7 and world.inventory.get_quantity(STONE) == 1, "Death and respawn retain items without granting a pickup")


func tap(code: Key) -> void:
	for pressed in [true, false]:
		key(code, pressed)


func gather_once() -> void:
	key(KEY_E, true)
	await ticks(5)
	key(KEY_E, false)
	await ticks(2)


func key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = pressed
	root.push_input(event, true)


func pointer(point: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	event.position = point
	root.push_input(event, true)


func ticks(count: int) -> void:
	for frame in range(count):
		await physics_frame


func check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		push_error(description)
