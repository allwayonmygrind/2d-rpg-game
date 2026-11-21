extends SceneTree
## 한 테스트 슬롯을 세 개의 독립 Godot 프로세스에서 순서대로 실행한다.
## -- write-partial / -- restore-partial / -- restore-full

const Scene = preload("res://scenes/game/game_world.tscn")
const World = preload("res://scripts/game/game_world.gd")
const State = preload("res://scripts/character_state.gd")
const Slot = preload("res://scripts/save/save_slot.gd")
const Regions = preload("res://scripts/world/world_regions.gd")
const Layout = preload("res://scripts/world/region_layout.gd")

const BIG_XP := 9007199254740993
const FIXED_POSITION := Vector3(-1.5, 0, 4.2)
const GENERATED_POSITION := Vector3(19.5, 0, 3.8)
const WORLD_SEED := 912345
const REGION_SEED := 48401

var failures := 0


func _initialize() -> void:
	run_checks.call_deferred()


func run_checks() -> void:
	var world := Scene.instantiate() as World
	world.save_slot = Slot.new(true)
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
	key(KEY_F9)
	await ticks(3)
	var saved := world.save_slot.read_snapshot()
	check(saved.get("version") == Slot.VERSION, "F9 creates a versioned test save")
	check((world.get_node("HUD/SaveStatus") as Label).text.contains("저장 완료"), "HUD confirms save")
	check(saved.get("character", {}).get("experience") == str(BIG_XP), "64-bit XP is preserved as decimal")
	check(not saved.get("character", {}).get("stats", {}).has("temporary"), "Temporary modifiers are excluded")

	var original := FileAccess.get_file_as_string(Slot.TEST_PATH)
	var blocked_path := Slot.TEST_PATH + ".tmp"
	check(DirAccess.make_dir_absolute(blocked_path) == OK, "Test blocks the temporary file path")
	check(not world.save_game() and FileAccess.get_file_as_string(Slot.TEST_PATH) == original, "Write failure keeps old save bytes")
	DirAccess.remove_absolute(blocked_path)


func restore_partial(world: World) -> void:
	var state := world.character_state
	var skills := state.skills
	check(state.level == 1 and skills.get_learning_progress(World.TRAINING_SLASH.skill_id) == 0, "Fresh process starts with a fresh state")
	key(KEY_J)
	key(KEY_K)
	key(KEY_F10)
	await ticks(3)
	check(world.character_state == state and state.skills == skills, "Bound state objects are reused")
	check(world.actor.global_position.distance_to(FIXED_POSITION) < 0.02, "Load restores fixed-region position")
	check(state.level == 6 and state.current_experience == BIG_XP and state.get_unspent_points() == 7, "Level, exact XP and unspent points restored")
	check(state.get_stat_value(&"STR", State.Source.BASE) == 8 and state.get_stat_value(&"STR", State.Source.LEVEL_INVESTMENT) == 2 and state.get_stat_value(&"STR", State.Source.TRAINING) == 4 and state.get_stat_value(&"STR", State.Source.PERMANENT_REWARD) == -1, "All permanent sources restored separately")
	check(state.get_stat_value(&"STR", State.Source.TEMPORARY_MODIFIER) == 0 and state.get_total_stat(&"STR") == 13, "Temporary modifiers do not restore")
	var id := World.TRAINING_SLASH.skill_id
	check(skills.get_learning_progress(id) == 2 and not skills.has_skill(id), "Partial learning restored without unlocking")
	var skill_hud := world.get_node("HUD/Controls/SkillStatus") as Label
	check(skill_hud.text.contains("2 / 3"), "Learning HUD refreshes")
	await process_frame
	await process_frame
	check((world.get_node("HUD/CharacterPanel").get_node("%LevelValue") as Label).text == "6", "K panel refreshes after load")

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
	check(world.save_slot.save_snapshot(state.save_snapshot(), world_data), "Write generated-region fixture")
	check(world.load_game() and world.actor.global_position.is_equal_approx(GENERATED_POSITION), "Load changes layout and restores generated position")
	check(world.save_game(), "Save current generated world")
	check(DirAccess.rename_absolute(Slot.TEST_PATH, Slot.TEST_PATH + ".bak") == OK, "Simulate interruption after preserving the old save")


func restore_full(world: World) -> void:
	var state := world.character_state
	var skills := state.skills
	var regions := world.get_node("WorldRegions") as Regions
	var id := World.TRAINING_SLASH.skill_id
	var skill := World.TRAINING_SLASH
	check(not skills.has_skill(id) and regions.generated_region.seed != REGION_SEED, "New process builds default world first")
	key(KEY_J)
	key(KEY_K)
	key(KEY_F10)
	await ticks(3)
	check(skills.has_skill(id) and skills.get_skill_definition(id) == skill, "Owned skill restores by ID from the shared definition")
	check(skills.get_learning_progress(id) == 3 and skills.get_skill_experience(id) == 42, "Learning and skill XP survive restart")
	check(skills.get_field_experience(skill.field) == 42 and skills.get_subfield_experience(skill.field, skill.subfield) == 42 and skills.get_function_experience(skill.functions[0]) == 42, "All category XP restored")
	check(regions.world_seed == WORLD_SEED and regions.generated_region.seed == REGION_SEED, "World and region seeds restore independently")
	check(regions.active_region == regions.generated_region and world.actor.global_position.distance_to(GENERATED_POSITION) < 0.02, "Backup recovery restores saved region and coordinates")
	check((world.get_node("HUD/RegionStatus") as Label).text.contains(str(REGION_SEED)), "Region HUD reflects the restored seed")
	check((world.get_node("HUD/SkillPanel").get_node("%SkillList") as ItemList).item_count == 1, "J list refreshes")
	check(world.camera.global_position.distance_to(world.actor.global_position + Vector3.UP * 0.55) < 24.01, "Camera stays with restored actor")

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
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(Slot.TEST_PATH + suffix)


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
