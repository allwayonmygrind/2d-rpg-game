extends RefCounted
## 캐릭터 한 명의 실행 중 상태. 캐릭터마다 새 인스턴스를 만든다.

const Definition = preload("res://data/character_definition.gd")
const CharacterSkills = preload("res://scripts/skills/character_skills.gd")
const MAX_INT: int = 9223372036854775807

enum Source { BASE, LEVEL_INVESTMENT, TRAINING, PERMANENT_REWARD, TEMPORARY_MODIFIER }

## 캐릭터에 귀속되는 스킬 성장 상태. 전투 중 체력이나 부활과 독립적이다.
var skills := CharacterSkills.new()

var level: int = 1:
	set(value):
		if value >= 1:
			level = value

var current_experience: int = 0:
	set(value):
		if value >= 0:
			current_experience = value

var _unspent_points: int = 0
var _values: Dictionary = {
	Source.BASE: {},
	Source.LEVEL_INVESTMENT: {},
	Source.TRAINING: {},
	Source.PERMANENT_REWARD: {},
	Source.TEMPORARY_MODIFIER: {},
}


func _init(definition: Definition = null) -> void:
	if definition != null:
		# 값이 정수이므로 딕셔너리만 복사하면 정의와 실행 중 상태가 분리된다.
		_values[Source.BASE] = definition.base_stats.duplicate()


func get_stat_value(stat: StringName, source: Source) -> int:
	if stat not in Definition.STAT_NAMES or not _values.has(source):
		return 0
	return _values[source].get(stat, 0)


func get_total_stat(stat: StringName) -> int:
	var total: int = 0
	for source in Source.values():
		total += get_stat_value(stat, source)
	return total


## 수련, 영구 보상, 임시 보정의 누적값을 출처별로 설정한다.
func set_stat_adjustment(stat: StringName, source: Source, amount: int) -> bool:
	if stat not in Definition.STAT_NAMES or not _values.has(source):
		return false
	if source == Source.BASE or source == Source.LEVEL_INVESTMENT:
		return false
	_values[source][stat] = amount
	return true


func get_unspent_points() -> int:
	return _unspent_points


func grant_stat_points(amount: int) -> bool:
	if amount <= 0 or amount > MAX_INT - _unspent_points:
		return false
	_unspent_points += amount
	return true


func invest_stat_points(stat: StringName, amount: int) -> bool:
	if stat not in Definition.STAT_NAMES or amount <= 0 or amount > _unspent_points:
		return false
	var invested := get_stat_value(stat, Source.LEVEL_INVESTMENT)
	if amount > MAX_INT - invested:
		return false
	_values[Source.LEVEL_INVESTMENT][stat] = invested + amount
	_unspent_points -= amount
	return true


## 재분배 대상으로 조회할 수 있는 값은 레벨업 투자분뿐이다.
func get_redistributable_points(stat: StringName) -> int:
	return get_stat_value(stat, Source.LEVEL_INVESTMENT)
