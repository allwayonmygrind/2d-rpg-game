class_name SkillEffect
extends Resource
## 공통 효과 식별 정보. 고유 데이터는 이 Resource를 상속해 추가할 수 있다.

enum Role { BENEFIT, CONSTRAINT, DRAWBACK }

@export var effect_id: StringName
@export var role: Role = Role.BENEFIT
