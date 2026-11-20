extends SceneTree
## godot --headless --path . --script res://tests/skill_system_test.gd

const CharacterState = preload("res://scripts/character_state.gd")
const Definition = preload("res://data/skills/skill_definition.gd")
const Effect = preload("res://data/skills/skill_effect.gd")
const Active = preload("res://tests/fixtures/test_active_skill.tres")
const Passive = preload("res://tests/fixtures/test_passive_skill.tres")
const Main = preload("res://scenes/main.tscn")

var failures := 0


func _initialize() -> void:
	run_tests.call_deferred()


func run_tests() -> void:
	var world := Main.instantiate()
	root.add_child(world)
	var player := world.get_node("Player")
	var state: CharacterState = player.character_state
	var skills := state.skills
	var other := CharacterState.new().skills
	var active_id: StringName = Active.skill_id
	var passive_id: StringName = Passive.skill_id

	check(not skills.has_skill(active_id) and skills.get_skill_level(active_id) == 0, "Unlearned skill is absent")
	check(not skills.record_skill_experience(active_id, 1), "Cannot train an unowned skill")
	check(not skills.try_acquire(Active, true), "Progress threshold is required")
	check(skills.add_learning_progress(Active, 2), "Partial learning without external condition")
	check(not skills.add_learning_progress(Passive, 3), "Strict learning needs external condition")
	await physics_frame
	check(skills.add_learning_progress(Active, 3, true), "Later learning continues from prior progress")
	check(skills.get_learning_progress(active_id) == 5 and other.get_learning_progress(active_id) == 0, "Progress belongs to one character")
	check(not skills.try_acquire(Active), "External condition is required")
	check(skills.try_acquire(Active, true) and not skills.try_acquire(Active, true), "Acquire once")
	check(skills.get_learning_progress(active_id) == 5, "Acquisition retains progress")

	check(other.add_learning_progress(Active, 5) and other.try_acquire(Active, true), "Second character learns same skill")
	check(skills.get_skill_definition(active_id) == other.get_skill_definition(active_id), "Same definition resource is shared")

	check(not skills.try_use_skill(active_id, 10, func(_definition, _level): return false), "Failed effect rejects use")
	check(skills.get_skill_experience(active_id) == 0, "Failed use gives no experience")
	check(skills.try_use_skill(active_id, 10, verify_active_effect), "Effects are routed to the handler")
	check(skills.get_skill_level(active_id) == 2 and skills.get_skill_experience(active_id) == 10, "Successful use raises skill level")
	check(other.get_skill_level(active_id) == 1 and other.get_skill_experience(active_id) == 0, "Shared definition has independent progression")
	check(skills.get_field_experience(&"test_field") == 10, "Use grows major field")
	check(skills.get_subfield_experience(&"test_field", &"test_subfield") == 10, "Use grows subfield")
	check(skills.get_function_experience(&"test_field") == 10, "Use grows first function independently of field name")
	check(skills.get_function_experience(&"test_support") == 10, "Duplicate function counts once")
	check(other.get_function_experience(&"test_support") == 0, "Mastery belongs to one character")
	check(skills.get_mastery_rank(10) == 0, "Category rank grows more slowly")

	check(skills.record_skill_experience(active_id, 19) and skills.get_skill_level(active_id) == 2, "Second level requires more XP")
	check(skills.record_skill_experience(active_id, 1) and skills.get_skill_level(active_id) == 3, "Exact threshold levels up")
	check(skills.record_skill_experience(active_id, 5919) and skills.get_skill_level(active_id) == 34, "Just below level cap threshold")
	check(skills.record_skill_experience(active_id, 1) and skills.get_skill_level(active_id) == 35, "Exact cap threshold")
	check(skills.record_skill_experience(active_id, 100000) and skills.get_skill_level(active_id) == 35, "Level stays capped")
	check(skills.get_skill_experience(active_id) == 105950, "XP still accrues at cap")
	check(skills.get_mastery_rank(skills.get_function_experience(&"test_support")) == 105, "Category mastery exceeds skill cap")

	check(skills.add_learning_progress(Passive, 3, true) and skills.try_acquire(Passive, true), "Passive uses same acquisition flow")
	check(Passive.effects[0].role == Effect.Role.BENEFIT and Passive.effects[1].role == Effect.Role.CONSTRAINT and Passive.effects[2].role == Effect.Role.DRAWBACK, "Passive supports benefits, constraints and drawbacks")
	check(not skills.try_use_skill(passive_id, 10, verify_active_effect), "Passive is not actively triggered")
	check(skills.record_skill_experience(passive_id, 5), "Passive experience can be recorded externally")
	check(skills.get_subfield_experience(&"test_other_field", &"test_subfield") == 5, "Same subfield name in another field is independent")
	check(skills.get_subfield_experience(&"test_field", &"test_subfield") == 105950, "Original subfield is preserved")

	# A separate incomplete skill makes sure unlearned progress survives defeat too.
	var unfinished := Definition.new()
	unfinished.skill_id = &"test_unfinished"
	unfinished.required_learning_progress = 10
	skills.add_learning_progress(unfinished, 4)
	player.combat.take_hit(player.combat.max_health, player.global_position + Vector2.RIGHT)
	check(not player.combat.is_alive(), "Player is defeated")
	for frame in range(100):
		if player.combat.is_alive():
			break
		await physics_frame
	check(player.combat.is_alive() and player.character_state == state and state.skills == skills, "Respawn retains character skill state")
	check(skills.get_skill_level(active_id) == 35 and skills.get_skill_experience(active_id) == 105950, "Respawn retains skill level and XP")
	check(skills.get_function_experience(&"test_support") == 105950 and skills.get_learning_progress(unfinished.skill_id) == 4, "Respawn retains mastery and incomplete learning")

	print("Skill system checks finished with %d failure(s)." % failures)
	quit(0 if failures == 0 else 1)


func verify_active_effect(definition: Definition, level: int) -> bool:
	return definition == Active and level == 1 and definition.effects[0].effect_id == &"test_active_effect"


func check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		push_error(description)
