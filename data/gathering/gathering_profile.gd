extends Resource
## 한 번의 유효 타격에 적용할 채집 시험값.

@export_range(1, 100, 1, "or_greater") var quantity: int
@export_range(0, 100, 1, "or_greater") var loss: int
@export_range(0, 100, 1, "or_greater") var preview_xp: int


func _init(granted := 1, wasted := 0, test_xp := 0) -> void:
	quantity = granted
	loss = wasted
	preview_xp = test_xp
