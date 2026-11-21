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
	var list := panel.get_node("Content/Rows") as ItemList
	var next := panel.get_node("Content/Paging/Next") as Button
	check(list.item_count == 100 and list.get_item_metadata(0) == &"bulk_0", "Only one page of UI entries is populated")
	next.pressed.emit()
	check(list.item_count == 100 and list.get_item_metadata(0) == &"bulk_100", "Pagination remains bounded")
	await process_frame
	await process_frame
	var scrollbar := list.get_v_scroll_bar()
	scrollbar.value = 120
	tabs.current_tab = 0
	tabs.current_tab = 3
	check(scrollbar.visible and is_equal_approx(scrollbar.value, 120.0) and list.get_item_metadata(0) == &"bulk_100",
		"Switching left tabs keeps the mastery page and its list scroll position")
	menu.free()


func check_ui_and_respawn() -> void:
	root.size = Vector2i(1152, 648)
	var world := Scene.instantiate() as World
	root.add_child(world)
	world.get_node("Monster").set_physics_process(false)
	var menu := world.get_node("HUD/UnifiedCharacterMenu") as Control
	var tabs := menu.get_node("MainLayout/LeftContent") as TabContainer
	var panel := tabs.get_node("Masteries/MasteryPanel") as Control
	var list := panel.get_node("Content/Rows") as ItemList
	var search := panel.get_node("Content/Search") as LineEdit
	var filter := panel.get_node("Content/Category") as OptionButton
	var detail := panel.get_node("Content/Details") as Label
	var motion := world.actor.get_node("AttackMotion") as Node3D
	key(KEY_TAB)
	tabs.current_tab = 3
	await process_frame
	check(panel.is_visible_in_tree() and list.item_count == 6 and list.get_item_text(0).contains("Lv.0") and
		list.get_item_text(0).contains("경지 미도달"), "Mastery tab shows all entries, including unpracticed ones")
	filter.select(2)
	filter.item_selected.emit(2)
	check(list.item_count == 3 and list.get_item_metadata(0) == &"combat", "Category filter shows combat entries")
	search.text = "검술"
	search.text_changed.emit(search.text)
	check(list.item_count == 1 and list.get_item_metadata(0) == &"swordsmanship", "Name search combines with the category filter")
	list.select(0)
	list.item_selected.emit(0)
	var mastery := world.character_state.masteries
	mastery.award_action({&"swordsmanship": 12})
	check(list.get_item_text(0).contains("Lv.1") and list.get_item_text(0).contains("12 XP") and detail.text.contains("검을 사용"),
		"An open row and its description stay in sync with XP")
	tabs.current_tab = 0
	tabs.current_tab = 3
	check(search.text == "검술" and filter.selected == 2 and list.is_selected(0) and list.item_count == 1,
		"Switching pages preserves the mastery query, filter and row selection")

	await process_frame
	Input.action_press(&"basic_attack")
	mouse(panel.get_global_rect().get_center(), true)
	await ticks(10)
	check(not motion.visible, "Clicking or holding attack over the mastery panel cannot attack")
	mouse(panel.get_global_rect().get_center(), false)
	Input.action_release(&"basic_attack")
	search.grab_focus()
	key(KEY_ESCAPE)
	check(not menu.visible, "Escape closes the entire menu from the focused mastery tab")
	world.player_fighter.take_hit(100, Vector2.RIGHT)
	await ticks(80)
	check(world.player_fighter.is_alive() and world.character_state.masteries == mastery and mastery.get_experience(&"swordsmanship") == 12,
		"Mastery survives player death")
	world.free()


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
