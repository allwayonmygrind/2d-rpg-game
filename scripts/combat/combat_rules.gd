extends RefCounted
## 좌표계나 노드에 의존하지 않는 기본 전투 규칙.

const BASIC_DAMAGE := 20
const BASIC_INTERVAL := 0.35
const BASIC_HALF_ANGLE := 48.0


static func is_in_melee_arc(offset: Vector2, facing: Vector2, reach: float, minimum_dot: float) -> bool:
	if offset.length_squared() > reach * reach:
		return false
	return offset == Vector2.ZERO or facing.dot(offset.normalized()) >= minimum_dot


static func applied_damage(health: int, amount: int, resolved_damage: int) -> int:
	return mini(health, clampi(resolved_damage, 0, amount))
