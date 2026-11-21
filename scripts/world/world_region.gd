extends Resource
## ID와 XZ 경계, 시드는 장면과 분리된 지역 배치 데이터다.

enum Kind { FIXED, GENERATED }

@export var region_id: StringName
@export var display_name: String
@export var kind: Kind
@export var bounds: Rect2
@export var seed: int
