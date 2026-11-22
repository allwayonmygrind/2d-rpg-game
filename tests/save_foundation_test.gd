extends SceneTree
## 한 테스트 슬롯을 세 개의 독립 Godot 프로세스에서 순서대로 실행한다.
## -- write-partial / -- restore-partial / -- restore-full

const Scene = preload("res://scenes/game/game_world.tscn")
const World = preload("res://scripts/game/game_world.gd")
const State = preload("res://scripts/character_state.gd")
const Slot = preload("res://scripts/save/save_slot.gd")
const Regions = preload("res://scripts/world/world_regions.gd")
const Layout = preload("res://scripts/world/region_layout.gd")
const Monster = preload("res://scripts/experiments/hybrid_monster.gd")
const Site = preload("res://scripts/gathering/gathering_resource.gd")
const Settings = preload("res://scripts/gathering/gathering_settings.gd")

const BIG_XP := 9007199254740993
const FIXED_POSITION := Vector3(-1.5, 0, 4.2)
const GENERATED_POSITION := Vector3(19.5, 0, 3.8)
const WORLD_SEED := 912345
const REGION_SEED := 48401
const MONSTER_POSITION := Vector3(1.25, 0, 2.0)
const MONSTER_FACING := Vector2.LEFT
const MONSTER_HP := 237

var failures := 0


func _initialize() -> void:
	run_checks.call_deferred()


func run_checks() -> void:
	var world := Scene.instantiate() as World
	world.save_slot = Slot.new(true)
	world.gathering_settings.mode = Settings.Mode.TOGGLE
	root.add_child(world)
	world.get_node("Monster").set_physics_process(false)
	var phases := OS.get_cmdline_user_args()
	var phase := phases[0] if phases.size() == 1 else ""
	await ticks(6)
	match phase:
		"write-partial":
			await write_partial(world)
		"restore-partial":
			await restore_partial(world)
		"restore-full":
			await restore_full(world)
		_:
			check(false, "Specify write-partial, restore-partial or restore-full")
	print("Save foundation %s finished with %d failure(s)." % [phase, failures])
	quit(0 if failures == 0 else 1)


