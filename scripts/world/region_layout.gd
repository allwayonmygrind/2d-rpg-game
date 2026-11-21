extends RefCounted
## 생성 결과를 3D 노드나 물리에 의존하지 않는 세계 좌표의 배치 데이터로 반환한다.

const Region = preload("res://scripts/world/world_region.gd")
const OBSTACLE_SIZE := Vector3(0.72, 0.85, 0.72)

const CELL_STEP := 2.35
const EDGE_MARGIN := 1.75
const JITTER := 0.22
const PROP_COUNT := 8


static func generate(region: Region, corridor_min_z: float, corridor_max_z: float) -> PackedVector3Array:
	var candidates: Array[Vector2] = []
	var clearance := OBSTACLE_SIZE.z * 0.5 + JITTER
	var bounds := region.bounds
	for z in range(floori((bounds.size.y - 2.0 * EDGE_MARGIN) / CELL_STEP) + 1):
		var world_z := bounds.position.y + EDGE_MARGIN + z * CELL_STEP
		if world_z >= corridor_min_z - clearance and world_z <= corridor_max_z + clearance:
			continue
		for x in range(floori((bounds.size.x - 2.0 * EDGE_MARGIN) / CELL_STEP) + 1):
			candidates.append(Vector2(bounds.position.x + EDGE_MARGIN + x * CELL_STEP, world_z))

	var rng := RandomNumberGenerator.new()
	rng.seed = region.seed
	var layout := PackedVector3Array()
	for index in range(mini(PROP_COUNT, candidates.size())):
		var cell: Vector2 = candidates.pop_at(rng.randi_range(0, candidates.size() - 1))
		layout.append(Vector3(cell.x + rng.randf_range(-JITTER, JITTER), OBSTACLE_SIZE.y * 0.5,
			cell.y + rng.randf_range(-JITTER, JITTER)))
	return layout
