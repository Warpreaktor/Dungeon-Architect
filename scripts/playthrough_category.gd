class_name PlaythroughCategory
extends RefCounted

const CAMPAIGN: String = "campaign"
const ADVENTURE: String = "adventure"
const EDITOR_TEST: String = "editor_test"


static func is_valid(category: String) -> bool:
	return category in [CAMPAIGN, ADVENTURE, EDITOR_TEST]


static func is_persistent(category: String) -> bool:
	return category in [CAMPAIGN, ADVENTURE]