func write_partial(world: World) -> void:
	for suffix: String in ["", ".tmp", ".bak"]:
		var path := Slot.TEST_PATH + suffix
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	var state := world.character_state
	var fixture := state.save_snapshot()
	fixture.stats.base["STR"] = "8"
	check(state.restore_snapshot(fixture, {}), "Base stat fixture is valid")
	state.level = 6
	state.current_experience = BIG_XP
	check(state.masteries.award_action({&"woodcutting": BIG_XP}), "Large mastery XP can be saved")
	state.grant_stat_points(9)
	state.invest_stat_points(&"STR", 2)
	state.set_stat_adjustment(&"STR", State.Source.TRAINING, 4)
	state.set_stat_adjustment(&"STR", State.Source.PERMANENT_REWARD, -1)
	state.set_stat_adjustment(&"STR", State.Source.TEMPORARY_MODIFIER, 99)
	world.actor.global_position = FIXED_POSITION
	await ticks(3)
	check(not world.load_game() and world.save_slot.error_message.contains("없습니다"), "Missing save is handled")
	check(state.level == 6 and state.current_experience == BIG_XP, "Missing save preserves live data")

	world.actor.global_position = world.get_node("TrainingStation").global_position + Vector3.RIGHT
	await ticks(3)
	key(KEY_E)
	await ticks(3)
	key(KEY_E)
	await ticks(3)
	check(state.skills.get_learning_progress(World.TRAINING_SLASH.skill_id) == 2, "Character is 2/3 learned")
	world.actor.global_position = FIXED_POSITION
	await ticks(3)
	var monster := world.get_node("Monster") as Monster
	monster.global_position = MONSTER_POSITION
	monster.fighter.facing = MONSTER_FACING
	monster.fighter.take_hit(monster.fighter.max_health - MONSTER_HP, Vector2.RIGHT)
	world.inventory.add_item(&"test_wood", BIG_XP)
	world.inventory.add_item(&"test_stone", 4)
	var wood := world.get_node("GatheringSites/Wood") as Site
	var ore := world.get_node("GatheringSites/Stone") as Site
	wood.restore_remaining(6)
	ore.restore_remaining(0)
	key(KEY_TAB)
	var tabs := world.get_node("HUD/UnifiedCharacterMenu/MainLayout/LeftContent") as TabContainer
	tabs.current_tab = 3
	(tabs.get_node("Masteries/MasteryPanel").get_node("%Search") as LineEdit).grab_focus()
	key(KEY_F9)
	await ticks(3)
	var saved := world.save_slot.read_snapshot()
	check(saved.get("version") == Slot.VERSION, "F9 creates a versioned test save")
	check(saved.get("inventory") == {"test_wood": str(BIG_XP), "test_stone": "4"}, "F9 writes exact inventory quantities")
	check(saved.get("resources") == {wood.save_id: "6", ore.save_id: "0"}, "F9 writes partial and exhausted sites")
	check(saved.get("monsters", {}).get(monster.save_id, {}).get("hp") == MONSTER_HP, "F9 records the injured monster under its stable ID")
	check((world.get_node("HUD/LeftFooter/SaveStatus") as Label).text.contains("저장 완료"), "HUD confirms save")
	check(saved.get("character", {}).get("experience") == str(BIG_XP), "64-bit XP is preserved as decimal")
	check(saved.get("character", {}).get("masteries") == {"woodcutting": str(BIG_XP)}, "F9 saves mastery XP as a sparse decimal map")
	check(not saved.get("character", {}).get("stats", {}).has("temporary"), "Temporary modifiers are excluded")

	var original := FileAccess.get_file_as_string(Slot.TEST_PATH)
	check(not world.save_slot.save_snapshot(state.save_snapshot(), {}, {}, {}, {"too_large": "x".repeat(Slot.MAX_BYTES)}) and
		world.save_slot.error_message.contains("너무 큽니다") and FileAccess.get_file_as_string(Slot.TEST_PATH) == original,
		"An oversized write leaves the original save intact")
	var blocked_path := Slot.TEST_PATH + ".tmp"
	check(DirAccess.make_dir_absolute(blocked_path) == OK, "Test blocks the temporary file path")
	check(not world.save_game() and FileAccess.get_file_as_string(Slot.TEST_PATH) == original, "Write failure keeps old save bytes")
	DirAccess.remove_absolute(blocked_path)


