extends RefCounted

const RANK_NAMES := ["입문", "숙련", "전문", "달인", "대가", "영웅", "초인", "전설", "신화", "초월"]
const NO_RANK := -1


@warning_ignore("integer_division")
static func level(total_xp: int, xp_per_level: int) -> int:
	return total_xp / xp_per_level if xp_per_level > 0 else 0


static func rank_at(level_now: int, thresholds: PackedInt64Array) -> int:
	if thresholds.size() != RANK_NAMES.size():
		return NO_RANK
	var previous := -1
	var reached := NO_RANK
	for index in range(thresholds.size()):
		var threshold := thresholds[index]
		if threshold <= previous:
			return NO_RANK
		if level_now >= threshold:
			reached = index
		previous = threshold
	return reached
