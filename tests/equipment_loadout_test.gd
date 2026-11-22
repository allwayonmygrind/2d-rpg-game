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
	if "gui" not in phase and "interactions-gui" not in phase:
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
	elif "interactions" in phase or "interactions-gui" in phase:
		await check_interactions(world, "interactions-gui" in phase)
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
	await click_button(panel, panel.get_node("%Categories/weapon"))
	select_row(items)
	await click_button(panel, panel.get_node("%Equip"))
	check(world.equipment.get_item_id(WEAPON) == BLADE and items.get_item_text(0).ends_with("× 1"),
		"Clicking Equip updates the selected equipment row")
	var weapon := panel.get_node("%Slots").get_node("Weapon/Row")
	check(weapon.get_node("Status").text == "검증용 무기" and panel.get_node("%Equip").disabled,
		"The mounted name appears and an occupied slot refuses new equip")
	await click_button(panel, panel.get_node("%Categories/defense_equipment"))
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
		await click_button(panel, categories.get_node("weapon"))
		await frames()
		select_row(items)
		await click_button(panel, panel.get_node("%Equip"))
		await click_button(panel, categories.get_node("defense_equipment"))
		await frames()
		select_row(items)
		await click_button(panel, panel.get_node("%Equip"))
		await click_button(panel, categories.get_node("weapon"))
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