func restore_partial(world: World) -> void:
	var state := world.character_state
	var skills := state.skills
	var monster := world.get_node("Monster") as Monster
	var wood := world.get_node("GatheringSites/Wood") as Site
	var ore := world.get_node("GatheringSites/Stone") as Site
	check(state.level == 1 and skills.get_learning_progress(World.TRAINING_SLASH.skill_id) == 0, "Fresh process starts with a fresh state")
	check(world.inventory.get_item_ids().is_empty(), "Inventory starts empty in a fresh process")
	check(monster.fighter.health == monster.fighter.max_health, "Fresh process starts with a healthy monster")
	key(KEY_TAB)
	var tabs := world.get_node("HUD/UnifiedCharacterMenu/MainLayout/LeftContent") as TabContainer
	tabs.current_tab = 3
	var mastery_panel := tabs.get_node("Masteries/MasteryPanel")
	var mastery_card := mastery_panel.get_node("%Cards").get_child(0) as Button
	mastery_card.pressed.emit()
	(mastery_panel.get_node("%Search") as LineEdit).grab_focus()
	key(KEY_F10)
	await ticks(3)
	check(mastery_card.button_pressed and (mastery_panel.get_node("%TotalXP") as Label).text == str(BIG_XP) and
		(mastery_panel.get_node("%ProgressXP") as Label).text == "3 / 10 XP", "Restored XP refreshes the already-selected mastery detail")
	tabs.current_tab = 0
	check(world.character_state == state and state.skills == skills, "Bound state objects are reused")
	check(state.masteries.get_experience(&"woodcutting") == BIG_XP, "V5 mastery XP restores exactly in another process")
	check(world.inventory.get_quantity(&"test_wood") == BIG_XP and world.inventory.get_quantity(&"test_stone") == 4, "V4 restores exact item quantities in a new process")
	check(wood.remaining == 6 and ore.remaining == 0, "Restart restores resources without replenishing them")
	check(world.actor.global_position.distance_to(FIXED_POSITION) < 0.02, "Load restores fixed-region position")
	check(monster.global_position.is_equal_approx(MONSTER_POSITION) and monster.fighter.health == MONSTER_HP and monster.fighter.facing == MONSTER_FACING, "Restart restores live monster position, HP and facing")
	key(KEY_TAB)
	# The old monster position overlaps the saved player position and will be replaced.
	monster.global_position = FIXED_POSITION
	monster.fighter.take_hit(7, Vector2.RIGHT)
	world.actor.global_position = wood.global_position + Vector3.BACK * 0.5
	await ticks(3)
	key(KEY_E)
	await ticks(3)
	check(world.gathering.target == wood, "A timed gathering action is active before F10")
	wood.restore_remaining(2)
	key(KEY_F10)
	await ticks(3)
	check(monster.global_position.is_equal_approx(MONSTER_POSITION) and monster.fighter.health == MONSTER_HP, "Repeated F10 restores both bodies using their saved positions")
	check(wood.remaining == 6 and world.gathering.target == null and world.inventory.get_quantity(&"test_wood") == BIG_XP, "F10 restores resources and cancels the unfinished action")
	check(state.level == 6 and state.current_experience == BIG_XP and state.get_unspent_points() == 7, "Level, exact XP and unspent points restored")
	check(state.get_stat_value(&"STR", State.Source.BASE) == 8 and state.get_stat_value(&"STR", State.Source.LEVEL_INVESTMENT) == 2 and state.get_stat_value(&"STR", State.Source.TRAINING) == 4 and state.get_stat_value(&"STR", State.Source.PERMANENT_REWARD) == -1, "All permanent sources restored separately")
	check(state.get_stat_value(&"STR", State.Source.TEMPORARY_MODIFIER) == 0 and state.get_total_stat(&"STR") == 13, "Temporary modifiers do not restore")
	var id := World.TRAINING_SLASH.skill_id
	check(skills.get_learning_progress(id) == 2 and not skills.has_skill(id), "Partial learning restored without unlocking")
	var skill_hud := world.get_node("HUD/GameplayHUD/StatusStack/Missions/Entry/SkillStatus") as Label
	check(skill_hud.text.contains("2 / 3"), "Learning HUD refreshes")
	var player_hud := world.get_node("HUD/GameplayHUD/StatusStack/PlayerState")
	check((player_hud.get_node("Level") as Label).text == "레벨 6", "Gameplay HUD restores the saved level")
	var health_bar := player_hud.get_node("HealthRow/HealthBar") as ProgressBar
	check(health_bar.value == world.player_fighter.health and health_bar.max_value == world.player_fighter.max_health,
		"Gameplay health bar matches restored live HP")
	await process_frame
	await process_frame
	check((tabs.get_node("Character/CharacterPanel").get_node("%LevelValue") as Label).text == "6", "Character tab refreshes after load")

	world.actor.global_position = world.get_node("TrainingStation").global_position + Vector3.RIGHT
	await ticks(3)
	key(KEY_E)
	await ticks(3)
	check(skills.has_skill(id) and skills.record_skill_experience(id, 42), "Training resumes and awards existing skill")
	var world_data: Dictionary = world.save_slot.read_snapshot()["world"]
	world_data["seed"] = str(WORLD_SEED)
	world_data["region_seeds"]["test_generated"] = str(REGION_SEED)
	world_data["player_region"] = "test_generated"
	world_data["position"] = [GENERATED_POSITION.x, GENERATED_POSITION.y, GENERATED_POSITION.z]
	var monsters: Dictionary = world.save_slot.read_snapshot()["monsters"]
	var resources: Dictionary = world.save_slot.read_snapshot()["resources"]
	check(world.save_slot.save_snapshot(state.save_snapshot(), world_data, monsters, world.inventory.save_snapshot(), resources), "Write generated-region fixture")
	check(world.load_game() and world.actor.global_position.is_equal_approx(GENERATED_POSITION), "Load changes layout and restores generated position")
	monster.fighter.take_hit(monster.fighter.max_health, Vector2.RIGHT)
	check(world.save_game(), "Save current generated world")
	check(DirAccess.rename_absolute(Slot.TEST_PATH, Slot.TEST_PATH + ".bak") == OK, "Simulate interruption after preserving the old save")


