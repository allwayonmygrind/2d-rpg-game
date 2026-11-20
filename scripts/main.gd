extends Node2D

const CharacterPanel = preload("res://scripts/character_panel.gd")

@onready var _character_panel: CharacterPanel = $HUD/CharacterPanel


func _ready() -> void:
	_character_panel.bind_character($Player.character_state)
	$TestMonster.target = $Player.combat


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_character_panel"):
		_character_panel.visible = not _character_panel.visible
		get_viewport().set_input_as_handled()
