extends PanelContainer
## 월드의 한 개체에만 연결되는 클릭 통과형 오버헤드 표시.

const Fighter = preload("res://scripts/experiments/hybrid_fighter.gd")
const HEAD_OFFSET := Vector3(0, 1.15, 0)

var _target: Node3D
var _camera: Camera3D
var _fighter: Fighter
var _sprite: Sprite3D
var _corner_panels: Array[Control]

@onready var _name_label: Label = $Content/Name
@onready var _level: Label = $Content/Level
@onready var _title: Label = $Content/Title
@onready var _health: Label = $Content/Health
@onready var _bar: ProgressBar = $Content/HealthBar


func _ready() -> void:
	get_viewport().size_changed.connect(_refresh_scale)
	_refresh_scale()


func _refresh_scale() -> void:
	var stretch := get_viewport().get_stretch_transform().get_scale()
	scale = Vector2.ONE * maxf(1.0, 0.70 / maxf(0.01, minf(stretch.x, stretch.y)))


func bind(target: Node3D, camera: Camera3D, fighter: Fighter, corner_panels: Array[Control],
		display_name := "", level := 0, title := "", sprite: Sprite3D = null) -> void:
	_target = target
	_camera = camera
	_fighter = fighter
	_sprite = sprite
	_corner_panels = corner_panels
	_name_label.text = display_name
	_name_label.visible = not display_name.is_empty()
	_level.text = "레벨 %d" % level
	_level.visible = level > 0
	_title.text = title
	_title.visible = not title.is_empty()
	_fighter.health_changed.connect(_refresh_health)
	_target.tree_exiting.connect(_on_target_exiting, CONNECT_ONE_SHOT)
	_refresh_health()


func _on_target_exiting() -> void:
	_target = null
	hide()
	queue_free()


func _refresh_health() -> void:
	var maximum := maxi(0, _fighter.max_health)
	_health.text = "%d / %d" % [_fighter.health, maximum]
	_bar.max_value = maxi(1, maximum)
	_bar.value = _fighter.health if maximum > 0 else 0
	if not _fighter.is_alive():
		hide()


func _process(_delta: float) -> void:
	if not is_instance_valid(_target) or not is_instance_valid(_camera):
		hide()
		return
	var parent := get_parent() as CanvasItem
	if (parent != null and not parent.is_visible_in_tree()) or not _fighter.is_alive() or not _target.is_visible_in_tree():
		hide()
		return
	var head := head_position()
	if not _camera.is_position_in_frustum(head):
		hide()
		return

	var screen := _camera.unproject_position(head)
	var rendered_size := size * scale
	var rect := Rect2((screen - Vector2(rendered_size.x * 0.5, rendered_size.y + 5.0)).round(), rendered_size)
	var viewport := get_viewport_rect()
	if not viewport.encloses(rect):
		hide()
		return

	# 가장 가까운 모서리 패널을 가릴 때만 화면 중앙 쪽으로 옮긴다.
	for panel in _corner_panels:
		var reserved := panel.get_global_rect()
		if rect.intersects(reserved):
			if reserved.get_center().x < viewport.get_center().x:
				rect.position.x = reserved.end.x + 4.0
			else:
				rect.position.x = reserved.position.x - rect.size.x - 4.0
	position = rect.position
	visible = viewport.encloses(rect)


func head_position() -> Vector3:
	if not is_instance_valid(_sprite) or _sprite.texture == null:
		return _target.global_position + HEAD_OFFSET
	# 빌보드의 위쪽은 월드 Y축이 아닌 카메라의 위쪽을 향한다.
	var up := _camera.global_basis.y.normalized() if _sprite.billboard == BaseMaterial3D.BILLBOARD_ENABLED else _sprite.global_basis.y.normalized()
	return _sprite.global_position + up * _sprite.get_aabb().end.y * _sprite.global_basis.y.length()
