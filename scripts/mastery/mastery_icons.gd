extends RefCounted
## 숙련도 ID와 화면에 표시할 아이콘을 연결한다.

const DEFAULT_ICON := preload("res://assets/ui/mastery/default.svg")
const BY_ID := {
	&"woodcutting": preload("res://assets/ui/mastery/woodcutting.svg"),
	&"mining": preload("res://assets/ui/mastery/mining.svg"),
	&"cooking": preload("res://assets/ui/mastery/cooking.svg"),
	&"combat": preload("res://assets/ui/mastery/combat.svg"),
	&"swordsmanship": preload("res://assets/ui/mastery/swordsmanship.svg"),
	&"magic": preload("res://assets/ui/mastery/magic.svg"),
}


static func for_id(mastery_id: StringName) -> Texture2D:
	return BY_ID.get(mastery_id, DEFAULT_ICON)
