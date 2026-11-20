extends SceneTree
## godot --headless --path . --script res://tests/combat_test.gd

const Main = preload("res://scenes/main.tscn")
const Combatant = preload("res://scripts/combat/combatant.gd")
const CharacterState = preload("res://scripts/character_state.gd")
const Monster = preload("res://scripts/combat/test_monster.gd")

var failures := 0
var swings := 0


func _initialize() -> void:
	run_tests.call_deferred()


func run_tests() -> void:
	var world := Main.instantiate()
	root.add_child(world)
	var player := world.get_node("Player") as CharacterBody2D
	var monster := world.get_node("TestMonster") as Monster
	var combat: Combatant = player.combat
	var enemy := monster.combat
	var spawn := player.global_position
	monster.set_physics_process(false)
	combat.attacked.connect(func(): swings += 1)

	# Headless mouse position is fixed. Put the target along that aim direction.
	await ticks(2)
	var aim := player.global_position.direction_to(player.get_global_mouse_position())
	check(aim != Vector2.ZERO and combat.facing.is_equal_approx(aim), "Mouse determines player aim")
	monster.global_position = spawn - aim * 48.0
	click(false)
	await ticks(25)
	check(swings == 1 and enemy.health == enemy.max_health, "One quick click and no hit behind the player")

	monster.global_position = spawn + aim * 48.0
	click(false)
	await ticks(30)
	check(swings == 2 and enemy.health == enemy.max_health - combat.attack_damage, "One click hits once in front")
	# Leave two hits' worth of HP so this test checks both held swings and defeat.
	enemy.take_hit(enemy.health - 2 * combat.attack_damage, combat.global_position)
	click(true)
	await ticks(30)
	mouse_button(MOUSE_BUTTON_LEFT, false)
	check(swings == 4 and not enemy.is_alive(), "Held click repeats on cooldown and defeats monster")
	check(monster.state == Monster.State.DEFEATED, "Defeated monster stops acting")
	world.free()

	world = Main.instantiate()
	root.add_child(world)
	player = world.get_node("Player") as CharacterBody2D
	monster = world.get_node("TestMonster") as Monster
	combat = player.combat
	await ticks(42)
	check(monster.state == Monster.State.WANDER, "Monster wanders after waiting")
	var home := Vector2(1260, 600)
	player.global_position = monster.global_position - Vector2(170, 0)
	await ticks(2)
	check(monster.state == Monster.State.ALERT, "Monster discovers player")
	await ticks(18)
	check(monster.state == Monster.State.CHASE, "Monster chases after alert")
	await ticks(105)
	check(combat.health < combat.max_health, "Monster closes distance and damages player")
	player.global_position = monster.global_position - Vector2(Monster.LOSE_RANGE + 80.0, 0)
	await ticks(2)
	check(monster.state == Monster.State.RETURN, "Monster disengages out of range")
	for frame in range(180):
		if monster.state != Monster.State.RETURN:
			break
		await physics_frame
	check(monster.state == Monster.State.IDLE and monster.global_position.distance_to(home) <= 5.0, "Monster returns home before resuming patrol")

	mouse_button(MOUSE_BUTTON_RIGHT, true)
	await ticks(2)
	check(combat.guarding, "Right mouse activates guard")
	var front: Vector2 = player.global_position + combat.facing * 40.0
	var behind: Vector2 = player.global_position - combat.facing * 40.0
	check(combat.take_hit(10, front) == 4, "Guard reduces frontal damage")
	check(combat.take_hit(10, behind) == 10, "Guard does not reduce rear damage")
	mouse_button(MOUSE_BUTTON_RIGHT, false)

	var start := player.global_position
	Input.action_press(&"move_down")
	Input.action_press(&"combat_dodge")
	await ticks(2)
	Input.action_release(&"move_down")
	Input.action_release(&"combat_dodge")
	check(player.global_position.y > start.y and is_equal_approx(player.global_position.x, start.x), "Dodge prefers movement input")
	check(combat.evading and combat.take_hit(10, front) == 0, "Dodge avoids damage")
	await ticks(42)
	start = player.global_position
	aim = combat.facing
	Input.action_press(&"combat_dodge")
	await ticks(2)
	Input.action_release(&"combat_dodge")
	check(combat.evading and start.direction_to(player.global_position).is_equal_approx(aim), "Dodge without movement follows facing")
	await ticks(14)

	var growth: CharacterState = player.character_state
	growth.level = 9
	growth.current_experience = 147
	growth.grant_stat_points(6)
	growth.invest_stat_points(&"DEX", 2)
	growth.set_stat_adjustment(&"STR", CharacterState.Source.PERMANENT_REWARD, 5)
	combat.take_hit(combat.max_health, front)
	check(not combat.is_alive(), "Player can be defeated")
	await ticks(78)
	check(combat.health == combat.max_health and player.global_position.is_equal_approx(spawn), "Player respawns at the test spawn")
	check(player.character_state == growth and growth.level == 9 and growth.current_experience == 147, "Respawn retains state and progression")
	check(growth.get_unspent_points() == 4 and growth.get_redistributable_points(&"DEX") == 2, "Respawn retains point balance and investment")
	check(growth.get_stat_value(&"STR", CharacterState.Source.PERMANENT_REWARD) == 5, "Respawn retains permanent rewards")

	print("Combat checks finished with %d failure(s)." % failures)
	quit(0 if failures == 0 else 1)


func ticks(count: int) -> void:
	for index in range(count):
		await physics_frame


func click(hold: bool) -> void:
	mouse_button(MOUSE_BUTTON_LEFT, true)
	if not hold:
		mouse_button(MOUSE_BUTTON_LEFT, false)


func mouse_button(button: MouseButton, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		push_error(description)
