extends SceneTree

const State = preload("res://scripts/character_state.gd")
const Model = preload("res://scripts/mastery/character_masteries.gd")
const Progression = preload("res://scripts/mastery/mastery_progression.gd")
const Registry = preload("res://data/mastery/mastery_registry.gd")
const Definition = preload("res://data/mastery/mastery_definition.gd")
const Category = preload("res://data/mastery/mastery_category.gd")
const MenuScene = preload("res://scenes/unified_character_menu.tscn")
const World = preload("res://scripts/game/game_world.gd")
const Scene = preload("res://scenes/game/game_world.tscn")

var failures := 0


func _initialize() -> void:
	run_checks.call_deferred()


func run_checks() -> void:
	check_model()
	check_ranks()
	await check_large_catalog()
	await check_ui_and_respawn()
	print("Mastery foundation checks finished with %d failure(s)." % failures)
	quit(0 if failures == 0 else 1)


func check_model() -> void:
	var player := State.new()
	var npc := State.new()
	var mastery := player.masteries
	check(mastery.registry == npc.masteries.registry and mastery.registry.search().size() == 6,
		"Actors share six definitions")
	check(mastery.save_snapshot().is_empty(), "No zero-XP state is allocated")
	for definition in mastery.registry.search():
		check(mastery.get_level(definition.mastery_id) == 0 and mastery.get_rank(definition.mastery_id) == Progression.NO_RANK,
			"Fresh entry starts at Lv.0 with no configured rank")
	check(mastery.award_action({&"combat": 23, &"swordsmanship": 11}), "The same action accepts multiple awards")
	check(mastery.get_level(&"combat") == 2 and mastery.get_experience(&"swordsmanship") == 11 and
		npc.masteries.save_snapshot().is_empty() and player.skills.get_owned_skill_ids().is_empty(),
		"Two mastery totals and two actors are independent from each other and skills")
	check(mastery.get_rank(&"combat") == Progression.NO_RANK, "Positive real-play level still has no rank")
	var before := mastery.save_snapshot()
	check(not mastery.award_action({&"combat": 1, &"unknown": 2}) and
		not mastery.award_action({&"combat": -1}) and not mastery.award_action({&"combat": 1.5}) and
		mastery.save_snapshot() == before, "Unknown IDs and invalid awards reject the entire batch")
	check(mastery.award_action({&"cooking": Model.MAX_XP}) and
		not mastery.award_action({&"magic": 1, &"cooking": 1}) and mastery.get_experience(&"magic") == 0,
		"Overflow is rejected without granting any other award in the batch")
	check(mastery.get_level(&"cooking") == 922337203685477580, "Large integer XP retains exact level precision")


func check_ranks() -> void:
	var fast := Category.new()
	fast.category_id = &"fast"
	var slow := Category.new()
	slow.category_id = &"slow"
	for number in range(1, 11):
		fast.rank_levels.append(number)
		slow.rank_levels.append(number * 2)
	var registry := Registry.new()
	registry.xp_per_level = 1
	registry.definitions = [definition(&"fast_test", fast), definition(&"slow_test", slow)]
	var character := State.new()
	character.masteries = Model.new(registry)
	var mastery := character.masteries
	var stats: Dictionary = character.save_snapshot()["stats"]
	var achievements: Array[int] = []
	mastery.advanced.connect(func(id, _before, _new, _old_rank, rank):
		if id == &"fast_test":
			achievements.append(rank))
	for number in range(1, 11):
		mastery.award_action({&"fast_test": 1, &"slow_test": 1})
		check(mastery.get_rank(&"fast_test") == number - 1, "Exact boundary selects rank %s" % Progression.RANK_NAMES[number - 1])
	check(mastery.get_rank(&"slow_test") == 4, "Categories can reach different ranks at the same level")
	check(Progression.rank_at(100, PackedInt64Array([1, 2, 1, 4, 5, 6, 7, 8, 9, 10])) == Progression.NO_RANK,
		"Invalid category thresholds do not display a rank")
	mastery.award_action({&"fast_test": 200})
	check(mastery.get_level(&"fast_test") == 210 and mastery.get_rank(&"fast_test") == 9 and
		achievements == [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 9], "Maximum rank leaves level growth and reward hook available")
	check(stats == character.save_snapshot()["stats"] and character.get_unspent_points() == 0 and character.level == 1,
		"No rank or post-transcendence effects are granted")