func restore_full(world: World) -> void:
	var state := world.character_state
	var skills := state.skills
	var regions := world.get_node("WorldRegions") as Regions
	var id := World.TRAINING_SLASH.skill_id
	var skill := World.TRAINING_SLASH
	var monster := world.get_node("Monster") as Monster
	var collision := monster.get_node("Collision") as CollisionShape3D
	var warning := monster.get_node("AttackWarning") as MeshInstance3D
	var home := monster.global_position
	check(not skills.has_skill(id) and regions.generated_region.seed != REGION_SEED, "New process builds default world first")
	key(KEY_TAB)
	var tabs := world.get_node("HUD/UnifiedCharacterMenu/MainLayout/LeftContent") as TabContainer
	tabs.current_tab = 2
	key(KEY_F10)
	await ticks(3)
	check(skills.has_skill(id) and skills.get_skill_definition(id) == skill, "Owned skill restores by ID from the shared definition")
	check(skills.get_learning_progress(id) == 3 and skills.get_skill_experience(id) == 42, "Learning and skill XP survive restart")
	check(skills.get_field_experience(skill.field) == 42 and skills.get_subfield_experience(skill.field, skill.subfield) == 42 and skills.get_function_experience(skill.functions[0]) == 42, "All category XP restored")
	check(regions.world_seed == WORLD_SEED and regions.generated_region.seed == REGION_SEED, "World and region seeds restore independently")
	check(regions.active_region == regions.generated_region and world.actor.global_position.distance_to(GENERATED_POSITION) < 0.02, "Backup recovery restores saved region and coordinates")
	check(monster.state == Monster.State.DEFEATED and monster.fighter.health == 0 and monster.global_position.is_equal_approx(MONSTER_POSITION), "Restart restores dead monster without reviving it")
	check(not monster.visible and collision.disabled and not warning.visible, "Dead monster has no sprite, collision or warning")
	check(world.inventory.get_quantity(&"test_wood") == BIG_XP and world.inventory.get_quantity(&"test_stone") == 4, "Backup recovery restores saved inventory")
	check((world.get_node("HUD/RegionStatus") as Label).text.contains(str(REGION_SEED)), "Region HUD reflects the restored seed")
	check((tabs.get_node("Skills/SkillPanel").get_node("%SkillList") as ItemList).item_count == 1, "Skill tab refreshes")
	check(world.camera.global_position.distance_to(world.actor.global_position + Vector3.UP * 0.55) < 24.01, "Camera stays with restored actor")
	key(KEY_TAB)

	var terrain := regions.get_node("GeneratedTerrain")
	var half_width := regions.connection_width * 0.5
	var expected := Layout.generate(regions.generated_region, regions.connection_z - half_width, regions.connection_z + half_width)
	check(terrain.obstacle_bodies.size() == expected.size(), "Seed recreates obstacle count")
	for index in range(expected.size()):
		check(terrain.obstacle_bodies[index].global_position.is_equal_approx(expected[index]), "Seed recreates obstacle transform")
	key(KEY_Q)
	await ticks(11)
	check(skills.get_skill_experience(id) == 43, "Loaded skill can be used normally")

	var valid := world.save_slot.read_snapshot()
	test_mastery_restore_rules(world, monster, regions, valid)
	test_resource_restore_rules(world, monster, regions, valid)
	test_inventory_restore_rules(world, monster, regions, valid)
	await test_monster_restore_rules(world, monster, valid, home)
	var previous := state.save_snapshot()
	var current_position := world.actor.global_position
	write_raw("{broken")
	check(not world.load_game(), "Malformed JSON is refused")
	var rejected := valid.duplicate(true)
	rejected["version"] = 99
	write_raw(JSON.stringify(rejected))
	check(not world.load_game() and world.save_slot.error_message.contains("버전"), "Unknown version is refused explicitly")
	rejected = valid.duplicate(true)
	rejected["world"]["player_region"] = "unknown"
	rejected["character"]["level"] = "99"
	write_raw(JSON.stringify(rejected))
	check(not world.load_game(), "Unknown region is refused")
	rejected = valid.duplicate(true)
	rejected["world"]["position"] = [expected[0].x, 0, expected[0].z]
	write_raw(JSON.stringify(rejected))
	check(not world.load_game(), "Generated obstacle position is refused")
	rejected = valid.duplicate(true)
	rejected["world"]["position"] = [10000, 0, 0]
	write_raw(JSON.stringify(rejected))
	check(not world.load_game(), "Outside world is refused")
	rejected = valid.duplicate(true)
	rejected["character"]["level"] = "99"
	rejected["character"]["skills"]["owned"] = ["res://untrusted.tres"]
	write_raw(JSON.stringify(rejected))
	check(not world.load_game(), "Unknown skill ID is refused")
	check(state.save_snapshot() == previous and world.actor.global_position == current_position and regions.generated_region.seed == REGION_SEED, "Failed loads do not change position, state or layout")
	write_raw("x".repeat(Slot.MAX_BYTES + 1))
	check(not world.load_game() and world.save_slot.error_message.contains("너무 큽니다") and state.save_snapshot() == previous,
		"An oversized read is rejected before restoring state")
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(Slot.TEST_PATH + suffix)


