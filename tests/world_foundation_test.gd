extends SceneTree

const Scene = preload("res://scenes/game/game_world.tscn")
const World = preload("res://scripts/game/game_world.gd")
const Layout = preload("res://scripts/world/region_layout.gd")
const Region = preload("res://scripts/world/world_region.gd")
const Regions = preload("res://scripts/world/world_regions.gd")

var failures := 0


func _initialize() -> void:
	run_checks.call_deferred()


func run_checks() -> void:
	var world := Scene.instantiate() as World
	root.add_child(world)
	world.get_node("Monster").set_physics_process(false)
	var regions := world.get_node("WorldRegions") as Regions
	var label := world.get_node("HUD/RegionStatus") as Label
	var generated := regions.generated_region
	var corridor_min := regions.connection_z - regions.connection_width * 0.5
	var corridor_max := regions.connection_z + regions.connection_width * 0.5
	var placements := Layout.generate(generated, corridor_min, corridor_max)
	var another_seed := generated.duplicate() as Region
	another_seed.seed += 1

	check(placements.size() == 8, "Test seed creates eight obstacles")
	check(placements == Layout.generate(generated, corridor_min, corridor_max), "Same seed produces the same placements")
	check(placements != Layout.generate(another_seed, corridor_min, corridor_max), "Another seed changes the placements")
	for position in placements:
		var half_depth := Layout.OBSTACLE_SIZE.z * 0.5
		check(regions.region_at(position) == generated, "Placement is in generated bounds")
		check(position.z + half_depth < corridor_min or position.z - half_depth > corridor_max, "Solid obstacle avoids the corridor")
	check(regions.active_region == regions.fixed_region and label.text == regions.fixed_region.display_name, "Player starts in fixed region")
	check(regions.region_at(Vector3(9.5, 0, regions.connection_z)) == generated, "A shared boundary resolves to a single region")

	for frame in range(8):
		await physics_frame
	var corridor_ray := PhysicsRayQueryParameters3D.create(Vector3(8.4, 0.5, regions.connection_z),
		Vector3(11.0, 0.5, regions.connection_z), 1)
	var wall_ray := PhysicsRayQueryParameters3D.create(Vector3(8.4, 0.5, 0),
		Vector3(11.0, 0.5, 0), 1)
	var obstacle := placements[0]
	var obstacle_ray := PhysicsRayQueryParameters3D.create(obstacle + Vector3.LEFT, obstacle + Vector3.RIGHT, 1)
	var space := world.get_world_3d().direct_space_state
	check(space.intersect_ray(corridor_ray).is_empty(), "East connection has a clear physical lane")
	check(not space.intersect_ray(wall_ray).is_empty(), "Remaining fixed-region wall still collides")
	check(not space.intersect_ray(obstacle_ray).is_empty(), "Generated props have world collision")

	var state := world.character_state
	var skills := state.skills
	var skill := World.TRAINING_SLASH
	var station := world.get_node("TrainingStation")
	for step in range(skill.required_learning_progress):
		station.train(skills)
	skills.record_skill_experience(skill.skill_id, 12)
	var actor := world.actor
	var start := actor.global_position
	var camera_offset := world.camera.global_position - start
	await walk(world, &"move_right", 160)
	check(regions.active_region == generated and label.text.contains(str(generated.seed)), "Walking east reaches generated region and updates HUD")
	check(actor.global_position.x > 11.0 and absf(actor.global_position.z - start.z) < 0.02, "Horizontal coordinates stay continuous")
	await walk(world, &"move_left", 160)
	check(regions.active_region == regions.fixed_region and label.text == regions.fixed_region.display_name, "Player can walk back and HUD follows")
	check(actor.global_position.distance_to(start) < 0.16, "Round trip needs no teleport or position reset")
	check((world.camera.global_position - actor.global_position).distance_to(camera_offset) < 0.001, "Camera follows in both regions")
	check(world.character_state == state and skills.get_learning_progress(skill.skill_id) == 3 and skills.get_skill_experience(skill.skill_id) == 12, "Returning retains character state and learned skill XP")
	check(skills.get_field_experience(skill.field) == 12, "Category XP also survives the crossing")
	world.free()

	var experiment := preload("res://scenes/experiments/hybrid_combat.tscn").instantiate()
	root.add_child(experiment)
	check(experiment.has_node("Terrain/East") and not experiment.get_node("HUD/RegionStatus").visible, "Experiment retains the closed arena")
	experiment.free()
	print("World foundation checks finished with %d failure(s)." % failures)
	quit(0 if failures == 0 else 1)


func walk(world: World, action: StringName, frames: int) -> void:
	var previous := world.actor.global_position
	var expected_step := World.MOVE_SPEED / float(Engine.physics_ticks_per_second)
	Input.action_press(action)
	for frame in range(frames):
		await physics_frame
		var position := world.actor.global_position
		if frame > 0:
			check(absf(absf(position.x - previous.x) - expected_step) < 0.006, "Walking speed stays constant across the seam")
			check(absf(position.y) < 0.02 and world.actor.is_on_floor(), "Continuous level floor at %s" % position)
		previous = position
	Input.action_release(action)


func check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		push_error(description)
