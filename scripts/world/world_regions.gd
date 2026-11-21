extends Node3D
## 두 배치 데이터를 같은 좌표에서 조회하고 생성형 장면을 한 번 구성한다.

const Region = preload("res://scripts/world/world_region.gd")
const Layout = preload("res://scripts/world/region_layout.gd")
const FixedTerrain = preload("res://scripts/world/fixed_test_terrain.gd")
const GeneratedTerrain = preload("res://scripts/world/generated_test_terrain.gd")
const SaveValues = preload("res://scripts/save/save_values.gd")
const MIN_INT := -9223372036854775807 - 1

signal region_changed(region: Region)

@export var fixed_region: Region
@export var generated_region: Region
@export var connection_z := 3.8
@export var connection_width := 2.8
@export var world_seed := 240712

var active_region: Region

@onready var _generated_terrain: GeneratedTerrain = $GeneratedTerrain


func build(fixed_terrain: FixedTerrain) -> void:
	# 각 실행은 지역 Resource의 별도 복사본을 소유한다.
	fixed_region = fixed_region.duplicate() as Region
	generated_region = generated_region.duplicate() as Region
	generated_region.seed = world_seed
	fixed_terrain.open_east_gate(connection_z, connection_width)
	_rebuild_generated()


func _rebuild_generated() -> void:
	_generated_terrain.build(generated_region.bounds, _layout(generated_region), connection_z, connection_width)


func _layout(region: Region) -> PackedVector3Array:
	var half_width := connection_width * 0.5
	return Layout.generate(region, connection_z - half_width, connection_z + half_width)


func region_at(world_position: Vector3) -> Region:
	var point := Vector2(world_position.x, world_position.z)
	if fixed_region.bounds.has_point(point):
		return fixed_region
	if generated_region.bounds.has_point(point):
		return generated_region
	return null


func update_player_position(world_position: Vector3) -> void:
	var region := region_at(world_position)
	if region != active_region:
		active_region = region
		region_changed.emit(region)


func save_snapshot(position: Vector3) -> Dictionary:
	var region := region_at(position)
	if region == null:
		return {}
	return {
		"seed": str(world_seed),
		"region_seeds": {String(fixed_region.region_id): str(fixed_region.seed),
			String(generated_region.region_id): str(generated_region.seed)},
		"player_region": String(region.region_id),
		"position": [position.x, position.y, position.z],
	}


## 현재 씬에는 손대지 않고 저장된 시드의 배치와 실제 충돌을 검사한다.
func validate_restore(snapshot: Dictionary, actor: CharacterBody3D, moving_body: CharacterBody3D = null) -> Dictionary:
	var seeds: Variant = snapshot.get("region_seeds")
	if not SaveValues.is_integer(snapshot.get("seed"), MIN_INT) or not seeds is Dictionary or seeds.size() != 2:
		return {}
	var fixed_seed: Variant = seeds.get(String(fixed_region.region_id))
	var generated_seed: Variant = seeds.get(String(generated_region.region_id))
	if not SaveValues.is_integer(fixed_seed, MIN_INT) or not SaveValues.is_integer(generated_seed, MIN_INT):
		return {}
	var position: Variant = SaveValues.decode_position(snapshot.get("position"))
	if position == null:
		return {}
	var region := region_at(position)
	if region == null or snapshot.get("player_region") != String(region.region_id):
		return {}

	var future_region := generated_region.duplicate() as Region
	future_region.seed = int(generated_seed)
	var obstacles := _layout(future_region)
	if not can_place_saved_body(actor, position, obstacles, moving_body):
		return {}
	return {
		"position": position, "seed": int(snapshot["seed"]),
		"fixed_seed": int(fixed_seed), "generated_seed": future_region.seed, "obstacles": obstacles,
	}


func can_place_saved_body(actor: CharacterBody3D, position: Vector3, obstacles: PackedVector3Array, moving_body: CharacterBody3D) -> bool:
	# 두 테스트 지역의 바닥 높이는 0. 물리 오차와 시작점의 낮은 낙차만 허용한다.
	if position.y < -0.02 or position.y > 0.12 or region_at(position) == null:
		return false
	var collision := actor.get_node("Collision") as CollisionShape3D
	var capsule := collision.shape as CapsuleShape3D
	for obstacle in obstacles:
		var offset := (position - obstacle).abs() - Layout.OBSTACLE_SIZE * 0.5
		var distance := Vector2(maxf(offset.x, 0.0), maxf(offset.z, 0.0))
		if distance.length_squared() <= pow(capsule.radius + 0.01, 2):
			return false
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = capsule
	var transform_at_position := collision.global_transform
	transform_at_position.origin += position - actor.global_position + Vector3.UP * 0.025
	query.transform = transform_at_position
	query.collision_mask = actor.collision_mask
	var excluded: Array[RID] = [actor.get_rid()]
	if moving_body != null:
		excluded.append(moving_body.get_rid())
	# 교체될 장애물은 위의 새 배치로 검사한다.
	for body in _generated_terrain.obstacle_bodies:
		excluded.append(body.get_rid())
	query.exclude = excluded
	return actor.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


func restore_seeds(validated: Dictionary) -> void:
	world_seed = validated["seed"]
	fixed_region.seed = validated["fixed_seed"]
	var seed_changed := generated_region.seed != int(validated["generated_seed"])
	generated_region.seed = validated["generated_seed"]
	if seed_changed:
		_rebuild_generated()