func test_monster_restore_rules(world: World, monster: Monster, saved: Dictionary, home: Vector3) -> void:
	var id := monster.save_id
	var warning := monster.get_node("AttackWarning") as MeshInstance3D
	var collision := monster.get_node("Collision") as CollisionShape3D
	var player_position := world.actor.global_position
	var player_snapshot := world.character_state.save_snapshot()
	var monster_snapshot := monster.save_snapshot()
	var bad_fields := {
		"position": [[10000, 0, 0], [1.25, 1, 2], [1.25, 0, 0]],
		"hp": [-1, 301, 0.5, 1],
		"alive": [true, 0],
		"facing": [[0, 0], [10, 10]],
		"ai_state": ["attack"],
	}
	for field in bad_fields:
		for value in bad_fields[field]:
			var tampered := saved.duplicate(true)
			tampered["monsters"][id][field] = value
			tampered["character"]["level"] = "99"
			write_raw(JSON.stringify(tampered))
			check(not world.load_game(), "Reject invalid monster field: %s = %s" % [field, value])
	var wrong_id := saved.duplicate(true)
	wrong_id["monsters"] = {"unknown": saved["monsters"][id]}
	write_raw(JSON.stringify(wrong_id))
	check(not world.load_game(), "Reject unknown monster ID")
	var overlapping := saved.duplicate(true)
	var placed: Dictionary = overlapping["monsters"][id]
	placed["hp"] = MONSTER_HP
	placed["alive"] = true
	placed["ai_state"] = "idle"
	placed["position"] = overlapping["world"]["position"]
	write_raw(JSON.stringify(overlapping))
	check(not world.load_game(), "Reject live body overlapping the saved player")
	check(world.character_state.save_snapshot() == player_snapshot and world.actor.global_position == player_position and monster.save_snapshot() == monster_snapshot, "Invalid monster data leaves player and monster unchanged")

	write_raw(JSON.stringify(saved))
	monster.set_physics_process(true)
	await ticks(75)
	key(KEY_F10)
	await ticks(3)
	check(monster.state == Monster.State.DEFEATED and collision.disabled, "Repeated F10 keeps corpse down")
	await ticks(170)
	check(monster.state == Monster.State.DEFEATED, "Reload restarts the three-second timer")
	await ticks(12)
	check(monster.fighter.health == monster.fighter.max_health and monster.visible and not collision.disabled and monster.global_position.distance_to(home) < 0.08, "Respawn restores original spawn, health and collision")

	world.actor.global_position = monster.global_position + Vector3.FORWARD * -1.0
	for frame in range(45):
		if warning.visible:
			break
		await physics_frame
	check(warning.visible, "Respawned AI detects the player and telegraphs")
	var live := saved.duplicate(true)
	live["monsters"][id] = monster.save_snapshot()
	live["world"] = world.get_node("WorldRegions").save_snapshot(world.actor.global_position)
	write_raw(JSON.stringify(live))
	key(KEY_F10)
	await ticks(3)
	check(not warning.visible and world.player_fighter.health == world.player_fighter.max_health, "Loading live monster cancels the old windup")
	for frame in range(90):
		if world.player_fighter.health < world.player_fighter.max_health:
			break
		await physics_frame
	check(world.player_fighter.health == world.player_fighter.max_health - Monster.ATTACK_DAMAGE, "Restored monster can start and land a new attack")

	monster.set_physics_process(false)
	var observed := monster.save_snapshot()
	var legacy := saved.duplicate(true)
	legacy["version"] = Slot.LEGACY_VERSION
	legacy.erase("monsters")
	legacy.erase("inventory")
	legacy.erase("resources")
	legacy["character"].erase("masteries")
	write_raw(JSON.stringify(legacy))
	check(world.load_game() and world.actor.global_position.is_equal_approx(player_position) and monster.save_snapshot() == observed and world.inventory.get_item_ids().is_empty() and resources_at_defaults(world), "Version 1 restores player and world, keeps the monster, clears inventory and resets resources")
	check(world.character_state.masteries.save_snapshot().is_empty(), "V1 initializes mastery at Lv.0")


