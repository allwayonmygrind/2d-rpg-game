extends SceneTree
## 실행: godot --headless --path . --script res://tests/character_data_test.gd

const Definition = preload("res://data/character_definition.gd")
const CharacterState = preload("res://scripts/character_state.gd")
const Main = preload("res://scenes/main.tscn")

var failures: int = 0


func _initialize() -> void:
	run_tests.call_deferred()


func run_tests() -> void:
	var definition := Definition.new()
	definition.base_stats[&"STR"] = 12
	var first := CharacterState.new(definition)
	var second := CharacterState.new(definition)
	var source := CharacterState.Source

	check(Definition.STAT_NAMES.size() == 7, "Seven basic stats")
	check(first.get_total_stat(&"DEX") == 0, "Missing base defaults to zero contribution")
	check(first.grant_stat_points(7), "Grant seven points")
	check(first.invest_stat_points(&"STR", 4), "Invest four points")
	check(first.set_stat_adjustment(&"STR", source.TRAINING, 3), "Set training")
	check(first.set_stat_adjustment(&"STR", source.PERMANENT_REWARD, 2), "Set reward")
	check(first.set_stat_adjustment(&"STR", source.TEMPORARY_MODIFIER, -5), "Set negative modifier")
	check(first.get_total_stat(&"STR") == 16, "All five sources contribute to the total")
	check(first.get_redistributable_points(&"STR") == 4, "Only investment is redistributable")
	check(not first.set_stat_adjustment(&"STR", source.LEVEL_INVESTMENT, 99), "Investment requires spending points")
	check(not first.invest_stat_points(&"STR", 4), "Reject overspending")
	check(not first.invest_stat_points(&"STR", 0), "Reject zero investment")
	check(not first.invest_stat_points(&"UNKNOWN", 1), "Reject unknown stats")
	check(not first.grant_stat_points(-2), "Reject negative grants")
	check(first.get_unspent_points() == 3, "Rejected operations preserve points")
	first.level = 1000000
	first.current_experience = 25
	first.level = 0
	first.current_experience = -1
	check(first.level == 1000000 and first.current_experience == 25, "Progression fields retain valid values")
	definition.base_stats[&"STR"] = 99
	check(first.get_stat_value(&"STR", source.BASE) == 12, "Existing state keeps its base snapshot")
	check(second.get_total_stat(&"STR") == 12 and second.get_unspent_points() == 0, "Shared definition does not share runtime stats or points")
	check(second.level == 1 and second.current_experience == 0, "Progression is independent")
	check(CharacterState.new(definition).get_total_stat(&"STR") == 99, "New state reads the updated definition")

	var large := CharacterState.new()
	check(large.grant_stat_points(CharacterState.MAX_INT), "Points support the signed 64-bit limit")
	check(not large.grant_stat_points(1), "Reject point balance overflow")
	check(large.invest_stat_points(&"LUCK", CharacterState.MAX_INT), "Allow a representable investment")
	check(large.grant_stat_points(1), "Grant more points after spending")
	check(not large.invest_stat_points(&"LUCK", 1) and large.get_unspent_points() == 1, "Reject investment overflow without spending points")

	var main := Main.instantiate()
	root.add_child(main)
	var player := main.get_node("Player") as CharacterBody2D
	var other_player := preload("res://scenes/player.tscn").instantiate()
	root.add_child(other_player)
	var player_state: CharacterState = player.character_state
	var other_state: CharacterState = other_player.character_state
	check(player_state != null and other_state != null and player_state != other_state, "Player instances have independent states")
	other_player.free()

	var start := player.position
	Input.action_press("move_right")
	await physics_frame
	await physics_frame
	check(player.position.x > start.x and is_equal_approx(player.velocity.length(), 240.0), "Straight movement still works")
	Input.action_press("move_down")
	await physics_frame
	await physics_frame
	check(player.velocity.y > 0 and is_equal_approx(player.velocity.length(), 240.0), "Diagonal movement still works")
	Input.action_release("move_right")
	Input.action_release("move_down")
	var camera := player.get_node("Camera2D") as Camera2D
	camera.force_update_scroll()
	check(root.get_camera_2d() == camera and camera.get_screen_center_position().is_equal_approx(player.global_position), "Camera follows the player")

	print("Character data and player checks finished with %d failure(s)." % failures)
	quit(0 if failures == 0 else 1)


func check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		push_error(label)
