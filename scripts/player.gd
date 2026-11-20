extends CharacterBody2D

const Definition = preload("res://data/character_definition.gd")
const CharacterState = preload("res://scripts/character_state.gd")

@export var move_speed: float = 240.0
@export var character_definition: Definition

var character_state: CharacterState


func _ready() -> void:
	character_state = CharacterState.new(character_definition)


func _physics_process(_delta: float) -> void:
	# get_vector limits the input length to 1, so diagonals stay at the same speed.
	var direction := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	velocity = direction * move_speed
	move_and_slide()