func check_interactions(world: World, capture: bool) -> void:
	if capture and root.mode == Window.MODE_FULLSCREEN:
		key(KEY_ENTER, true)
	root.size = Vector2i(1920, 1080)
	await frames()
	world.inventory.add_item(BLADE, 2)
	world.inventory.add_item(SHIELD, 1)
	var tabs := open_equipment(world)
	var page := tabs.get_node("Equipment") as ScrollContainer
	var panel := page.get_node("EquipmentPanel") as Control
	var search := panel.get_node("%Search") as LineEdit
	var items := panel.get_node("%Items") as ItemList
	var slots := panel.get_node("%Slots")
	var weapon := slots.get_node("Weapon") as Control
	var shield := slots.get_node("DefenseEquipment") as Control
	var categories := panel.get_node("%Categories")
	var context := panel.get_node("%Context") as Control
	var transfer := panel.get_node("%Transfer") as Button
	var mounted_count := panel.get_node("%MountedCount") as Label
	var weapon_summary := panel.get_node("%WeaponSummary") as Label
	var defense_summary := panel.get_node("%DefenseSummary") as Label
	await frames()
	check(items.item_count == 2, "All filters show real equipment")
	search.text = " 방어 "
	search.text_changed.emit(search.text)
	check(items.item_count == 1 and items.get_item_metadata(0) == SHIELD, "Search matches actual equipment names")
	await click_button(panel, categories.get_node("weapon"))
	check(items.item_count == 0 and panel.get_node("%Empty").visible, "Search and category intersect")
	search.clear()
	search.text_changed.emit("")
	await frames()
	check(items.item_count == 1 and items.get_item_metadata(0) == BLADE, "Clearing search preserves the category")

	click_at(row_point(items, 0), MOUSE_BUTTON_LEFT, true)
	await frames()
	check(world.equipment.get_item_id(WEAPON) == BLADE and world.inventory.get_quantity(BLADE) == 1, "Double-click equips a weapon")
	check(mounted_count.text == "1 / 2" and weapon_summary.text == "검증용 무기" and defense_summary.text == "미장착",
		"Equipping updates the mounted count and only the relevant name")
	click_at(row_point(items, 0), MOUSE_BUTTON_LEFT, true)
	await frames()
	check(world.inventory.get_quantity(BLADE) == 1, "Double-click does not replace the occupied weapon")
	click_at(slot_point(weapon), MOUSE_BUTTON_LEFT, true)
	await frames()
	check(world.inventory.get_quantity(BLADE) == 2 and world.equipment.get_item_id(WEAPON).is_empty(), "Double-click on a slot unequips")
	check(mounted_count.text == "0 / 2" and weapon_summary.text == "미장착", "Unequipping updates the summary")

	await drag(row_point(items, 0), slot_point(shield))
	check(world.inventory.get_quantity(BLADE) == 2 and world.equipment.get_item_id(DEFENSE).is_empty(),
		"Incompatible drop leaves both models unchanged")
	await drag(row_point(items, 0), slot_point(weapon))
	check(world.inventory.get_quantity(BLADE) == 1 and world.equipment.get_item_id(WEAPON) == BLADE,
		"Compatible owned-to-slot drop equips")
	world.inventory.remove_item(BLADE, 1)
	await frames()
	var empty := panel.get_node("%Empty") as Control
	check(empty.visible, "A filtered empty list still accepts returns")
	await drag(slot_point(weapon), empty.get_global_rect().get_center())
	check(world.inventory.get_quantity(BLADE) == 1 and world.equipment.get_item_id(WEAPON).is_empty(),
		"Slot-to-empty-list drop returns the item")

	var context_point := row_point(items, 0)
	click_at(context_point, MOUSE_BUTTON_RIGHT)
	await frames()
	check(context.visible and transfer.text == "장착" and context.position.distance_to(context_point) < 18.0,
		"Right-click opens equip actions next to the pointer")
	key(KEY_ESCAPE)
	await frames()
	check(not context.visible and panel.is_visible_in_tree(), "Esc dismisses the context first")
	click_at(row_point(items, 0), MOUSE_BUTTON_RIGHT)
	await frames()
	click_at(Vector2(12, 12), MOUSE_BUTTON_LEFT)
	await frames()
	check(not context.visible and panel.is_visible_in_tree(), "Outside click dismisses context")
	click_at(row_point(items, 0), MOUSE_BUTTON_RIGHT)
	await frames()
	var dismiss := panel.get_node("%Dismiss") as Button
	click_at(dismiss.get_global_rect().get_center(), MOUSE_BUTTON_LEFT)
	await frames()
	check(not context.visible and world.inventory.get_quantity(BLADE) == 1, "Cancel closes the menu without a transfer")
	click_at(row_point(items, 0), MOUSE_BUTTON_RIGHT)
	await frames()
	world.inventory.add_item(BLADE, 1)
	transfer.pressed.emit()
	check(not context.visible and world.equipment.get_item_id(WEAPON).is_empty(), "Quantity changes invalidate stale equip actions")
	await frames()
	click_at(row_point(items, 0), MOUSE_BUTTON_RIGHT)
	await frames()
	click_at(transfer.get_global_rect().get_center(), MOUSE_BUTTON_LEFT)
	await frames()
	check(world.equipment.get_item_id(WEAPON) == BLADE and world.inventory.get_quantity(BLADE) == 1, "Context action equips")
	click_at(slot_point(weapon), MOUSE_BUTTON_RIGHT)
	await frames()
	var inspect := panel.get_node("%Inspect") as Button
	check(context.visible and transfer.text == "해제", "Right-click on a mounted item opens unequip actions")
	click_at(inspect.get_global_rect().get_center(), MOUSE_BUTTON_LEFT)
	await frames()
	check(panel.get_node("%DetailName").text == "검증용 무기" and not panel.get_node("%Equip").visible,
		"Inspect displays the mounted item")
	page.scroll_vertical = 0
	await frames()
	click_at(slot_point(weapon), MOUSE_BUTTON_RIGHT)
	await frames()
	click_at(transfer.get_global_rect().get_center(), MOUSE_BUTTON_LEFT)
	await frames()
	check(world.equipment.get_item_id(WEAPON).is_empty() and world.inventory.get_quantity(BLADE) == 2, "Context action unequips")

	check(world.equipment.equip(WEAPON, BLADE) and world.equipment.equip(DEFENSE, SHIELD), "Prepare real mounted-state layout fixture")
	check(mounted_count.text == "2 / 2" and defense_summary.text == "검증용 방어장비", "Summary shows both mounted items")
	check(not slots.has_node("AccessoryLeft") and not slots.has_node("AccessoryRight"), "Accessories do not occupy gear slots")
	var equipped := world.equipment.save_snapshot()
	var carried := world.inventory.save_snapshot()
	search.text = "검증용"
	search.text_changed.emit(search.text)
	select_row(items)
	var accessory := panel.get_node("%AccessoryInfo") as Control
	for resolution: Vector2i in [Vector2i(1920, 1080), Vector2i(640, 360), Vector2i(1920, 1080)]:
		root.size = resolution
		await frames()
		if not page.get_global_rect().has_point(slot_point(shield)):
			page.ensure_control_visible(shield)
			await frames()
		click_at(slot_point(shield), MOUSE_BUTTON_RIGHT)
		await frames()
		check(context.visible and transfer.text == "해제", "Mounted defense slot is reachable at %s" % resolution)
		key(KEY_ESCAPE)
		await frames()
		panel._open_context(BLADE, WEAPON, root.get_visible_rect().end - Vector2.ONE)
		check(root.get_visible_rect().encloses(context.get_global_rect()), "Context stays inside viewport at %s" % resolution)
		panel.close_context_menu()
		page.scroll_vertical = 0
		await frames()
		if capture:
			await capture_page("gear", resolution)
		await click_button(panel, panel.get_node("%AccessoryPage"))
		check(accessory.is_visible_in_tree() and not slots.is_visible_in_tree(), "Accessory page has its own inactive area")
		check(search.text == "검증용" and categories.get_node("weapon").button_pressed and items.is_selected(0) and
			panel.get_node("%DetailName").text == "검증용 무기" and page.scroll_vertical == 0,
			"The owned filter, search, selection and scroll stay unchanged")
		if capture:
			await capture_page("accessories", resolution)
		await click_button(panel, panel.get_node("%GearPage"))
		check(slots.is_visible_in_tree() and not accessory.is_visible_in_tree() and mounted_count.text == "2 / 2" and
			world.equipment.save_snapshot() == equipped and world.inventory.save_snapshot() == carried and items.is_selected(0),
			"Switching back shows the same gear, balance and owned selection")
		if capture and resolution.x == 640:
			page.ensure_control_visible(defense_summary)
			await frames()
			check(page.get_global_rect().has_point(defense_summary.get_global_rect().get_center()),
				"The equipped summary is reachable on a compact screen")
			await capture_page("summary", resolution)
			page.scroll_vertical = 0
		print("Interaction layout verified at ", resolution)


