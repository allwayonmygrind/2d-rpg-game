extends RefCounted
## 월드 레이어의 지형만 시야와 공격을 차단한다.

const HIT_HEIGHT := Vector3.UP * 0.83
const WORLD_MASK := 1


static func horizontal(vector: Vector3) -> Vector2:
	return Vector2(vector.x, vector.z)


static func clear_path(from: CharacterBody3D, to: CharacterBody3D) -> bool:
	return trace_world(from, to.global_position + HIT_HEIGHT, [from.get_rid(), to.get_rid()]).is_empty()


static func trace_world(from: CharacterBody3D, endpoint: Vector3, exclude: Array[RID]) -> Dictionary:
	var ray := PhysicsRayQueryParameters3D.create(from.global_position + HIT_HEIGHT,
		endpoint, WORLD_MASK, exclude)
	return from.get_world_3d().direct_space_state.intersect_ray(ray)