func test_inventory_restore_rules(world: World, monster: Monster, regions: Regions, saved: Dictionary) -> void:
	var state := world.character_state.save_snapshot()
	var inventory := world.inventory.save_snapshot()
	var monster_state := monster.save_snapshot()
	var position := world.actor.global_position
	var seed := regions.generated_region.seed
	for invalid: Variant in [null, [], {"unknown": "1"}, {"test_stone": "-1"}, {"test_stone": 2},
			{"test_stone": "0"}, {"test_stone": "9223372036854775808"}]:
		var rejected := saved.duplicate(true)
		rejected["character"]["level"] = "99"
		rejected["world"]["seed"] = "7"
		rejected["monsters"][monster.save_id]["facing"] = [1, 0]
		rejected["inventory"] = invalid
		write_raw(JSON.stringify(rejected))
		check(not world.load_game(), "Reject invalid inventory in current version: %s" % str(invalid))
	check(world.character_state.save_snapshot() == state and world.inventory.save_snapshot() == inventory and
		monster.save_snapshot() == monster_state and world.actor.global_position == position and
		regions.generated_region.seed == seed and regions.world_seed == WORLD_SEED,
		"Rejected inventory never partially restores any state")

	var v2 := saved.duplicate(true)
	v2["version"] = Slot.MONSTER_VERSION
	v2.erase("inventory")
	v2.erase("resources")
	v2["character"].erase("masteries")
	v2["monsters"][monster.save_id]["facing"] = [1, 0]
	var v2_content := JSON.stringify(v2)
	write_raw(v2_content)
	check(world.load_game() and world.inventory.get_item_ids().is_empty() and monster.fighter.facing == Vector2.RIGHT and resources_at_defaults(world), "Version 2 clears inventory, resets resources and still restores the monster")
	check(world.character_state.masteries.save_snapshot().is_empty(), "V2 initializes mastery at Lv.0")
	check(FileAccess.get_file_as_string(Slot.TEST_PATH) == v2_content, "Loading a legacy save does not rewrite it")
	write_raw(JSON.stringify(saved))
	check(world.load_game() and world.inventory.save_snapshot() == inventory, "The current save remains loadable")


