class_name MonsterPaletteButton
extends Button

var definition: MonsterDefinition
var _cached_revision: int = -1
var _cached_definition: MonsterDefinition
var _cached_detail: String = ""


func _get_tooltip(_at_position: Vector2) -> String:
	if definition == null:
		return tooltip_text
	var title := definition.display_name + "\n"
	if definition.variant_base_donor_ids.is_empty() or definition.variant_resolved:
		return title + "Здоровье: %d · Сила: %d · Ловкость: %d" % [definition.max_health, definition.strength, definition.agility]
	var revision := ResourceCatalog.content_revision()
	if _cached_revision != revision or _cached_definition != definition:
		var started := Time.get_ticks_usec()
		var stats := MonsterVariantFactory.bounds(definition)
		_cached_detail = "Здоровье: %d–%d · Сила: %d–%d · Ловкость: %d–%d" % [stats.min_health, stats.max_health, stats.min_strength, stats.max_strength, stats.min_agility, stats.max_agility]
		_cached_definition = definition
		_cached_revision = revision
		if OS.is_debug_build():
			print("[EditorPerf] monster tooltip bounds (%s): %.2f ms" % [definition.monster_id, float(Time.get_ticks_usec() - started) / 1000.0])
	return title + _cached_detail
