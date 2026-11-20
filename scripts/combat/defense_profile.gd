extends Resource
## 테스트용 전방 방어 방식. 장비별 리소스에서 피해 처리 방식을 바꿀 수 있다.

@export_range(0.0, 1.0) var damage_multiplier: float = 0.4
@export_range(-1.0, 1.0) var minimum_forward_dot: float = 0.3


func resolve_damage(amount: int, guarding: bool, facing: Vector2, toward_attacker: Vector2) -> int:
	if guarding and facing.dot(toward_attacker) >= minimum_forward_dot:
		return roundi(amount * damage_multiplier)
	return amount
