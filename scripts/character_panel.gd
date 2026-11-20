extends PanelContainer
## 전달받은 캐릭터 상태를 화면에 표시한다.

const Definition = preload("res://data/character_definition.gd")
const CharacterState = preload("res://scripts/character_state.gd")

var _character_state: CharacterState

@onready var _level_value: Label = %LevelValue
@onready var _experience_value: Label = %ExperienceValue
@onready var _unspent_points_value: Label = %UnspentPointsValue
@onready var _stats: GridContainer = %Stats


func bind_character(state: CharacterState) -> void:
	_character_state = state
	if is_node_ready():
		_refresh()


func _ready() -> void:
	visibility_changed.connect(_refresh)
	_refresh()


func _process(_delta: float) -> void:
	if is_visible_in_tree() and _character_state != null:
		_refresh()


func _refresh() -> void:
	if _character_state == null:
		_level_value.text = "—"
		_experience_value.text = "—"
		_unspent_points_value.text = "—"
		for stat in Definition.STAT_NAMES:
			var value_label := _stats.get_node(String(stat) + "Value") as Label
			value_label.text = "—"
		return

	_level_value.text = str(_character_state.level)
	_experience_value.text = str(_character_state.current_experience)
	_unspent_points_value.text = str(_character_state.get_unspent_points())
	for stat in Definition.STAT_NAMES:
		var value_label := _stats.get_node(String(stat) + "Value") as Label
		value_label.text = str(_character_state.get_total_stat(stat))
