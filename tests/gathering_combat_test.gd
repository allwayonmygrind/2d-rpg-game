extends SceneTree

const Scene = preload("res://scenes/game/game_world.tscn")
const World = preload("res://scripts/game/game_world.gd")
const Site = preload("res://scripts/gathering/gathering_resource.gd")
const Settings = preload("res://scripts/gathering/gathering_settings.gd")
const Monster = preload("res://scripts/experiments/hybrid_monster.gd")
const Inventory = preload("res://scripts/inventory/inventory.gd")
const Slot = preload("res://scripts/save/save_slot.gd")
const Profile = preload("res://data/gathering/gathering_profile.gd")
const MeleeEffect = preload("res://data/skills/melee_skill_effect.gd")
const ARENA := Vector3(0, 0.02, 4.4)

class CombatTestSlot extends Slot:
	const COMBAT_TEST_PATH := "user://gathering_combat_test.json"

	func _init() -> void:
		_path = COMBAT_TEST_PATH

var failures := 0


func _initialize() -> void:
	run_checks.call_deferred()


func run_checks() -> void:
	root.size = Vector2i(1152, 648)
	await check_targeting()
	await check_payout_and_save()
	print("Gathering combat checks finished with %d failure(s)." % failures)
	quit(0 if failures == 0 else 1)


func make_world() -> World:
	var world := Scene.instantiate() as World
	world.gathering_settings.mode = Settings.Mode.TOGGLE
	world.save_slot = CombatTestSlot.new()
	root.add_child(world)
	var monster := world.get_node("Monster") as Monster
	monster.set_physics_process(false)
	monster.global_position = Vector3(7.0, 0, 5.4)
	world.actor.global_position = ARENA
	return world


func check_targeting() -> void:
	var world := make_world()
	var wood := world.get_node("GatheringSites/Wood") as Site
	var ore := world.get_node("GatheringSites/Stone") as Site
	wood.global_position = ARENA + Vector3.RIGHT * 2.65
	ore.global_position = ARENA + Vector3.LEFT * 1.5
	await ticks(5)
	aim(world, wood.global_position)
	tap(KEY_Q)
	await ticks(12)
	check(wood.remaining == 10 and world.inventory.get_item_ids().is_empty(), "Unlearned Q cannot harvest")
	click(world.camera.unproject_position(wood.global_position + World.HIT_HEIGHT))
	await ticks(24)
	check(wood.remaining == 10, "Basic attack misses a resource outside basic reach")
	click(world.camera.unproject_position(ARENA + Vector3.FORWARD * 3.0 + World.HIT_HEIGHT))
	await ticks(24)
	check(ore.remaining == 7, "Basic attack misses a close resource outside its arc")

	learn_slash(world)
	aim(world, wood.global_position)
	tap(KEY_Q)
	await ticks(12)
	check(wood.remaining == 5 and ore.remaining == 7, "Q reaches farther than basic and excludes targets outside its arc")
	await ticks(44)
	wood.global_position = ARENA + Vector3.RIGHT * 3.4
	await ticks(3)
	aim(world, wood.global_position)
	tap(KEY_Q)
	await ticks(12)
	check(wood.remaining == 5, "Q cannot harvest beyond its range")

	world.actor.global_position = Vector3(1.25, 0.02, 1.2)
	ore.global_position = Vector3(1.25, 0, -0.9)
	await ticks(4)
	click(world.camera.unproject_position(ore.global_position + World.HIT_HEIGHT))
	await ticks(44)
	check(ore.remaining == 7 and world.inventory.get_quantity(&"test_stone") == 0, "World wall blocks a basic hit")
	aim(world, ore.global_position)
	tap(KEY_Q)
	await ticks(12)
	check(ore.remaining == 7 and world.inventory.get_quantity(&"test_stone") == 0, "World wall blocks a skill hit")
	await ticks(48)

	wood.global_position = world.actor.global_position
	tap(KEY_TAB)
	var tabs := world.get_node("HUD/UnifiedCharacterMenu/MainLayout/LeftContent") as TabContainer
	tabs.current_tab = 4
	await process_frame
	await process_frame
	var panel := tabs.get_node("Inventory/Content/InventoryPanel") as Control
	click(panel.get_global_rect().get_center())
	await ticks(12)
	check(wood.remaining == 5, "An inventory click never impacts a nearby resource")
	tap(KEY_TAB)
	wood.global_position = world.actor.global_position + Vector3.RIGHT * 1.2
	var effect := World.TRAINING_SLASH.effects[0] as MeleeEffect
	var original_profile := effect.gathering_profile
	effect.gathering_profile = Profile.new(3, 0, 4)
	await ticks(3)
	aim(world, wood.global_position)
	tap(KEY_Q)
	await ticks(13)
	check(wood.remaining == 2 and world.inventory.get_quantity(&"test_wood") == 4,
		"A skill-specific profile can exceed the ordinary efficiency")
	effect.gathering_profile = original_profile
	world.free()


