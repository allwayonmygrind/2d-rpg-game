class_name CharacterDefinition
extends Resource
## 기본 능력치를 인스펙터에서 편집할 수 있는 캐릭터 정의.

const STAT_NAMES: Array[StringName] = [&"STR", &"DEX", &"CON", &"INT", &"WIL", &"PER", &"LUCK"]

## 키에는 STAT_NAMES의 이름을 사용한다. 누락된 키의 합산 기여분은 0이다.
@export var base_stats: Dictionary[StringName, int] = {}
