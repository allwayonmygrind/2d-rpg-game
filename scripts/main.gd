extends Node2D

const CharacterPanel = preload("res://scripts/character_panel.gd")
const SkillPanel = preload("res://scripts/skills/skill_panel.gd")
const Player = preload("res://scripts/player.gd")

@onready var _character_panel: CharacterPanel = $HUD/CharacterPanel
@onready var _skill_panel: SkillPanel = $HUD/SkillPanel
@onready var _player: Player = $Player
@onready var _training_slash_status: Label = $HUD/TrainingSlashStatus


func _ready() -> void:
	_character_panel.bind_character(_player.character_state)
	_skill_panel.bind_skills(_player.character_state.skills)
	$TestMonster.detection_target = _player.combat
	_player.training_slash_used.connect(_update_training_slash_status)
	_update_training_slash_status()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_character_panel"):
		_character_panel.visible = not _character_panel.visible
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"toggle_skill_panel"):
		_skill_panel.visible = not _skill_panel.visible
		get_viewport().set_input_as_handled()


func _update_training_slash_status() -> void:
	var definition := _player.training_slash
	if definition == null:
		_training_slash_status.hide()
		return
	var skills := _player.character_state.skills
	_training_slash_status.text = "Q  %s  ·  Lv.%d  ·  누적 XP %d" % [
		definition.display_name, skills.get_skill_level(definition.skill_id),
		skills.get_skill_experience(definition.skill_id),
	]
