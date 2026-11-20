extends Node2D

const CharacterPanel = preload("res://scripts/character_panel.gd")
const SkillPanel = preload("res://scripts/skills/skill_panel.gd")
const Player = preload("res://scripts/player.gd")
const TrainingStation = preload("res://scripts/skills/training_station.gd")

@onready var _character_panel: CharacterPanel = $HUD/CharacterPanel
@onready var _skill_panel: SkillPanel = $HUD/SkillPanel
@onready var _player: Player = $Player
@onready var _training_slash_status: Label = $HUD/TrainingSlashStatus
@onready var _training_station: TrainingStation = $TrainingStation


func _ready() -> void:
	_character_panel.bind_character(_player.character_state)
	_skill_panel.bind_skills(_player.character_state.skills)
	$TestMonster.detection_target = _player.combat
	_player.character_state.skills.changed.connect(_update_training_slash_status)
	_update_training_slash_status()


func _process(_delta: float) -> void:
	var skill := _training_station.skill
	var nearby := skill != null and _player.combat.is_alive() and _training_station.is_in_range(_player.global_position)
	_training_station.prompt.visible = nearby
	if nearby:
		var learned := _player.character_state.skills.has_skill(skill.skill_id)
		_training_station.prompt.text = "%s 습득 완료" % skill.display_name if learned else "E  %s 연습" % skill.display_name


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_character_panel"):
		_character_panel.visible = not _character_panel.visible
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"toggle_skill_panel"):
		_skill_panel.visible = not _skill_panel.visible
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"train_skill") and _player.combat.is_alive():
		if _training_station.train(_player.character_state.skills, _player.global_position):
			get_viewport().set_input_as_handled()


func _update_training_slash_status() -> void:
	var definition := _player.training_slash
	if definition == null:
		_training_slash_status.hide()
		return
	var skills := _player.character_state.skills
	if not skills.has_skill(definition.skill_id):
		_training_slash_status.text = "%s 학습  %d / %d  ·  왼쪽 훈련대" % [
			definition.display_name, skills.get_learning_progress(definition.skill_id),
			definition.required_learning_progress,
		]
		return
	_training_slash_status.text = "Q  %s  ·  Lv.%d  ·  누적 XP %d" % [
		definition.display_name, skills.get_skill_level(definition.skill_id),
		skills.get_skill_experience(definition.skill_id),
	]
