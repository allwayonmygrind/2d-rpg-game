extends Node3D
## 3D 훈련대. 접근 판정과 학습 처리를 각각 제공한다.

const Definition = preload("res://data/skills/skill_definition.gd")
const Skills = preload("res://scripts/skills/character_skills.gd")
const Space = preload("res://scripts/experiments/hybrid_combat_space.gd")

@export var skill: Definition
@export var interaction_radius := 1.65

@onready var prompt: Label3D = $Prompt


func can_reach(learner: CharacterBody3D) -> bool:
	return learner.global_position.distance_to(global_position) <= interaction_radius and \
		Space.trace_world(learner, global_position + Space.HIT_HEIGHT, [learner.get_rid()]).is_empty()


func train(skills: Skills) -> void:
	if skills.add_learning_progress(skill, 1):
		skills.try_acquire(skill)


func update_interaction(learner: CharacterBody3D, skills: Skills, requested: bool) -> void:
	var can_train := skill != null and not skills.has_skill(skill.skill_id) and can_reach(learner)
	if can_train and requested:
		train(skills)
	prompt.visible = can_train and not skills.has_skill(skill.skill_id)
