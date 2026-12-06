class_name AdventureNameLexicon
extends Resource

const SLOTS := ["place", "adjective", "motif", "location"]

@export var locale: String = "ru"
@export var places: Array[Dictionary] = []
@export var adjectives: Array[Dictionary] = []
@export var motifs: Array[Dictionary] = []
@export var locations: Array[Dictionary] = []
@export var templates: Array[Dictionary] = []
@export_range(0, 100, 1) var tag_bonus: int = 2
@export_range(0, 100, 1) var theme_word_bonus: int = 3
@export var duplicate_pattern: String


func is_valid() -> bool:
	if not ResourceCatalog.is_valid_id(locale) or tag_bonus < 0 or theme_word_bonus < 0:
		return false
	if not _valid_pattern(duplicate_pattern, ["name", "number"], ["name", "number"]):
		return false
	var ids := {}
	var agreements := {}
	var neutral_place := false
	for word in places:
		if not _valid_word(word, ids) or not _valid_text(word.get("text")) or not word.get("agreement") is String or not ResourceCatalog.is_valid_id(word.agreement):
			return false
		agreements[word.agreement] = true
		if word.get("architecture_ids", []).is_empty():
			neutral_place = true
	if not neutral_place:
		return false
	for word in adjectives:
		if not _valid_word(word, ids) or not word.get("forms") is Dictionary:
			return false
		for agreement in agreements:
			if not _valid_text(word.forms.get(agreement, word.forms.get("default"))):
				return false
	for pool in [motifs, locations]:
		for word in pool:
			if not _valid_word(word, ids) or not _valid_text(word.get("text")):
				return false
	if adjectives.is_empty() or motifs.is_empty() or locations.is_empty() or templates.is_empty():
		return false
	# Для любого типа архитектуры должен оставаться доступен каждый словарь.
	for pool in [adjectives, motifs, locations]:
		if not pool.any(func(word: Dictionary) -> bool: return word.get("architecture_ids", []).is_empty()):
			return false
	var patterns := {}
	for entry in templates:
		if not _valid_weight(entry.get("weight", 1)) or not entry.get("pattern") is String or not _valid_pattern(entry.pattern, SLOTS, ["place"]) or patterns.has(entry.pattern):
			return false
		patterns[entry.pattern] = true
	return true


static func _valid_word(word: Dictionary, ids: Dictionary) -> bool:
	if not word.get("id") is String or not ResourceCatalog.is_valid_id(word.id) or ids.has(word.id) or not _valid_weight(word.get("weight", 1)):
		return false
	for key in ["tags", "architecture_ids"]:
		var values: Variant = word.get(key, [])
		if not values is Array:
			return false
		var seen := {}
		for value in values:
			if not value is String or not ResourceCatalog.is_valid_id(value) or seen.has(value):
				return false
			seen[value] = true
	ids[word.id] = true
	return true


static func _valid_weight(value: Variant) -> bool:
	return value is int and value > 0


static func _valid_text(value: Variant) -> bool:
	return value is String and not value.strip_edges().is_empty() and not value.contains("{") and not value.contains("}") and not value.contains("\n")


static func _valid_pattern(pattern: String, allowed: Array, required: Array) -> bool:
	if pattern.strip_edges().is_empty() or pattern.contains("\n"):
		return false
	for slot in required:
		if not pattern.contains("{%s}" % slot):
			return false
	var literal := pattern
	for slot in allowed:
		var token := "{%s}" % slot
		if literal.count(token) > 1:
			return false
		literal = literal.replace(token, "")
	return not literal.contains("{") and not literal.contains("}")
