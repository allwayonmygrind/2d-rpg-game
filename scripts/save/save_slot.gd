extends RefCounted
## 하나의 로컬 슬롯. 검증한 임시 파일을 기존 저장본과 교체한다.

const LEGACY_VERSION := 1
const MONSTER_VERSION := 2
const INVENTORY_VERSION := 3
const RESOURCE_VERSION := 4
const MASTERY_VERSION := 5
const EQUIPMENT_VERSION := 6
const ARMOR_VERSION := 7
const VERSION := ARMOR_VERSION
const PATH := "user://save_foundation.json"
const TEST_PATH := "user://save_foundation_test.json"
const MAX_BYTES := 2 * 1024 * 1024

var error_message := ""
var _path: String


func _init(test_slot := false) -> void:
	_path = TEST_PATH if test_slot else PATH


func save_snapshot(character: Dictionary, world: Dictionary, monsters: Dictionary, inventory: Dictionary,
		resources: Dictionary, equipment: Dictionary = {}) -> bool:
	error_message = ""
	var snapshot := {
		"version": VERSION, "character": character, "world": world,
		"monsters": monsters, "inventory": inventory, "resources": resources, "equipment": equipment,
	}
	var content := JSON.stringify(snapshot, "", true, true)
	if content.to_utf8_buffer().size() > MAX_BYTES:
		error_message = "저장 파일이 너무 큽니다"
		return false
	var temporary := _path + ".tmp"
	var backup := _path + ".bak"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		error_message = "임시 파일 열기 실패"
		return false
	file.store_string(content)
	file.flush()
	var write_error := file.get_error()
	file.close()
	# 읽어 본 내용과 크기가 완전해야 기존 저장본을 옮긴다.
	if write_error != OK or FileAccess.get_file_as_string(temporary) != content:
		error_message = "임시 파일 작성 또는 검증 실패"
		return false

	if FileAccess.file_exists(_path):
		if FileAccess.file_exists(backup) and DirAccess.remove_absolute(backup) != OK:
			error_message = "이전 백업 정리 실패"
			return false
		if DirAccess.rename_absolute(_path, backup) != OK:
			error_message = "기존 저장 파일 백업 실패"
			return false
	if DirAccess.rename_absolute(temporary, _path) != OK:
		# 교체가 실패해도 기존 저장은 .bak에 남으며 다음 읽기에서 찾을 수 있다.
		error_message = "임시 파일 교체 실패"
		return false
	if FileAccess.file_exists(backup):
		DirAccess.remove_absolute(backup)
	return true


func read_snapshot() -> Dictionary:
	error_message = ""
	var path := _path
	if not FileAccess.file_exists(path):
		path += ".bak"
		if not FileAccess.file_exists(path):
			return _read_failure("저장 파일이 없습니다")
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return _read_failure("저장 파일 열기 실패")
	if file.get_length() > MAX_BYTES:
		return _read_failure("저장 파일이 너무 큽니다")
	var parser := JSON.new()
	if parser.parse(file.get_as_text()) != OK or not parser.data is Dictionary:
		return _read_failure("저장 파일이 손상됐습니다")
	var snapshot: Dictionary = parser.data
	var version: Variant = snapshot.get("version")
	if not (version is int or version is float) or version < LEGACY_VERSION or version > VERSION or floorf(version) != version:
		return _read_failure("지원하지 않는 저장 버전입니다")
	if not snapshot.get("character") is Dictionary or not snapshot.get("world") is Dictionary:
		return _read_failure("저장 데이터의 필수 항목이 없습니다")
	if version >= MONSTER_VERSION and not snapshot.get("monsters") is Dictionary:
		return _read_failure("몬스터 저장 데이터가 손상됐습니다")
	if version >= INVENTORY_VERSION and not snapshot.get("inventory") is Dictionary:
		return _read_failure("인벤토리 저장 데이터가 손상됐습니다")
	if version >= RESOURCE_VERSION and not snapshot.get("resources") is Dictionary:
		return _read_failure("채집 자원 저장 데이터가 손상됐습니다")
	if version >= MASTERY_VERSION and not snapshot["character"].get("masteries") is Dictionary:
		return _read_failure("숙련도 저장 데이터가 손상됐습니다")
	if version >= EQUIPMENT_VERSION and not snapshot.get("equipment") is Dictionary:
		return _read_failure("장비 저장 데이터가 손상됐습니다")
	return snapshot


func _read_failure(message: String) -> Dictionary:
	error_message = message
	return {}