func test_resource_restore_rules(world: World, monster: Monster, regions: Regions, saved: Dictionary) -> void:
	var wood := world.get_node("GatheringSites/Wood") as Site
	var ore := world.get_node("GatheringSites/Stone") as Site
	var state := world.character_state.save_snapshot()
	var inventory := world.inventory.save_snapshot()
	var monster_state := monster.save_snapshot()
	var position := world.actor.global_position
	check(wood.remaining == 6 and not ore.can_harvest(), "Current backup also restores depleted resources")
	for invalid: Variant in [null, [], {}, {"unknown": "6", ore.save_id: "0"},
			{wood.save_id: "-1", ore.save_id: "0"}, {wood.save_id: "11", ore.save_id: "0"},
			{wood.save_id: 6, ore.save_id: "0"}, {wood.save_id: "6"}]:
		var rejected := saved.duplicate(true)
		rejected["resources"] = invalid
		rejected["character"]["level"] = "99"
		rejected["world"]["seed"] = "7"
		rejected["monsters"][monster.save_id]["facing"] = [1, 0]
		rejected["inventory"] = {"test_wood": "1"}
		write_raw(JSON.stringify(rejected))
		check(not world.load_game(), "Reject invalid resource data: %s" % str(invalid))
	check(world.character_state.save_snapshot() == state and world.inventory.save_snapshot() == inventory and
		monster.save_snapshot() == monster_state and world.actor.global_position == position and
		regions.world_seed == WORLD_SEED and wood.remaining == 6 and ore.remaining == 0,
		"Invalid resources leave every live subsystem unchanged")

	var v3 := saved.duplicate(true)
	v3["version"] = Slot.INVENTORY_VERSION
	v3.erase("resources")
	v3["character"].erase("masteries")
	var content := JSON.stringify(v3)
	write_raw(content)
	check(world.load_game() and world.inventory.save_snapshot() == inventory and resources_at_defaults(world), "Version 3 retains inventory and initializes resources")
	check(world.character_state.masteries.save_snapshot().is_empty(), "V3 initializes mastery at Lv.0")
	check(FileAccess.get_file_as_string(Slot.TEST_PATH) == content, "Loading v3 does not rewrite it")
	write_raw(JSON.stringify(saved))
	check(world.load_game() and wood.remaining == 6 and ore.remaining == 0, "Reload restores the saved resource amounts")


func test_mastery_restore_rules(world: World, monster: Monster, regions: Regions, saved: Dictionary) -> void:
	var wood := world.get_node("GatheringSites/Wood") as Site
	var state := world.character_state.save_snapshot()
	var inventory := world.inventory.save_snapshot()
	var monster_state := monster.save_snapshot()
	var position := world.actor.global_position
	for invalid: Variant in [null, [], {"unknown": "1"}, {"woodcutting": "-1"}, {"woodcutting": 9},
			{"woodcutting": "0"}, {"woodcutting": "9223372036854775808"}]:
		var rejected := saved.duplicate(true)
		rejected["character"]["masteries"] = invalid
		rejected["character"]["level"] = "99"
		rejected["character"]["skills"]["xp"][String(World.TRAINING_SLASH.skill_id)] = "400"
		rejected["world"]["seed"] = "7"
		rejected["monsters"][monster.save_id]["facing"] = [1, 0]
		rejected["inventory"] = {"test_wood": "1"}
		rejected["resources"][wood.save_id] = "1"
		write_raw(JSON.stringify(rejected))
		check(not world.load_game(), "Reject invalid mastery data: %s" % str(invalid))
	var missing := saved.duplicate(true)
	missing["character"].erase("masteries")
	write_raw(JSON.stringify(missing))
	check(not world.load_game(), "Current saves require masteries")
	check(world.character_state.save_snapshot() == state and world.inventory.save_snapshot() == inventory and
		monster.save_snapshot() == monster_state and world.actor.global_position == position and
		regions.world_seed == WORLD_SEED and wood.remaining == 6, "Invalid mastery leaves all live state unchanged")

	var v4 := saved.duplicate(true)
	v4["version"] = Slot.RESOURCE_VERSION
	v4["character"].erase("masteries")
	var content := JSON.stringify(v4)
	write_raw(content)
	check(world.load_game() and world.character_state.masteries.save_snapshot().is_empty() and
		world.character_state.skills.get_skill_experience(World.TRAINING_SLASH.skill_id) == 42 and wood.remaining == 6,
		"V4 keeps skills and resources without converting category XP into masteries")
	check(FileAccess.get_file_as_string(Slot.TEST_PATH) == content, "Reading v4 does not rewrite its data")
	var v5 := saved.duplicate(true)
	v5["version"] = Slot.MASTERY_VERSION
	v5.erase("equipment")
	write_raw(JSON.stringify(v5))
	check(world.load_game() and world.character_state.masteries.get_experience(&"woodcutting") == BIG_XP, "V5 retains mastery XP")


func resources_at_defaults(world: World) -> bool:
	for site: Site in world.get_node("GatheringSites").get_children():
		if site.remaining != site.max_quantity:
			return false
	return true


func write_raw(content: String) -> void:
	var file := FileAccess.open(Slot.TEST_PATH, FileAccess.WRITE)
	file.store_string(content)
	file.close()


func key(code: Key) -> void:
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
