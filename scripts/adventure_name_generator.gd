class_name AdventureNameGenerator
extends RefCounted

const DIRECTORY := "res://data/adventure_names"
const DEFAULT_LOCALE := "ru"
const MAX_NAME_ATTEMPTS := 32


static func lexicon_for(locale: String) -> AdventureNameLexicon:
	var normalized := locale.to_lower().replace("-", "_")
	for id in [normalized, normalized.get_slice("_", 0), DEFAULT_LOCALE]:
		var lexicon := ResourceCatalog.load_by_id(DIRECTORY, id) as AdventureNameLexicon
		if lexicon != null and lexicon.locale == id and lexicon.is_valid():
			return lexicon
	return null


static func context_for(architecture_id: String, variant: Dictionary) -> Dictionary:
	var tags := {architecture_id: true} if not architecture_id.is_empty() else {}
	var preferred := {}
	var theme := AdventureThemeCatalog.definition(variant.get("theme_id", ""))
	if theme != null:
		for tag in theme.semantic_tags:
			tags[tag] = true
		for id in theme.name_word_ids:
			preferred[id] = true
	for kind in ["floor", "wall"]:
		var style := TerrainStyleCatalog.definition(variant.get(kind + "_style_id", ""))
		if style != null and style.terrain_kind == kind:
			for tag in style.semantic_tags:
				tags[tag] = true
	return {"architecture_id": architecture_id, "tags": tags, "preferred": preferred}


static func generate(lexicon: AdventureNameLexicon, context: Dictionary, rng: RandomNumberGenerator, used: Dictionary) -> String:
	var name := ""
	for attempt in range(MAX_NAME_ATTEMPTS):
		name = _generate_one(lexicon, context, rng)
		if not used.has(name):
			return name
	for number in range(2, used.size() + 3):
		var candidate := lexicon.duplicate_pattern.format({"name": name, "number": str(number)})
		if not used.has(candidate):
			return candidate
	return ""


static func _generate_one(lexicon: AdventureNameLexicon, context: Dictionary, rng: RandomNumberGenerator) -> String:
	var template_weights := PackedFloat32Array()
	for entry in lexicon.templates:
		template_weights.append(entry.get("weight", 1))
	var pattern: String = lexicon.templates[rng.rand_weighted(template_weights)].pattern
	var place := _choose_word(lexicon.places, lexicon, context, rng)
	var values := {"place": place.text}
	if pattern.contains("{adjective}"):
		var adjective := _choose_word(lexicon.adjectives, lexicon, context, rng)
		values["adjective"] = adjective.forms.get(place.agreement, adjective.forms.get("default"))
	if pattern.contains("{motif}"):
		values["motif"] = _choose_word(lexicon.motifs, lexicon, context, rng).text
	if pattern.contains("{location}"):
		values["location"] = _choose_word(lexicon.locations, lexicon, context, rng).text
	var name := pattern.format(values).strip_edges()
	return name.substr(0, 1).to_upper() + name.substr(1)


static func _choose_word(pool: Array[Dictionary], lexicon: AdventureNameLexicon, context: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var candidates: Array[Dictionary] = []
	var weights := PackedFloat32Array()
	for word in pool:
		var architectures: Array = word.get("architecture_ids", [])
		if not architectures.is_empty() and not architectures.has(context.architecture_id):
			continue
		var multiplier := 1
		for tag in word.get("tags", []):
			if context.tags.has(tag):
				multiplier += lexicon.tag_bonus
		if context.preferred.has(word.id):
			multiplier += lexicon.theme_word_bonus
		candidates.append(word)
		weights.append(float(word.get("weight", 1)) * multiplier)
	return candidates[rng.rand_weighted(weights)]
