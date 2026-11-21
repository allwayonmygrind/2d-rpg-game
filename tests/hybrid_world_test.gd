extends SceneTree

const Experiment = preload("res://scenes/experiments/hybrid_world.tscn")
const GameWorld = preload("res://scripts/game/game_world.gd")
const CombatExperiment = preload("res://scenes/experiments/hybrid_combat.tscn")
const LegacyMain = preload("res://scenes/main.tscn")

var failures := 0


func _initialize() -> void:
	run_tests.call_deferred()


func run_tests() -> void:
	var startup_path: String = ProjectSettings.get_setting("application/run/main_scene")
	check(startup_path == "res://scenes/game/game_world.tscn", "F5 selects the formal 3D start scene")
	var game := (load(startup_path) as PackedScene).instantiate() as GameWorld
	root.add_child(game)
	check(game.character_state != null and game.camera.projection == Camera3D.PROJECTION_ORTHOGONAL, "Formal start loads data and an orthographic camera")
	game.free()
	var combat_experiment := CombatExperiment.instantiate() as GameWorld
	root.add_child(combat_experiment)
	check(combat_experiment.character_state != null and combat_experiment.has_node("HUD/UnifiedCharacterMenu/MainLayout/LeftContent/Skills/SkillPanel"), "F6 combat experiment uses the same systems")
	combat_experiment.free()
	var legacy := LegacyMain.instantiate()
	root.add_child(legacy)
	check(legacy is Node2D and legacy.has_node("Player"), "Legacy 2D scene still loads independently")
	legacy.free()

	var world := Experiment.instantiate() as Node3D
	root.add_child(world)
	var actor := world.get_node("Actor") as CharacterBody3D
	var sprite := actor.get_node("CharacterSprite") as Sprite3D
	var camera := world.get_node("Camera3D") as Camera3D
	var wall := world.get_node("Terrain/OcclusionWall") as StaticBody3D
	var light := world.get_node("KeyLight") as DirectionalLight3D
	check(camera.current and camera.projection == Camera3D.PROJECTION_ORTHOGONAL, "Orthographic experiment camera")
	check(sprite.texture != null and sprite.billboard == BaseMaterial3D.BILLBOARD_ENABLED and sprite.alpha_cut != SpriteBase3D.ALPHA_CUT_DISABLED, "Original 2D sprite is a depth-tested billboard")
	check(light.shadow_enabled and world.get_node("WestLight") is OmniLight3D and world.get_node("EastLight") is OmniLight3D, "3D lighting and shadows configured")
	check(world.get_node("Terrain/Floor/Collision") is CollisionShape3D and world.get_node("Terrain/WestPillar/Mesh") is MeshInstance3D, "Solid floor and pillars load")

	await ticks(3)
	var start := actor.global_position
	var initial_camera := camera.global_position
	check(occluder(camera, sprite, actor) != wall, "Actor initially has a clear view in front of the wall")
	await walk(&"move_up", 62)
	check(actor.global_position.z < start.z - 2.0 and actor.global_position.z > 0.65 and actor.global_position.z < 0.9, "W movement stops at the physical wall")
	check(camera.global_position.distance_to(initial_camera + actor.global_position - start) < 0.04, "Camera follows actor movement")

	await walk(&"move_right", 47)
	await walk(&"move_up", 30)
	await walk(&"move_left", 47)
	check(actor.global_position.z < -1.25 and absf(actor.global_position.x) < 0.15, "WASD can go around to the other side")
	check(occluder(camera, sprite, actor) == wall, "Wall lies between the orthographic camera and sprite when behind")

	var label := world.get_node("HUD/Controls/Angle") as Label
	check(label.text.contains("40°"), "Initial angle hint matches camera")
	for angle in [55, 72, 40]:
		var event := InputEventKey.new()
		event.physical_keycode = KEY_V
		event.pressed = true
		root.push_input(event)
		var offset := camera.global_position - actor.global_position - Vector3.UP * 0.55
		check(is_equal_approx(rad_to_deg(atan2(offset.y, offset.z)), float(angle)) and label.text.contains("%d°" % angle), "V changes camera pitch to %d degrees" % angle)

	print("Hybrid world checks finished with %d failure(s)." % failures)
	quit(0 if failures == 0 else 1)


func occluder(camera: Camera3D, sprite: Sprite3D, actor: CharacterBody3D) -> Object:
	var screen_position := camera.unproject_position(sprite.global_position)
	var ray := PhysicsRayQueryParameters3D.create(camera.project_ray_origin(screen_position), sprite.global_position)
	ray.exclude = [actor.get_rid()]
	return actor.get_world_3d().direct_space_state.intersect_ray(ray).get("collider")


func walk(action: StringName, frames: int) -> void:
	Input.action_press(action)
	await ticks(frames)
	Input.action_release(action)


func ticks(frames: int) -> void:
	for frame in range(frames):
		await physics_frame


func check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		push_error(description)
