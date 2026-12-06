extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _rng(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng


func _word_ids(lexicon: AdventureNameLexicon) -> Dictionary:
	var result := {}
	for pool in [lexicon.places, lexicon.adjectives, lexicon.motifs, lexicon.locations]:
		for word in pool:
			result[word.id] = true
	return result


func _test_catalog() -> void:
	var ru := AdventureNameGenerator.lexicon_for("ru_RU")
	var en := AdventureNameGenerator.lexicon_for("en-US")
	assert(ru != null and en != null and ru.locale == "ru" and en.locale == "en")
	assert(AdventureNameGenerator.lexicon_for("missing") == ru)
	assert(_word_ids(ru) == _word_ids(en))
	for id in AdventureThemeCatalog.list_ids():
		var theme := AdventureThemeCatalog.definition(id)
		for word_id in theme.name_word_ids:
			assert(_word_ids(ru).has(word_id))
	var invalid := ru.duplicate(true) as AdventureNameLexicon
	invalid.adjectives[0].forms.erase("f")
	assert(not invalid.is_valid() and ru.is_valid())
	invalid = ru.duplicate(true) as AdventureNameLexicon
	invalid.templates[0].pattern = "{unknown} {place}"
	assert(not invalid.is_valid())
	invalid = ru.duplicate(true) as AdventureNameLexicon
	invalid.places[0].weight = 0
	assert(not invalid.is_valid())
	var path := "user://name_dictionary.tres"
	assert(ResourceSaver.save(ru, path) == OK)
	var restored := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as AdventureNameLexicon
	assert(restored != null and restored.is_valid() and restored.places == ru.places and restored.templates == ru.templates)


func _test_grammar() -> void:
	var lexicon := AdventureNameGenerator.lexicon_for("ru").duplicate(true) as AdventureNameLexicon
	lexicon.adjectives = [{"id": "adj_test", "forms": {"m": "древний", "f": "древняя", "n": "древнее", "pl": "древние"}}]
	var context := AdventureNameGenerator.context_for("catacombs", {})
	for entry in [["склеп", "m", "Древний склеп"], ["крипта", "f", "Древняя крипта"], ["подземелье", "n", "Древнее подземелье"], ["катакомбы", "pl", "Древние катакомбы"]]:
		lexicon.places = [{"id": "test_place", "text": entry[0], "agreement": entry[1]}]
		lexicon.templates = [{"pattern": "{adjective} {place}"}]
		assert(lexicon.is_valid())
		assert(AdventureNameGenerator.generate(lexicon, context, _rng(4), {}) == entry[2])
	lexicon.templates = [{"pattern": "{place} {motif}"}]
	lexicon.motifs = [{"id": "test_motif", "text": "забытого короля"}]
	assert(AdventureNameGenerator.generate(lexicon, context, _rng(4), {}) == "Катакомбы забытого короля")
	lexicon.templates = [{"pattern": "{place} {location}"}]
	lexicon.locations = [{"id": "test_location", "text": "старой крепости"}]
	assert(AdventureNameGenerator.generate(lexicon, context, _rng(4), {}) == "Катакомбы старой крепости")
	var used := {}
	var rng := _rng(13)
	for index in range(AdventureProfile.MAX_OFFER_COUNT):
		var generated := AdventureNameGenerator.generate(lexicon, context, rng, used)
		assert(not generated.is_empty() and not used.has(generated))
		used[generated] = true
	assert(used.has("Катакомбы старой крепости (32)"))
	print("Grammar: four agreements, three templates and exhausted dictionary OK")


func _test_weights() -> void:
	var lexicon := AdventureNameGenerator.lexicon_for("ru").duplicate(true) as AdventureNameLexicon
	lexicon.places = [{"id": "generic", "text": "подземелье", "agreement": "n"}]
	lexicon.templates = [{"pattern": "{adjective} {place}"}]
	lexicon.adjectives = [
		{"id": "adj_ancient", "forms": {"n": "древнее"}, "tags": ["ancient"]},
		{"id": "adj_ruined", "forms": {"n": "разрушенное"}, "tags": ["ruined"]},
		{"id": "adj_neutral", "forms": {"n": "мрачное"}},
		{"id": "adj_burrow", "forms": {"n": "глубокое"}, "architecture_ids": ["burrows"], "tags": ["burrows"]},
	]
	assert(lexicon.is_valid())
	var stone := AdventureNameGenerator.context_for("catacombs", {"floor_style_id": "crypt_floor", "wall_style_id": "stone_walls"})
	var ruined := AdventureNameGenerator.context_for("catacombs", {"floor_style_id": "small_cobblestone", "wall_style_id": "ruined_walls"})
	assert(stone.tags.has("ancient") and not stone.tags.has("ruined") and ruined.tags.has("ruined") and not ruined.tags.has("ancient"))
	var a := {}
	var b := {}
	var arng := _rng(58)
	var brng := _rng(58)
	for index in range(600):
		var first := AdventureNameGenerator.generate(lexicon, stone, arng, {})
		var second := AdventureNameGenerator.generate(lexicon, ruined, brng, {})
		a[first] = a.get(first, 0) + 1
		b[second] = b.get(second, 0) + 1
	assert(a.size() == 3 and b.size() == 3)
	assert(a["Древнее подземелье"] > b["Древнее подземелье"])
	assert(b["Разрушенное подземелье"] > a["Разрушенное подземелье"])
	# Смена названия ассета не должна влиять на смысловые признаки.
	var original := TerrainStyleCatalog.definition("ruined_walls")
	var changed := original.duplicate() as TerrainStyleDefinition
	changed.display_name = "Another language"
	var cache: Dictionary = ResourceCatalog._resources_by_directory[TerrainStyleCatalog.DIRECTORY]
	cache[original.style_id] = changed
	assert(AdventureNameGenerator.context_for("catacombs", {"floor_style_id": "small_cobblestone", "wall_style_id": "ruined_walls"}) == ruined)
	cache[original.style_id] = original
	var preferred := AdventureNameGenerator.context_for("catacombs", {"theme_id": "ruined_dungeon"})
	assert(preferred.preferred.has("broken_crown") and preferred.tags.has("ruined"))
	print("Material weighting: ", a, " vs ", b)


func _test_offers() -> void:
	var profile := AdventureProfile.default_profile().offer_profile.duplicate() as AdventureOfferProfile
	var request := {"seed": "9007199254740993", "count": AdventureProfile.MAX_OFFER_COUNT, "min_size": [8, 8], "max_size": [12, 12]}
	seed(42)
	var expected := randi()
	seed(42)
	var ru := AdventureOfferParameters.choose(request, profile)
	assert(ru.size() == request.count and ru == AdventureOfferParameters.choose(request, profile))
	assert(randi() == expected)
	profile.name_locale = "en_US"
	var en := AdventureOfferParameters.choose(request, profile)
	assert(en.size() == ru.size())
	var names := {}
	var english_names := {}
	for index in range(ru.size()):
		var first: Dictionary = ru[index].duplicate(true)
		var second: Dictionary = en[index].duplicate(true)
		assert(not names.has(first.name) and not english_names.has(second.name))
		assert(first.name != second.name and not first.name.contains("{") and not second.name.contains("{"))
		names[first.name] = true
		english_names[second.name] = true
		first.erase("name")
		second.erase("name")
		assert(first == second)
	var saved: Variant = JSON.parse_string(JSON.stringify(ru, "", true, true))
	assert(AdventureOfferParameters.restore(request, saved) == ru)
	var legacy_request := request.duplicate(true)
	legacy_request.variants = ru.duplicate(true)
	legacy_request.variants[0].erase("name")
	var state := ExpeditionState.create(73)
	var job := AdventureGeometryAdapter.prepare(legacy_request, state.expedition_id, 1, 1)
	assert(not job.is_empty() and job.inputs[0].name == AdventureOfferParameters.legacy_names_for_request(request)[0])
	assert(job.inputs[1].name == ru[1].name)
	print("Russian sample: ", names.keys().slice(0, 10))
	print("English sample: ", english_names.keys().slice(0, 10))


func _run() -> void:
	_test_catalog()
	_test_grammar()
	_test_weights()
	_test_offers()
	print("Adventure naming OK")
	quit()
