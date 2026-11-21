extends RefCounted
## 캐릭터 한 명의 실행 중 상태. 캐릭터마다 새 인스턴스를 만든다.

signal level_changed

const Definition = preload("res://data/character_definition.gd")
const CharacterSkills = preload("res://scripts/skills/character_skills.gd")
const CharacterMasteries = preload("res://scripts/mastery/character_masteries.gd")
const SaveValues = preload("res://scripts/save/save_values.gd")
const MAX_INT: int = 9223372036854775807

enum Source { BASE, LEVEL_INVESTMENT, TRAINING, PERMANENT_REWARD, TEMPORARY_MODIFIER }

const SAVED_SOURCES := {
	"base": Source.BASE,
	"investment": Source.LEVEL_INVESTMENT,
	"training": Source.TRAINING,
	"permanent_reward": Source.PERMANENT_REWARD,
}

## 캐릭터에 귀속되는 스킬 성장 상태. 전투 중 체력이나 부활과 독립적이다.
var skills := CharacterSkills.new()
var masteries := CharacterMasteries.new()

var level: int = 1:
	set(value):
		if value >= 1 and level != value:
			level = value
			level_changed.emit()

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


func save_snapshot() -> Dictionary:
	var sources := {}
	for key in SAVED_SOURCES:
		sources[key] = SaveValues.encode_totals(_values[SAVED_SOURCES[key]])
	return {
		"level": str(level), "experience": str(current_experience),
		"unspent_points": str(_unspent_points), "stats": sources, "skills": skills.save_snapshot(),
		"masteries": masteries.save_snapshot(),
	}


## 모든 값이 유효할 때만 같은 상태 객체에 적용하고 임시 보정을 비운다.
func restore_snapshot(snapshot: Dictionary, definitions: Dictionary, notify := true) -> bool:
	var mastery_xp: Variant = masteries.validate_snapshot(snapshot.get("masteries", {}))
	if mastery_xp == null:
		return false
	if not SaveValues.is_integer(snapshot.get("level"), 1) or \
			not SaveValues.is_integer(snapshot.get("experience"), 0) or \
			not SaveValues.is_integer(snapshot.get("unspent_points"), 0):
		return false
	var sources: Variant = snapshot.get("stats")
	if not sources is Dictionary or sources.size() != SAVED_SOURCES.size():
		return false
	var restored := {Source.TEMPORARY_MODIFIER: {}}
	for key in SAVED_SOURCES:
		var source: Source = SAVED_SOURCES[key]
		var minimum := 0 if source == Source.LEVEL_INVESTMENT else -MAX_INT - 1
		var totals: Variant = SaveValues.decode_totals(sources.get(key), minimum, Definition.STAT_NAMES)
		if totals == null:
			return false
		restored[source] = totals

	# 합산 순서는 get_total_stat과 동일하다. 각 출처는 유효해도 합이 넘칠 수 있다.
	for stat in Definition.STAT_NAMES:
		var sum := 0
		for source in SAVED_SOURCES.values():
			var points: int = restored[source].get(stat, 0)
			if (points > 0 and sum > MAX_INT - points) or (points < 0 and sum < -MAX_INT - 1 - points):
				return false
			sum += points

	var skill_snapshot: Variant = snapshot.get("skills")
	if not skill_snapshot is Dictionary or not skills.restore_snapshot(skill_snapshot, definitions):
		return false
	level = int(snapshot["level"])
	current_experience = int(snapshot["experience"])
	_unspent_points = int(snapshot["unspent_points"])
	_values = restored
	masteries.apply_validated_snapshot(mastery_xp)
	if notify:
		skills.changed.emit()
		masteries.changed.emit()
	return true
