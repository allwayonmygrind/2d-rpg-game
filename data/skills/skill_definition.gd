class_name SkillDefinition
extends Resource
## 여러 캐릭터가 공유하는 스킬 정의. 플레이 중에는 읽기 전용으로 사용한다.

const Effect = preload("res://data/skills/skill_effect.gd")

enum Kind { ACTIVE, PASSIVE }

@export var skill_id: StringName
@export var display_name: String
@export var kind: Kind = Kind.ACTIVE
@export var field: StringName
@export var subfield: StringName
@export var functions: Array[StringName] = []
@export var effects: Array[Effect] = []

@export var allows_partial_learning: bool = true
@export var required_learning_progress: int = 0
## 외부 학습 시스템이 판정할 조건의 식별자. 빈 값이면 별도 조건이 없다.
@export var acquisition_condition_id: StringName
