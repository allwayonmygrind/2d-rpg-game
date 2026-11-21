extends RefCounted
## JSON 숫자의 정밀도와 무관하게 64비트 성장값과 시드를 보존한다.


static func is_integer(value: Variant, minimum: int) -> bool:
	if not value is String or not value.is_valid_int():
		return false
	var number := int(value)
	return str(number) == value and number >= minimum


static func is_finite_number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))


static func decode_position(value: Variant) -> Variant:
	if not value is Array or value.size() != 3:
		return null
	for coordinate in value:
		if not is_finite_number(coordinate):
			return null
	var position := Vector3(value[0], value[1], value[2])
	return position if position.is_finite() else null


static func encode_totals(values: Dictionary) -> Dictionary:
	var encoded := {}
	for key in values:
		encoded[String(key)] = str(values[key])
	return encoded


static func decode_totals(value: Variant, minimum: int, allowed_keys: Array) -> Variant:
	if not value is Dictionary:
		return null
	var decoded: Dictionary[StringName, int] = {}
	for key in value:
		if not key is String or StringName(key) not in allowed_keys or not is_integer(value[key], minimum):
			return null
		decoded[StringName(key)] = int(value[key])
	return decoded
