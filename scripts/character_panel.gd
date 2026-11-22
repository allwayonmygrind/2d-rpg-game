extends PanelContainer
## 전달받은 캐릭터 상태를 화면에 표시한다.

const Definition = preload("res://data/character_definition.gd")
const CharacterState = preload("res://scripts/character_state.gd")
const StatRow = preload("res://scenes/character_stat_row.tscn")
const STACK_BELOW_WIDTH := 458.0
const STAT_LABELS := {
	&"STR": "근력", &"DEX": "민첩", &"CON": "체질", &"INT": "지능",
	&"WIL": "정신력", &"PER": "감각", &"LUCK": "행운",
}

@export var allow_investment := false

var _character_state: CharacterState
var _stat_rows: Dictionary[StringName, HBoxContainer] = {}

@onready var _level_value: Label = %LevelValue
@onready var _experience_value: Label = %ExperienceValue
@onready var _unspent_points_value: Label = %UnspentPointsValue
@onready var _stats: VBoxContainer = %Stats
@onready var _cards: BoxContainer = %Cards


func bind_character(state: CharacterState) -> void:
	_character_state = state
	if is_node_ready():
		_refresh()


func _ready() -> void:
	for stat in Definition.STAT_NAMES:
		var row := StatRow.instantiate() as HBoxContainer
		row.name = stat
		var stat_name: String = STAT_LABELS.get(stat, String(stat))
		row.get_node("StatName").text = "%s (%s)" % [stat_name, stat]
		var invest := row.get_node("Invest") as Button
		invest.visible = allow_investment
		invest.tooltip_text = "%s에 1포인트 투자" % stat_name
		invest.pressed.connect(_invest_point.bind(stat))
		_stats.add_child(row)
		_stat_rows[stat] = row
	visibility_changed.connect(_refresh)
	resized.connect(_layout_cards)
	_layout_cards()
	_refresh()


func _process(_delta: float) -> void:
	if is_visible_in_tree() and _character_state != null:
		_refresh()


func _layout_cards() -> void:
	_cards.vertical = size.x < STACK_BELOW_WIDTH


func _invest_point(stat: StringName) -> void:
	if allow_investment and _character_state != null and _character_state.invest_stat_points(stat, 1):
		_refresh()


func _refresh() -> void:
	var available := _character_state != null
	var points := _character_state.get_unspent_points() if available else 0
	_show_number(_level_value, str(_character_state.level) if available else "—")
	_show_number(_experience_value, str(_character_state.current_experience) if available else "—")
	_show_number(_unspent_points_value, str(points) if available else "—")
	for stat in _stat_rows:
		_refresh_stat_row(_stat_rows[stat], stat, available, points > 0)


func _refresh_stat_row(row: HBoxContainer, stat: StringName, available: bool, can_invest: bool) -> void:
	# 출처별 표시가 필요해지면 이 행에서 CharacterState.get_stat_value()를 읽는다.
	_show_number(row.get_node("Total"), str(_character_state.get_total_stat(stat)) if available else "—")
	row.get_node("Invest").disabled = not can_invest


func _show_number(label: Label, value: String) -> void:
	if label.text != value:
		label.text = value
		label.tooltip_text = value if value != "—" else ""
