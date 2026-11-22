extends SceneTree

const Scene = preload("res://scenes/game/game_world.tscn")
const World = preload("res://scripts/game/game_world.gd")
const Item = preload("res://data/items/item_definition.gd")
const Inventory = preload("res://scripts/inventory/inventory.gd")
const Equipment = preload("res://scripts/equipment/equipment_state.gd")
const SaveSlot = preload("res://scripts/save/save_slot.gd")
const WEAPON := &"weapon"
const DEFENSE := &"defense_equipment"
const BLADE := &"test_equipment_weapon"
const SHIELD := &"test_equipment_defense"

var failures := 0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var phase := OS.get_cmdline_user_args()
	if "gui" not in phase:
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
		root.size = Vector2i(1280, 720)
	var world := Scene.instantiate() as World
	world.inventory = fixture_inventory()
	world.save_slot = SaveSlot.new(true)
	root.add_child(world)
	world.get_node("Monster").set_physics_process(false)
	await ticks(6)
	if "restore" in phase:
		key(KEY_F10)
		await ticks(3)
		check_saved_equipment(world)
	elif "gui" in phase:
		await check_gui(world)
	else:
		check_transfer_rules()
		await check_ui_and_save(world)
	print("Equipment checks finished with %d failure(s)." % failures)
	quit(0 if failures == 0 else 1)


func fixture_inventory() -> Inventory:
	var blade := Item.new()
	blade.item_id = BLADE
	blade.display_name = "검증용 무기"
	blade.category = WEAPON
	var shield := Item.new()
	shield.item_id = SHIELD
	shield.display_name = "검증용 방어장비"
	shield.category = DEFENSE
	return Inventory.new([World.TEST_WOOD, World.TEST_STONE, blade, shield])


func check_transfer_rules() -> void:
	var inventory := fixture_inventory()
	var equipment := Equipment.new(inventory)
	check(not equipment.equip(WEAPON, BLADE), "An unowned item cannot be equipped")
	inventory.add_item(BLADE, 2)
	inventory.add_item(SHIELD, 1)
	inventory.add_item(&"test_wood", 1)
	check(not equipment.equip(WEAPON, &"unknown") and not equipment.equip(WEAPON, &"test_wood") and
		not equipment.equip(DEFENSE, BLADE) and not equipment.equip(&"armor", SHIELD),
		"Unknown, material, mismatched and unavailable slots are refused")
	var before := inventory.save_snapshot()
	check(not equipment.unequip(WEAPON) and inventory.save_snapshot() == before and equipment.save_snapshot().is_empty(),
		"Rejected actions do not change either state")
	var observed: Array = []
	var record := func(): observed.append([equipment.get_item_id(WEAPON), inventory.get_quantity(BLADE)])
	inventory.changed.connect(record)
	equipment.changed.connect(record)
	check(equipment.equip(WEAPON, BLADE) and observed == [[BLADE, 1], [BLADE, 1]], "Both signals see the completed transfer")
	check(not equipment.equip(WEAPON, BLADE) and not equipment.equip(DEFENSE, BLADE), "A second slot cannot use that item")
	check(equipment.equip(DEFENSE, SHIELD) and inventory.get_quantity(SHIELD) == 0, "Defense uses its independent slot")
	inventory.add_item(BLADE, Inventory.MAX_QUANTITY - 1)
	observed.clear()
	check(not equipment.unequip(WEAPON) and equipment.get_item_id(WEAPON) == BLADE and
		inventory.get_quantity(BLADE) == Inventory.MAX_QUANTITY and observed.is_empty(),
		"Returning to a full stack leaves both states and signals untouched")
	inventory.remove_item(BLADE, 1)
	observed.clear()
	check(equipment.unequip(WEAPON) and observed == [[&"", Inventory.MAX_QUANTITY], [&"", Inventory.MAX_QUANTITY]],
		"Unequip restores one item before signaling")
	inventory.changed.disconnect(record)
	equipment.changed.disconnect(record)


