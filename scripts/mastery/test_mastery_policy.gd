extends RefCounted
## 프로토타입 수치. 기존 채집 preview XP와 스킬 XP 수식에 의존하지 않는다.

const Gathering = preload("res://scripts/gathering/gathering_controller.gd")
const HARVEST_MASTERY := {&"test_wood": &"woodcutting", &"test_stone": &"mining"}
const HARVEST_XP := {Gathering.Method.INTERACTION: 6, Gathering.Method.BASIC: 4, Gathering.Method.SKILL: 2}
const SWORD_HIT_XP := {&"combat": 3, &"swordsmanship": 2}


static func harvest_awards(item_id: StringName, method: Gathering.Method) -> Dictionary:
	if not HARVEST_MASTERY.has(item_id) or not HARVEST_XP.has(method):
		return {}
	return {HARVEST_MASTERY[item_id]: HARVEST_XP[method]}