func check_large_catalog() -> void:
	var catalog := Registry.new()
	var category := Category.new()
	category.category_id = &"bulk"
	category.rank_levels = PackedInt64Array([1, 2, 3, 4, 5, 6, 7, 8, 9, 10])
	catalog.xp_per_level = 10
	for index in range(12000):
		catalog.definitions.append(definition(StringName("bulk_%d" % index), category))
	var data := Model.new(catalog)
	check(catalog.search("bulk_11999", &"bulk").size() == 1 and data.get_level(&"bulk_11999") == 0 and data.save_snapshot().is_empty(),
		"A 12,000-entry catalog remains searchable with an empty character snapshot")
	var menu := MenuScene.instantiate()
	root.add_child(menu)
	var tabs := menu.get_node("MainLayout/LeftContent") as TabContainer
	tabs.current_tab = 3
	var panel := tabs.get_node("Masteries/MasteryPanel")
	panel.bind_masteries(data)
	var grid := panel.get_node("%Cards") as GridContainer
	var next := panel.get_node("%Next") as Button
	var detail := panel.get_node("%DetailPane") as Control
	var empty_hint := panel.get_node("%EmptyHint") as Label
	var detail_icon := panel.get_node("%DetailIcon") as TextureRect
	check(grid.get_child_count() == 100 and grid.get_child(0).get_meta("mastery_id") == &"bulk_0",
		"Only one page of the 12,000-entry catalog is created")
	check(detail.visible and empty_hint.visible, "The detail area starts with a selection hint")
	(grid.get_child(0) as Button).pressed.emit()
	check(detail.visible and not empty_hint.visible, "Selecting fills the fixed detail area")
	var fallback := grid.get_child(0).get_node("Content/Header/MasteryIcon") as TextureRect
	check(detail_icon.visible and fallback.texture == detail_icon.texture and fallback.texture != null and
		fallback.texture.resource_path.ends_with("/default.svg"), "Unmapped masteries share the default icon in both views")
	next.pressed.emit()
	check(grid.get_child_count() == 100 and grid.get_child(0).get_meta("mastery_id") == &"bulk_100" and detail.visible and empty_hint.visible,
		"Pagination remains bounded and clears a selection that left the page")
	var selected := grid.get_child(0) as Button
	selected.pressed.emit()
	check(data.award_action({&"bulk_100": Model.MAX_XP}), "Award the largest representable total")
	check((panel.get_node("%TotalXP") as Label).text == str(Model.MAX_XP) and
		(panel.get_node("%ProgressXP") as Label).text == "7 / 10 XP" and
		is_equal_approx((panel.get_node("%Progress") as ProgressBar).value, 0.7), "Maximum XP stays exact without overflow")
	check((panel.get_node("%DetailLevel") as Label).text == "Lv.922337203685477580" and
		(panel.get_node("%Rank") as Label).text.contains("초월"), "Real rank remains visible after transcendence")
	await process_frame
	await process_frame
	var scroll := panel.get_node("%CardScroll") as ScrollContainer
	scroll.scroll_vertical = 120
	tabs.current_tab = 0
	tabs.current_tab = 3
	check(scroll.scroll_vertical == 120 and detail.visible and not empty_hint.visible and selected.button_pressed,
		"Switching tabs preserves page, selection, detail and scroll")
	var page_range := (panel.get_node("%Status") as Label).text
	(panel.get_node("%Close") as Button).pressed.emit()
	check(scroll.scroll_vertical == 120 and detail.visible and empty_hint.visible and not selected.button_pressed and
		(panel.get_node("%Status") as Label).text == page_range, "Clearing selection keeps the current page, scroll, and detail area")
	var search := panel.get_node("%Search") as LineEdit
	search.text = "bulk_100"
	search.text_changed.emit(search.text)
	check((panel.get_node("%Previous") as Button).disabled and grid.get_child(0).get_meta("mastery_id") == &"bulk_100",
		"Filtering resets to first page with matching cards")
	search.text = "no match"
	search.text_changed.emit(search.text)
	check(grid.get_child_count() == 0 and detail.visible and empty_hint.visible and next.disabled, "No results clears details and disables paging")
	catalog.xp_per_level = 0
	search.text = "bulk_100"
	search.text_changed.emit(search.text)
	var card := grid.get_child(0) as Button
	card.pressed.emit()
	check(not (panel.get_node("%LevelProgress") as Control).visible and not card.get_node("Content/Progress").visible,
		"Missing requirement hides progress in the card and detail")
	menu.free()


