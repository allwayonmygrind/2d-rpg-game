extends Node2D
## 입력을 받는 주체와 무관하게, 범위 안의 캐릭터에 훈련을 적용한다.

const Skills = preload("res://scripts/skills/character_skills.gd")
const Definition = preload("res://data/skills/skill_definition.gd")

@export var skill: Definition
@export var interaction_radius := 72.0
@export var progress_per_training := 1

@onready var prompt: Label = $Prompt


func is_in_range(learner_position: Vector2) -> bool:
	return global_position.distance_to(learner_position) <= interaction_radius


func train(skills: Skills, learner_position: Vector2) -> bool:
	if skill == null or not is_in_range(learner_position):
		return false
	if not skills.add_learning_progress(skill, progress_per_training):
		return false
	skills.try_acquire(skill)
	return true