func check_ui_and_save(world: World) -> void:
	world.inventory.add_item(BLADE, 2)
	world.inventory.add_item(SHIELD, 1)
	world.character_state.level = 6
	world.character_state.masteries.award_action({&"woodcutting": 24})
	var tabs := open_equipment(world)
	var panel := tabs.get_node("Equipment/EquipmentPanel") as Control
	await frames()
	var items := panel.get_node("%Items") as ItemList
	select_row(items)
	await click_button(panel, panel.get_node("%Equip"))
	check(world.equipment.get_item_id(WEAPON) == BLADE and items.get_item_text(0).ends_with("× 1"),
		"Clicking Equip updates the selected equipment row")
	var weapon := panel.get_node("%Slots").get_node("Weapon/Row")
	check(weapon.get_node("Status").text == "검증용 무기" and panel.get_node("%Equip").disabled,
		"The mounted name appears and an occupied slot refuses new equip")
	await click_button(panel, panel.get_node("%Categories").get_child(1))
	select_row(items)
	await click_button(panel, panel.get_node("%Equip"))
	check(panel.get_node("%Empty").visible and world.inventory.get_quantity(SHIELD) == 0, "Last copy moves out of owned list")

	tabs.current_tab = 4
	var inventory_list := tabs.get_node("Inventory/Content/InventoryPanel/Content/Items") as ItemList
	check(inventory_list.item_count == 1 and inventory_list.get_item_text(0).ends_with("× 1"), "Inventory reflects both equipment transfers")
	tabs.current_tab = 1
	await frames()
	key(KEY_F9)
	await ticks(3)
	var saved := world.save_slot.read_snapshot()
	check(saved.get("version") == 6 and saved.get("equipment") == {"weapon": String(BLADE), "defense_equipment": String(SHIELD)},
		"F9 persists both slots as IDs")
	await click_button(panel, weapon.get_node("Unequip"))
	check(world.inventory.get_quantity(BLADE) == 2 and world.equipment.get_item_id(WEAPON).is_empty() and
		weapon.get_node("Status").text == "미장착", "Unequip updates inventory and slot")
	key(KEY_F10)
	await ticks(3)
	check_saved_equipment(world)
	check(weapon.get_node("Status").text == "검증용 무기", "F10 updates existing equipment UI")

	var state := world.character_state.save_snapshot()
	var inventory := world.inventory.save_snapshot()
	var equipment := world.equipment.save_snapshot()
	var position := world.actor.global_position
	var monster := world.get_node("Monster")
	var monster_state: Dictionary = monster.save_snapshot()
	var resources := world._resource_snapshot()
	var seeds: Dictionary = world.get_node("WorldRegions").save_snapshot(position)
	for invalid: Variant in [null, [], {"bad_slot": BLADE}, {"weapon": "unknown"}, {"weapon": "test_wood"},
			{"weapon": SHIELD}, {"weapon": 2}, {"weapon": {"item_id": BLADE, "quantity": 2}},
			{"weapon": BLADE, "defense_equipment": BLADE}]:
		var bad := saved.duplicate(true)
		bad["equipment"] = invalid
		bad["character"]["level"] = "99"
		bad["inventory"] = {}
		bad["resources"][world.get_node("GatheringSites/Wood").save_id] = "1"
		write_snapshot(bad)
		check(not world.load_game(), "Invalid equipment snapshot is rejected")
		check(world.character_state.save_snapshot() == state and world.inventory.save_snapshot() == inventory and
			world.equipment.save_snapshot() == equipment and world.actor.global_position == position and
			monster.save_snapshot() == monster_state and world._resource_snapshot() == resources and
			world.get_node("WorldRegions").save_snapshot(position) == seeds,
			"Invalid equipment load leaves all live state unchanged")
	for version in range(1, 6):
		write_snapshot(saved)
		check(world.load_game(), "Reload v6 before legacy test")
		var legacy := saved.duplicate(true)
		legacy["version"] = version
		legacy.erase("equipment")
		if version < SaveSlot.MASTERY_VERSION:
			legacy["character"].erase("masteries")
		if version < SaveSlot.RESOURCE_VERSION:
			legacy.erase("resources")
		if version < SaveSlot.INVENTORY_VERSION:
			legacy.erase("inventory")
		if version < SaveSlot.MONSTER_VERSION:
			legacy.erase("monsters")
		write_snapshot(legacy)
		check(world.load_game() and world.equipment.save_snapshot().is_empty(), "v%d restores with no equipment" % version)
		if version == 5:
			check(world.character_state.masteries.get_experience(&"woodcutting") == 24 and world.inventory.get_quantity(BLADE) == 1,
				"v5 keeps mastery XP and legacy item quantities")
	write_snapshot(saved)


