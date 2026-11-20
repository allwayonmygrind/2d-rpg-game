extends SceneTree

const Main = preload("res://scenes/main.tscn")
const Combatant = preload("res://scripts/combat/combatant.gd")

var failures := 0


func _initialize() -> void:
	run_tests.call_deferred()


func run_tests() -> void:
	var world := Main.instantiate()
	root.add_child(world)
	var hero: Combatant = world.get_node("Player/Combat")
	var monster: Combatant = world.get_node("TestMonster/Combat")
	world.get_node("Player").set_physics_process(false)
	world.get_node("TestMonster").set_physics_process(false)
	var hero_feedback := hero.get_node("HitFeedback")
	var monster_feedback := monster.get_node("HitFeedback")
	var front := hero.global_position + Vector2.RIGHT * 50.0
	var rear := hero.global_position + Vector2.LEFT * 50.0

	var before := hero.health
	hero.take_hit(13, front)
	var normal := hero_feedback.get_child(0) as Label
	check(normal.text == str(before - hero.health) and normal.text == "13", "Normal hit prints actual HP loss")

	hero.guarding = true
	before = hero.health
	hero.take_hit(18, front)
	var guarded := hero_feedback.get_child(1) as Label
	check(guarded.text == "방어 %d" % (before - hero.health) and guarded.text == "방어 7", "Front guard prints reduced HP loss")
	check(guarded.get_theme_color("font_color") != normal.get_theme_color("font_color"), "Guard and hit use different colors")

	before = hero.health
	hero.take_hit(1, front)
	check(hero.health == before and (hero_feedback.get_child(2) as Label).text == "방어 0", "Rounded zero remains a guard")
	hero.take_hit(0, front)
	check(hero.health == before and (hero_feedback.get_child(3) as Label).text == "피해 0", "Zero damage has its own display")
	hero.evading = true
	hero.take_hit(18, front)
	check(hero.health == before and (hero_feedback.get_child(4) as Label).text == "회피", "Evasion has no HP loss and its own display")

	hero.evading = false
	hero.take_hit(8, rear)
	check(before - hero.health == 8 and (hero_feedback.get_child(5) as Label).text == "8", "Rear hit still uses normal damage while guarding")
	check(hero_feedback.get_child_count() == 6 and normal.position != guarded.position, "Rapid hits create separate labels at different offsets")

	before = monster.health
	monster.take_hit(19, hero.global_position)
	check((monster_feedback.get_child(0) as Label).text == str(before - monster.health), "Monster uses the same feedback")
	before = monster.health
	monster.take_hit(500, hero.global_position)
	check(monster.health == 0 and (monster_feedback.get_child(1) as Label).text == str(before), "Lethal damage displays only remaining HP lost")
	monster.take_hit(5, hero.global_position)
	check(monster_feedback.get_child_count() == 2, "Defeated monster does not emit more feedback")

	var initial_position := normal.global_position
	hero.get_parent().position += Vector2(200, 100)
	check(normal.global_position.is_equal_approx(initial_position), "Text stays at the world-space impact when the actor moves")
	await create_timer(0.2).timeout
	check(normal.global_position.y < initial_position.y and normal.modulate.a < 1.0, "Text rises and fades")
	await create_timer(0.75).timeout
	check(hero_feedback.get_child_count() == 0 and monster_feedback.get_child_count() == 0, "Expired labels are freed")

	print("Hit feedback checks finished with %d failure(s)." % failures)
	quit(0 if failures == 0 else 1)


func check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		push_error(description)