func capture_page(name: String, resolution: Vector2i) -> void:
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var filename := "equipment-%s-%dx%d.png" % [name, resolution.x, resolution.y]
	var path := OS.get_environment("EQUIPMENT_EVIDENCE").path_join(filename)
	check(image.get_size() == resolution and image.save_png(path) == OK, "Capture at %s" % resolution)


func row_point(list: ItemList, index: int) -> Vector2:
	return list.get_global_transform() * list.get_item_rect(index).get_center()


func slot_point(slot: Control) -> Vector2:
	# 슬롯의 머리 부분을 눌러 안쪽 해제 버튼의 클릭 영역을 피한다.
	return slot.get_global_transform() * Vector2(slot.size.x / 2.0, 10.0)


func click_at(point: Vector2, button: MouseButton, double := false) -> void:
	mouse_motion(point)
	mouse_button(point, button, true, double)
	mouse_button(point, button, false)


func drag(from: Vector2, to: Vector2) -> void:
	mouse_motion(from)
	mouse_button(from, MOUSE_BUTTON_LEFT, true)
	mouse_motion(from + Vector2(15, 0), from, MOUSE_BUTTON_MASK_LEFT)
	await frames()
	check(root.gui_is_dragging(), "The viewport starts a native Control drag")
	mouse_motion(to, from + Vector2(15, 0), MOUSE_BUTTON_MASK_LEFT)
	await frames()
	mouse_button(to, MOUSE_BUTTON_LEFT, false)
	await frames()
	check(not root.gui_is_dragging(), "Drop ends the native drag")


func mouse_motion(point: Vector2, previous := Vector2.ZERO, mask := 0) -> void:
	var event := InputEventMouseMotion.new()
	event.position = point
	event.global_position = point
	event.relative = point - previous
	event.button_mask = mask
	root.push_input(event, true)


func mouse_button(point: Vector2, button: MouseButton, down: bool, double := false) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = down
	event.double_click = double
	event.position = point
	event.global_position = point
	root.push_input(event, true)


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
