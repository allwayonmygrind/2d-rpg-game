extends Node3D

const CAMERA_ANGLES := [40.0, 55.0, 72.0]
const CAMERA_DISTANCE := 24.0
const MOVE_SPEED := 4.6

# 실험용 캐릭터의 원본 도형을 텍스처로 변환한다.
const SPRITE_ROWS := [
	"................", "......dddd......", ".....dggggd.....",
	"....dggggggd....", "....dggggggd....", "....dddddddd....",
	".....dssssd.....", ".....dsdsdd.....", ".....dssssd.....",
	"....ddttttdd....", "...dsttttttsd...", "...dsttggttsd...",
	"...ddttggttdd...", "....dttttttd....", "....dddddddd....",
	".....dd..dd.....", "....ddd..ddd....", "................",
]
const PALETTE := {
	"d": Color("#202935"), "g": Color("#e9b963"), "s": Color("#f1c895"), "t": Color("#46a59e"),
}

var _angle_index := 0

@onready var actor: CharacterBody3D = $Actor
@onready var camera: Camera3D = $Camera3D
@onready var _angle_label: Label = $HUD/Controls/Angle


func _ready() -> void:
	var image := Image.create_empty(16, SPRITE_ROWS.size(), false, Image.FORMAT_RGBA8)
	for y in range(SPRITE_ROWS.size()):
		for x in range(16):
			var pixel: String = SPRITE_ROWS[y][x]
			if PALETTE.has(pixel):
				image.set_pixel(x, y, PALETTE[pixel])
	$Actor/CharacterSprite.texture = ImageTexture.create_from_image(image)
	_follow_actor()


func _physics_process(delta: float) -> void:
	var direction := Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
	_move_actor(direction * MOVE_SPEED, delta)


func _move_actor(horizontal_velocity: Vector2, delta: float) -> void:
	actor.velocity.x = horizontal_velocity.x
	actor.velocity.z = horizontal_velocity.y
	actor.velocity.y -= 12.0 * delta
	actor.move_and_slide()
	_follow_actor()


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.physical_keycode == KEY_V and event.pressed and not event.echo:
		_angle_index = (_angle_index + 1) % CAMERA_ANGLES.size()
		_follow_actor()
		get_viewport().set_input_as_handled()


func _follow_actor() -> void:
	var angle: float = CAMERA_ANGLES[_angle_index]
	var pitch := deg_to_rad(angle)
	var focus := actor.global_position + Vector3.UP * 0.55
	camera.global_position = focus + Vector3(0, sin(pitch), cos(pitch)) * CAMERA_DISTANCE
	camera.look_at(focus)
	_angle_label.text = "직교 카메라  %d°" % int(angle)
