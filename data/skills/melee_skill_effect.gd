extends "res://data/skills/skill_effect.gd"
## 근접 공격 효과의 설정. 훈련 베기 리소스의 값은 테스트용이다.

const GatheringProfile = preload("res://data/gathering/gathering_profile.gd")

@export var damage: int
@export var reach: float
@export var half_angle: float
@export var cooldown: float
@export var practice_xp: int
@export var hit_xp: int
## 미지정 시 일반 스킬의 채집 비율을 사용한다.
@export var gathering_profile: GatheringProfile