func check_ui_and_respawn() -> void:
	var original_scale := root.content_scale_mode
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1920, 1080)
	var world := Scene.instantiate() as World
	root.add_child(world)
	world.get_node("Monster").set_physics_process(false)
	var menu := world.get_node("HUD/UnifiedCharacterMenu") as Control
	var tabs := menu.get_node("MainLayout/LeftContent") as TabContainer
	var panel := tabs.get_node("Masteries/MasteryPanel") as Control
	var grid := panel.get_node("%Cards") as GridContainer
	var search := panel.get_node("%Search") as LineEdit
	var filter := panel.get_node("%Category") as OptionButton
	var detail := panel.get_node("%DetailPane") as Control
	var empty_hint := panel.get_node("%EmptyHint") as Label
	var title := panel.get_node("%DetailTitle") as Label
	var detail_icon := panel.get_node("%DetailIcon") as TextureRect
	var motion := world.actor.get_node("AttackMotion") as Node3D
	key(KEY_TAB)
	tabs.current_tab = 3
	await process_frame
	await process_frame
	check(panel.is_visible_in_tree() and grid.columns > 4 and grid.get_child_count() == 6 and
		(grid.get_child(0).get_node("Content/Level") as Label).text == "Lv.0", "The FHD grid supports more than four columns and shows actual data")
	var fhd_columns := grid.columns
	var menu_fraction := menu.get_global_rect().size / root.get_visible_rect().size
	check(is_equal_approx(menu_fraction.x, 0.92) and is_equal_approx(menu_fraction.y, 0.90),
		"The FHD Tab menu fills 92 percent of width and 90 percent of height")
	var first := grid.get_child(0) as Button
	check(first.size.x <= 200.0 and is_equal_approx(first.size.y, 79.0), "Cards stay within fixed size limits at FHD")
	var another := grid.get_child(1) as Button
	check(not detail_icon.visible, "Unselected detail shows no mastery icon")
	for item: Button in grid.get_children():
		var id: StringName = item.get_meta("mastery_id")
		var icon := item.get_node("Content/Header/MasteryIcon") as TextureRect
		check(icon.texture != null and icon.texture.resource_path.ends_with("/%s.svg" % id),
			"Registered %s shows its assigned icon" % id)
	click_control(first)
	await process_frame
	var card_scroll := panel.get_node("%CardScroll") as ScrollContainer
	var detail_rect := detail.get_global_rect()
	var divider := panel.get_node("Columns/ColumnDivider") as ColorRect
	check(detail.is_visible_in_tree() and title.text == "벌목" and divider.size.x == 1.0 and
		card_scroll.get_global_rect().end.x <= divider.get_global_rect().position.x and
		detail_rect.position.x >= divider.get_global_rect().end.x and
		absf(detail.size.x / (detail.size.x + card_scroll.size.x) - 0.35) < 0.01,
		"The desktop browser and detail form fixed 65/35 columns with a divider")
	click_control(another)
	await process_frame
	check(detail.is_visible_in_tree() and title.text == "채광" and another.button_pressed and not first.button_pressed,
		"Another card immediately updates the fixed detail panel")
	check(detail_icon.visible and detail_icon.texture == another.get_node("Content/Header/MasteryIcon").texture,
		"The detail header reuses the newly selected card texture")
	click_control(panel.get_node("%Close"))
	await process_frame
	check(detail.is_visible_in_tree() and detail.get_global_rect() == detail_rect and empty_hint.is_visible_in_tree() and
		not another.button_pressed and not detail_icon.visible and grid.get_child_count() == 6,
		"Clear keeps the panel and cards in place and restores the hint")
	filter.select(2)
	filter.item_selected.emit(2)
	check(grid.get_child_count() == 3 and grid.get_child(0).get_meta("mastery_id") == &"combat", "Category filter shows combat entries")
	search.text = "검술"
	search.text_changed.emit(search.text)
	check(grid.get_child_count() == 1 and grid.get_child(0).get_meta("mastery_id") == &"swordsmanship", "Search combines with the category filter")
	var card := grid.get_child(0) as Button
	card.pressed.emit()
	var mastery := world.character_state.masteries
	mastery.award_action({&"swordsmanship": 12})
	check(card.button_pressed and (card.get_node("Content/Level") as Label).text == "Lv.1" and
		is_equal_approx((card.get_node("Content/Progress") as ProgressBar).value, 0.2) and title.text == "검술" and
		(panel.get_node("%DetailCategory") as Label).text == "카테고리 · 전투" and
		(panel.get_node("%TotalXP") as Label).text == "12" and (panel.get_node("%ProgressXP") as Label).text == "2 / 10 XP" and
		not (panel.get_node("%Rank") as Label).visible and (panel.get_node("%Description") as Label).text.contains("검을 사용"),
		"Live XP updates the existing selected card and details without inventing a rank")
	tabs.current_tab = 4
	check(tabs.get_node("Inventory").is_visible_in_tree() and not detail.is_visible_in_tree(), "Inventory has its own tab")
	tabs.current_tab = 3

	root.size = Vector2i(640, 360)
	await process_frame
	await process_frame
	var detail_scroll := panel.get_node("%DetailScroll") as ScrollContainer
	var close := panel.get_node("%Close") as Button
	check(root.get_visible_rect().encloses(menu.get_global_rect()) and grid.columns < fhd_columns and
		panel.get_global_rect().encloses(detail.get_global_rect()) and detail.get_global_rect().encloses(close.get_global_rect()) and
		not card_scroll.get_global_rect().intersects(detail.get_global_rect()) and
		detail_scroll.get_v_scroll_bar().visible and not tabs.get_node("Inventory").is_visible_in_tree(),
		"Compact view uses fewer columns and keeps the close button visible with detail scrolling")
	check(search.text == "검술" and filter.selected == 2 and card.button_pressed and title.text == "검술",
		"Resizing and tab switching preserve the filters, selection, and detail")
	var card_title := card.get_node("Content/Header/Title") as Label
	var card_icon := card.get_node("Content/Header/MasteryIcon") as TextureRect
	var card_progress := card.get_node("Content/Progress") as ProgressBar
	check(card.size.y == 79 and card.get_global_rect().encloses(card_progress.get_global_rect()) and
		not card_title.get_global_rect().intersects(card_icon.get_global_rect()) and
		not card_progress.get_global_rect().intersects(card_icon.get_global_rect()) and
		not title.get_global_rect().intersects(detail_icon.get_global_rect()),
		"Compact icon placement leaves card size, title and progress intact")
	Input.action_press(&"basic_attack")
	mouse(close.get_global_rect().get_center(), true)
	await ticks(10)
	check(not motion.visible and world.gathering.target == null, "A click held over the detail cannot attack or gather")
	mouse(close.get_global_rect().get_center(), false)
	Input.action_release(&"basic_attack")
	check(detail.visible and empty_hint.visible and search.text == "검술" and filter.selected == 2, "Clear keeps search and filter")
	search.grab_focus()
	key(KEY_ESCAPE)
	check(not menu.visible, "Escape closes the entire menu from the focused mastery tab")
	world.player_fighter.take_hit(100, Vector2.RIGHT)
	await ticks(80)
	check(world.player_fighter.is_alive() and world.character_state.masteries == mastery and mastery.get_experience(&"swordsmanship") == 12,
		"Mastery survives player death")
	world.free()
	root.content_scale_mode = original_scale


func click_control(control: Control) -> void:
	var point := control.get_global_rect().get_center()
	mouse(point, true)
	mouse(point, false)


func definition(id: StringName, category: Category) -> Definition:
	var result := Definition.new()
	result.mastery_id = id
	result.display_name = String(id)
	result.category = category
	return result


func key(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		root.push_input(event, true)


func mouse(position: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = position
	event.pressed = pressed
	event.button_index = MOUSE_BUTTON_LEFT
	root.push_input(event, true)


func ticks(count: int) -> void:
	for frame in range(count):
		await physics_frame


func check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		push_error(description)
