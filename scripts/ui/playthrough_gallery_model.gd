class_name PlaythroughGalleryModel
extends RefCounted


static func cards_for(category: String, slots: Array[Dictionary]) -> Array[Dictionary]:
	var cards: Array[Dictionary] = []
	if not PlaythroughCategory.is_persistent(category):
		return cards
	for slot in slots:
		var slot_category: Variant = slot.get("category", category)
		if not slot_category is String or slot_category != category or not _positive_integer(slot.get("slot_id")):
			continue
		var token: Variant = slot.get("token")
		if not token is String or token.strip_edges().is_empty():
			continue
		var card := slot.duplicate(true)
		card.category = category
		card.slot_id = int(slot.slot_id)
		card.token = token
		card.available = slot.get("available") is bool and slot.available
		card.order = int(slot.order) if _valid_order(slot.get("order")) else 0
		card.raid = int(slot.raid) if card.available and category == PlaythroughCategory.ADVENTURE and _positive_integer(slot.get("raid")) else 0
		var heroes: Array[String] = []
		var raw_heroes: Variant = slot.get("hero_ids", [])
		if raw_heroes is Array or raw_heroes is PackedStringArray:
			for hero_id in raw_heroes:
				if hero_id is String and not hero_id.is_empty():
					heroes.append(hero_id)
		card.hero_ids = heroes if card.available else []
		card.heading = heading(card)
		card.stage_text = stage_name(_text(slot, "stage")) if card.available else "Продолжение недоступно"
		card.location = _text(slot, "map_name") if card.available else ""
		if card.location == card.heading:
			card.location = ""
		card.saved_at = saved_at(card)
		cards.append(card)
	cards.sort_custom(_newest_first)
	return cards


static func _positive_integer(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value > 0 and ProgressSnapshotCodec._is_integer(value)


static func _valid_order(value: Variant) -> bool:
	return _positive_integer(value) and ProgressSaveStore._valid_save_order(value)


static func _text(entry: Dictionary, key: String) -> String:
	var value: Variant = entry.get(key, "")
	return value.strip_edges() if value is String else ""


static func heading(entry: Dictionary) -> String:
	var category: String = entry.get("category", "")
	var key := "expedition_name" if category == PlaythroughCategory.ADVENTURE else "campaign_name"
	for field in [key, "map_name"]:
		var title := _text(entry, field)
		if not title.is_empty():
			return title
	return "Сохранение" if entry.get("available") is bool and entry.available else "Недоступное сохранение"


static func stage_name(stage: String) -> String:
	match stage:
		ExpeditionState.HIRE: return "Наём героев"
		ExpeditionState.OFFERS: return "Формирование предложений"
		ExpeditionState.SELECTION: return "Выбор лабиринта"
		ExpeditionState.PREPARATION: return "Магазин и подготовка"
		ExpeditionState.EXPLORATION: return "Исследование"
		ExpeditionState.CREDIT: return "Зачёт прохождения"
		_: return ""


static func saved_at(entry: Dictionary) -> String:
	var order: Variant = entry.get("order")
	if not _valid_order(order):
		return ""
	var stamp := Time.get_datetime_dict_from_unix_time(floori(float(order) / 1000.0))
	return "%02d.%02d.%04d · %02d:%02d UTC" % [stamp.day, stamp.month, stamp.year, stamp.hour, stamp.minute]


static func _newest_first(a: Dictionary, b: Dictionary) -> bool:
	return a.slot_id < b.slot_id if a.order == b.order else a.order > b.order
