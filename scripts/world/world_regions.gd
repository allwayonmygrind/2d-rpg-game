extends Node3D
## 두 배치 데이터를 같은 좌표에서 조회하고 생성형 장면을 한 번 구성한다.

const Region = preload("res://scripts/world/world_region.gd")
const Layout = preload("res://scripts/world/region_layout.gd")
const FixedTerrain = preload("res://scripts/world/fixed_test_terrain.gd")
const GeneratedTerrain = preload("res://scripts/world/generated_test_terrain.gd")

signal region_changed(region: Region)

@export var fixed_region: Region
@export var generated_region: Region
@export var connection_z := 3.8
@export var connection_width := 2.8

var active_region: Region

@onready var _generated_terrain: GeneratedTerrain = $GeneratedTerrain


func build(fixed_terrain: FixedTerrain) -> void:
	fixed_terrain.open_east_gate(connection_z, connection_width)
	var half_width := connection_width * 0.5
	var obstacles := Layout.generate(generated_region, connection_z - half_width, connection_z + half_width)
	_generated_terrain.build(generated_region.bounds, obstacles, connection_z, connection_width)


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