func check_saved_equipment(world: World) -> void:
	check(world.equipment.get_item_id(WEAPON) == BLADE and world.equipment.get_item_id(DEFENSE) == SHIELD and
		world.inventory.get_quantity(BLADE) == 1 and world.inventory.get_quantity(SHIELD) == 0,
		"F10 restores equipment and inventory without duplication")


func check_gui(world: World) -> void:
	check(DisplayServer.get_name() == "Windows", "Test uses a native visible window")
	if root.mode == Window.MODE_FULLSCREEN:
		key(KEY_ENTER, true)
	world.inventory.add_item(BLADE, 2)
	world.inventory.add_item(SHIELD, 1)
	await frames()
	for resolution: Vector2i in [Vector2i(1920, 1080), Vector2i(640, 360)]:
		root.size = resolution
		var work_area := DisplayServer.screen_get_usable_rect(root.current_screen)
		root.position = work_area.position + (work_area.size - resolution) / 2
		await frames()
		var tabs := open_equipment(world)
		var panel := tabs.get_node("Equipment/EquipmentPanel") as Control
		var items := panel.get_node("%Items") as ItemList
		var categories := panel.get_node("%Categories")
		await click_button(panel, categories.get_child(0))
		await frames()
		select_row(items)
		await click_button(panel, panel.get_node("%Equip"))
		await click_button(panel, categories.get_child(1))
		await frames()
		select_row(items)
		await click_button(panel, panel.get_node("%Equip"))
		await click_button(panel, categories.get_child(0))
		await frames()
		select_row(items)
		var weapon := panel.get_node("%Slots").get_node("Weapon/Row")
		var shield := panel.get_node("%Slots").get_node("DefenseEquipment/Row")
		check(weapon.get_node("Status").text == "검증용 무기" and shield.get_node("Status").text == "검증용 방어장비",
			"Both names render in the mounted card")
		check(panel.get_node("%Equip").disabled and panel.get_node("%Equip").visible, "Selected duplicate cannot take another slot")
		var page := panel.get_parent() as ScrollContainer
		page.scroll_vertical = 0
		await frames()
		await RenderingServer.frame_post_draw
		var screenshot := root.get_texture().get_image()
		var filename := "equipment-%dx%d.png" % [resolution.x, resolution.y]
		check(screenshot.get_size() == resolution and
			screenshot.save_png(OS.get_environment("EQUIPMENT_EVIDENCE").path_join(filename)) == OK, "Screen capture")
		await click_button(panel, weapon.get_node("Unequip"))
		await click_button(panel, shield.get_node("Unequip"))
		check(world.equipment.save_snapshot().is_empty() and world.inventory.get_quantity(BLADE) == 2 and
			world.inventory.get_quantity(SHIELD) == 1, "Both slots can be unequipped at %s" % resolution)
		key(KEY_ESCAPE)
		await frames()


func open_equipment(world: World) -> TabContainer:
	key(KEY_TAB)
	var tabs := world.get_node("HUD/UnifiedCharacterMenu/MainLayout/LeftContent") as TabContainer
	tabs.current_tab = 1
	return tabs


func select_row(items: ItemList) -> void:
	items.select(0)
	items.item_selected.emit(0)


func click_button(panel: Control, button: Button) -> void:
	var page := panel.get_parent() as ScrollContainer
	await frames()
	page.ensure_control_visible(button)
	await frames()
	var point := button.get_global_rect().get_center()
	check(page.get_global_rect().has_point(point), "Button is reachable via the scroll container")
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.position = point
		event.global_position = point
		root.push_input(event, true)
	await frames()


func write_snapshot(snapshot: Dictionary) -> void:
	var file := FileAccess.open(SaveSlot.TEST_PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify(snapshot))
	file.close()


func key(code: Key, alt := false) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = down
		event.alt_pressed = alt
		root.push_input(event, true)


func ticks(count: int) -> void:
	for index in count:
		await physics_frame


func frames() -> void:
	await create_timer(0.05).timeout


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)