func check_payout_and_save() -> void:
	var world := make_world()
	var wood := world.get_node("GatheringSites/Wood") as Site
	var ore := world.get_node("GatheringSites/Stone") as Site
	var monster := world.get_node("Monster") as Monster
	var skill := World.TRAINING_SLASH
	var skills := world.character_state.skills
	var masteries := world.character_state.masteries
	var preview_log: Array[int] = []
	world.gathering.gathered.connect(func(_item, _quantity, preview_xp): preview_log.append(preview_xp))
	wood.global_position = ARENA + Vector3.RIGHT * 1.2
	ore.global_position = ARENA + Vector3.LEFT * 1.2
	await ticks(4)
	tap(KEY_E)
	await ticks(51)
	tap(KEY_E)
	await ticks(3)
	check(world.inventory.get_quantity(&"test_wood") == 2 and wood.remaining == 8 and preview_log == [3],
		"E still grants the full amount with no loss")
	check(not skills.has_skill(skill.skill_id) and masteries.get_experience(&"woodcutting") == 6 and
		masteries.get_experience(&"mining") == 0, "E grows the associated mastery before any skill is learned")

	wood.action_interval = 0.2
	tap(KEY_E)
	await ticks(11)
	check(world.gathering.target == wood and wood.remaining == 8, "An E action is pending just before the attack")
	var wood_point := world.camera.unproject_position(wood.global_position + World.HIT_HEIGHT)
	click(wood_point)
	await ticks(4)
	check(world.gathering.target == null and wood.remaining == 8, "Attack input cancels E before either payout")
	await ticks(7)
	check(wood.remaining == 6 and world.inventory.get_quantity(&"test_wood") == 3 and preview_log == [3, 2],
		"Basic impact grants one wood and loses one exactly once")
	var pickup_message := world.get_node_or_null("HUD/LeftFooter/PickupMessages/test_wood") as Label
	check(pickup_message != null and pickup_message.text == "나무 +3", "HUD accumulates delivered units without including losses")
	click(wood_point)
	await ticks(25)
	check(wood.remaining == 6, "Click inside basic cooldown does not pay again")

	click(world.camera.unproject_position(ore.global_position + World.HIT_HEIGHT))
	await ticks(25)
	check(ore.remaining == 5 and world.inventory.get_quantity(&"test_stone") == 1, "Basic attack also harvests ore")
	check(masteries.get_experience(&"woodcutting") == 10 and masteries.get_experience(&"mining") == 4,
		"Basic harvesting awards four XP to each associated mastery once")
	learn_slash(world)
	ore.global_position = ARENA + Vector3(1.5, 0, 0.65)
	monster.global_position = ARENA + Vector3.RIGHT * 2.0
	await ticks(3)
	aim(world, wood.global_position)
	tap(KEY_Q)
	await ticks(4)
	check(wood.remaining == 6 and ore.remaining == 5 and monster.fighter.health == 300, "Q windup neither harms nor harvests")
	await ticks(7)
	check(wood.remaining == 1 and ore.remaining == 0 and world.inventory.get_quantity(&"test_wood") == 4 and
		world.inventory.get_quantity(&"test_stone") == 2 and preview_log == [3, 2, 2, 1, 1],
		"A single Q grants one per site and loses four per site")
	check(monster.fighter.health == 300 - skill.effects[0].damage and skills.get_skill_experience(skill.skill_id) == 5 and
		skills.get_field_experience(skill.field) == 5, "Simultaneous monster and resource hits give existing Q XP only once")
	check(masteries.get_experience(&"woodcutting") == 12 and masteries.get_experience(&"mining") == 6 and
		masteries.get_experience(&"combat") == 3 and masteries.get_experience(&"swordsmanship") == 2,
		"One Q grants mastery per successful harvest and one combat-and-sword award for actual monster damage")
	tap(KEY_Q)
	await ticks(48)
	check(wood.remaining == 1 and skills.get_skill_experience(skill.skill_id) == 5, "Q cooldown prevents duplicate grants and XP")

	# 왕복 저장으로 공격·스킬 손실과 인벤토리 보상이 함께 복원되는지 확인한다.
	tap(KEY_F9)
	await ticks(3)
	var snapshot := world.save_slot.read_snapshot()
	check(snapshot.get("version") == Slot.VERSION and snapshot.get("resources") == {wood.save_id: "1", ore.save_id: "0"},
		"F9 records the actual remaining amounts after both attacks")
	monster.global_position = Vector3(7.0, 0, 5.4)
	aim(world, wood.global_position)
	tap(KEY_Q)
	await ticks(13)
	check(wood.remaining == 0 and ore.remaining == 0 and world.inventory.get_quantity(&"test_wood") == 5 and
		world.inventory.get_quantity(&"test_stone") == 2 and skills.get_skill_experience(skill.skill_id) == 6,
		"Last unit is granted, exhausted ore pays nothing, and resource-only Q has the original practice XP")
	check(masteries.get_experience(&"woodcutting") == 14 and masteries.get_experience(&"combat") == 3 and
		skills.get_field_experience(skill.field) == 6, "An oak-only swing never adds combat mastery or double-counts skill category XP")
	check(world.character_state.current_experience == 0, "Preview gathering XP does not modify character growth")
	tap(KEY_F10)
	await ticks(4)
	check(wood.remaining == 1 and ore.remaining == 0 and world.inventory.get_quantity(&"test_wood") == 4 and
		world.inventory.get_quantity(&"test_stone") == 2 and skills.get_skill_experience(skill.skill_id) == 5,
		"F10 restores remaining resources, inventory, and the original skill XP")
	check(world.character_state.masteries == masteries and masteries.get_experience(&"woodcutting") == 12,
		"F10 restores the original mastery state in the existing model")

	world.inventory.add_item(&"test_wood", Inventory.MAX_QUANTITY - 4)
	click(world.camera.unproject_position(wood.global_position + World.HIT_HEIGHT))
	await ticks(12)
	check(wood.remaining == 1 and preview_log.size() == 6, "Failed inventory grant applies neither loss nor preview XP")
	check(masteries.get_experience(&"woodcutting") == 12, "Failed inventory grant cannot award mastery XP")
	for suffix in ["", ".tmp", ".bak"]:
		var path: String = CombatTestSlot.COMBAT_TEST_PATH + suffix
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	world.free()


func learn_slash(world: World) -> void:
	var skill := World.TRAINING_SLASH
	world.character_state.skills.add_learning_progress(skill, skill.required_learning_progress)
	world.character_state.skills.try_acquire(skill)


func aim(world: World, position: Vector3) -> void:
	var event := InputEventMouseMotion.new()
	event.position = world.camera.unproject_position(position + World.HIT_HEIGHT)
	root.push_input(event, true)


func click(position: Vector2) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = position
		event.pressed = pressed
		root.push_input(event, true)


func tap(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.pressed = pressed
		root.push_input(event, true)


func ticks(count: int) -> void:
	for frame in range(count):
		await physics_frame


func check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		push_error(description)
