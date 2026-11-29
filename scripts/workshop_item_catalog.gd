class_name WorkshopItemCatalog
extends RefCounted

const ALL := "all"
const CONSUMABLES := "consumables"
const OTHER := "other"
const NAME := "name"
const WEAPON_ALL := 0
const WEAPON_ONE_HANDED := 1
const WEAPON_TWO_HANDED := 2
const WEAPON_RANGED := 3
const SLOT_CATEGORIES := {
	ItemDefinition.EquipmentSlot.WEAPON: "Оружие",
	ItemDefinition.EquipmentSlot.SHIELD: "Щиты",
	ItemDefinition.EquipmentSlot.HEAD: "Шлемы",
	ItemDefinition.EquipmentSlot.BODY: "Броня",
	ItemDefinition.EquipmentSlot.GLOVES: "Перчатки",
	ItemDefinition.EquipmentSlot.BOOTS: "Обувь",
	ItemDefinition.EquipmentSlot.BELT: "Пояса",
	ItemDefinition.EquipmentSlot.NECK: "Амулеты",
	ItemDefinition.EquipmentSlot.RING: "Кольца",
}

var items: Array[ItemDefinition] = []
var _search_names: Dictionary = {}
var _tooltips: Dictionary = {}


func load_items() -> void:
	items.clear()
	_search_names.clear()
	_tooltips.clear()
	for id in ItemCatalog.all_ids():
		var item := ItemCatalog.get_item(id)
		if item == null:
			continue
		items.append(item)
		_search_names[item.item_id] = _normalize(item.display_name)
		_tooltips[item.item_id] = item.display_name + "\n" + item.get_description()


static func categories() -> Dictionary:
	var result := {ALL: "Все"}
	for slot in SLOT_CATEGORIES:
		result[slot_category(slot)] = SLOT_CATEGORIES[slot]
	result[CONSUMABLES] = "Зелья"
	result[OTHER] = "Прочее"
	return result


static func slot_category(slot: int) -> String:
	return "slot_%d" % slot


static func category_for(item: ItemDefinition) -> String:
	if item.category == ItemDefinition.Category.EQUIPMENT and SLOT_CATEGORIES.has(item.equipment_slot):
		return slot_category(item.equipment_slot)
	if item.category == ItemDefinition.Category.CONSUMABLE:
		return CONSUMABLES
	return OTHER


static func _normalize(value: String) -> String:
	return value.to_lower().replace("ё", "е").strip_edges()


func tooltip(item: ItemDefinition) -> String:
	return str(_tooltips.get(item.item_id, ""))


func matching(category: String, weapon_filter: int, query: String) -> Array[ItemDefinition]:
	var result: Array[ItemDefinition] = []
	var words := _normalize(query).split(" ", false)
	for item in items:
		if category != ALL and category_for(item) != category:
			continue
		if category == slot_category(ItemDefinition.EquipmentSlot.WEAPON):
			if weapon_filter == WEAPON_ONE_HANDED and (item.two_handed or item.weapon_kind == ItemDefinition.WeaponKind.RANGED):
				continue
			if weapon_filter == WEAPON_TWO_HANDED and (not item.two_handed or item.weapon_kind == ItemDefinition.WeaponKind.RANGED):
				continue
			if weapon_filter == WEAPON_RANGED and item.weapon_kind != ItemDefinition.WeaponKind.RANGED:
				continue
		var matches := true
		for word in words:
			if not str(_search_names.get(item.item_id, "")).contains(word):
				matches = false
				break
		if matches:
			result.append(item)
	return result


func sort_choices(category: String, weapon_filter: int) -> Dictionary:
	var result := {NAME: "Название"}
	if not category.begins_with("slot_"):
		return result
	var fields := CharacterStats.EQUIPMENT_LABELS.duplicate()
	if category == slot_category(ItemDefinition.EquipmentSlot.WEAPON):
		fields["weapon_damage"] = "Урон оружия"
	elif category == slot_category(ItemDefinition.EquipmentSlot.SHIELD):
		fields["defense_bonus"] = "Блок"
	fields["max_durability"] = "Прочность"
	var candidates := matching(category, weapon_filter, "")
	for field in fields:
		for item in candidates:
			if ItemMagicCatalog.effective_value(item, null, field) != 0:
				result[field] = str(fields[field]) + " ↓"
				break
	return result


static func sort_items(result: Array[ItemDefinition], field: String) -> void:
	result.sort_custom(func(a: ItemDefinition, b: ItemDefinition) -> bool:
		if field != NAME:
			var av := ItemMagicCatalog.effective_value(a, null, field)
			var bv := ItemMagicCatalog.effective_value(b, null, field)
			if av != bv:
				return av > bv
		var order := a.display_name.naturalnocasecmp_to(b.display_name)
		return order < 0 if order != 0 else a.item_id < b.item_id
	)
