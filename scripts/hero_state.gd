class_name HeroState
extends RefCounted

const EQUIPMENT_HEALTH_VERSION: int = 1

## Характеристики одного героя в рамках игрового прохождения.

var definition: HeroDefinition
var instance_id: String = PlaythroughIdentity.create("hero_")
var formation_slot: int = -1
var experience: int:
	get:
		return _experience
var _experience: int = 0
var max_health: int = 0
var health: int = 0
var _energy: int = 0
var energy: int:
	get:
		return _energy
	set(value):
		_energy = clampi(value, 0, effective_max_energy()) if definition != null else maxi(value, 0)
var strength: int = 0
var agility: int = 0
var perception: int = 0
var known_traps_by_map: Dictionary = {}
var base_defense: int = 0
var defense: int = 0
## Общие способности, изученные в ходе приключения (не меняют HeroDefinition).
var learned_ability_ids: Array[String] = []
## Подготовленный арсенал героя для следующих сражений.
## Пустые слоты сохраняются на месте. Данные принадлежат экземпляру героя.
var saved_action_slots: Array[String] = []
## Будущие артефакты и эффекты смогут изменять число доступных слотов.
var bonus_action_slots: int = 0
var personal_armament: PersonalArmamentState:
	get:
		return _personal_armament
var _personal_armament: PersonalArmamentState
var equipped_accessories: Dictionary = {}
var equipped_instance_ids: Dictionary = {}
var item_instances: Dictionary = {}
var prepared_potions: Array[String] = []

# Временные эффекты принадлежат прохождению, а не карте или ресурсам предметов.
var strength_bonus: int = 0
var strength_phases: int = 0
var vitality_percent: int = 0
var vitality_phases: int = 0
var vision_bonus: int = 0
var vision_phases: int = 0
## Активные состояния героя; боевой снимок использует тот же формат.
var overworld_statuses: Dictionary = {}
var _potion_phase_progress: int = 0



func _init(hero_definition: HeroDefinition = null) -> void:
	definition = hero_definition if hero_definition != null else HeroCatalog.get_hero(HeroCatalog.DEFAULT_HERO_ID)
	assert(definition != null and definition.validation_error().is_empty(), "Герою необходимо личное вооружение")
	_personal_armament = PersonalArmamentState.new(definition.personal_armament)
	max_health = definition.max_health
	health = max_health
	energy = definition.max_energy
	strength = definition.strength
	agility = definition.agility
	perception = definition.perception
	base_defense = definition.base_defense
	_recalculate_equipment_stats()
	for ability_id in definition.personal_ability_ids:
		if saved_action_slots.size() >= action_slot_capacity():
			break
		if can_select_action(ability_id) and not saved_action_slots.has(ability_id):
			saved_action_slots.append(ability_id)


func award_experience(amount: int) -> int:
	if health <= 0 or amount <= 0 or amount > 9223372036854775807 - _experience:
		return 0
	_experience += amount
	return amount


func melee_attack_value() -> float:
	return float(CharacterStats.hero_values(self)["melee_power"])


func ranged_attack_value() -> float:
	return float(CharacterStats.hero_values(self)["ranged_power"])


func melee_attack() -> int:
	return int(CharacterStats.hero_values(self)["melee_attack"])


func ranged_attack() -> int:
	return int(CharacterStats.hero_values(self)["ranged_attack"])


func action_slot_capacity() -> int:
	return CharacterStats.hero_action_slot_capacity(self, equipment_bonus("action_slot_bonus"))


static func potion_capacity_for_belt(item: ItemDefinition, instance: ItemInstance) -> int:
	if not EquipmentSlotRules.accepts("belt", item) or instance == null or instance.item_id != item.item_id or ItemDurabilityService.is_broken(instance, item):
		return 0
	return maxi(ItemMagicCatalog.effective_value(item, instance, "potion_slot_bonus"), 0)


func potion_slot_capacity() -> int:
	var item := ItemCatalog.get_item(EquipmentSlotRules.equipped_item_id(self, "belt"))
	var instance := item_instances.get(EquipmentSlotRules.equipped_instance_id(self, "belt")) as ItemInstance
	return potion_capacity_for_belt(item, instance)


func prepared_potion_id(index: int) -> String:
	return prepared_potions[index] if index >= 0 and index < prepared_potions.size() else ""


func active_prepared_potion_id(index: int) -> String:
	return prepared_potion_id(index) if index >= 0 and index < potion_slot_capacity() else ""


static func trim_prepared_potions(slots: Array[String]) -> void:
	while not slots.is_empty() and slots[-1].is_empty():
		slots.pop_back()


func can_select_action(ability_id: String) -> bool:
	if definition == null or definition.is_personal_ability_locked(ability_id) or not AbilityCatalog.uses_hero_action_slot(ability_id):
		return false
	return ability_id in definition.personal_ability_ids or ability_id in learned_ability_ids


func _normalized_saved_action_slots() -> Array[String]:
	var result: Array[String] = []
	for index in range(mini(saved_action_slots.size(), BattleChainPlanner.MAX_HERO_ACTIONS)):
		var id: String = saved_action_slots[index]
		result.append(id if can_select_action(id) and not result.has(id) else "")
	return result


func get_saved_action_slots() -> Array[String]:
	var result := _normalized_saved_action_slots()
	var capacity := action_slot_capacity()
	result = result.slice(0, capacity)
	while result.size() < capacity:
		result.append("")
	return result


func save_action_slots(slots: Array[String]) -> bool:
	if slots.size() != action_slot_capacity():
		return false
	var seen: Array[String] = []
	for ability_id in slots:
		if ability_id.is_empty():
			continue
		if not can_select_action(ability_id) or seen.has(ability_id):
			return false
		seen.append(ability_id)
	var saved := slots.duplicate()
	for id in _normalized_saved_action_slots().slice(slots.size()):
		saved.append(id if not saved.has(id) else "")
	saved_action_slots = saved
	return true


## Постоянная защита складывается из базовой брони и снаряжения.
func _recalculate_equipment_stats() -> void:
	defense = CharacterStats.hero_base_defense(self)
	energy = energy


func critical_equipment() -> Array[Dictionary]:
	return ItemDurabilityService.critical_equipment(self)


func equipment_bonus(property_name: String) -> int:
	return CharacterStats.equipment_bonus(self, property_name)


func has_migrated_equipment_affix(field: String = "") -> bool:
	for instance_id in equipped_instance_ids.values():
		var instance := item_instances.get(instance_id) as ItemInstance
		if instance != null and not instance.migrated_affix_fields.is_empty() and (field.is_empty() or field in instance.migrated_affix_fields):
			return true
	return false


func effective_strength() -> int:
	return int(CharacterStats.hero_values(self)["strength"])


func effective_agility() -> int:
	return int(CharacterStats.hero_values(self)["agility"])


func effective_perception() -> int:
	return int(CharacterStats.hero_values(self)["perception"])


func effective_poison_resistance_percent() -> int:
	return int(CharacterStats.hero_values(self)["poison_resistance_percent"])


func effective_max_health() -> int:
	return CharacterStats.hero_max_health(self)


func effective_max_energy() -> int:
	return CharacterStats.hero_max_energy(self)


## Лечит не выше максимума, возвращает фактически восстановленное здоровье.
func restore_health(amount: int) -> int:
	var restored: int = mini(maxi(amount, 0), maxi(effective_max_health() - health, 0))
	health += restored
	return restored


func take_damage(incoming: int, apply_passive_armor: bool = true) -> int:
	var remaining: int = maxi(incoming, 0)
	if apply_passive_armor:
		remaining -= BattleMath.passive_armor_absorption(remaining, int(CharacterStats.hero_values(self)["defense"]))
	if vitality_phases > 0 and vitality_percent > 0 and remaining > 0:
		remaining = maxi(1, int(float(remaining) * float(100 - vitality_percent) / 100.0))
	health = maxi(health - remaining, 0)
	return remaining


## Эффекты повторного зелья обновляют силу/длительность, а не складывают значения.
func apply_potion(item: ItemDefinition) -> Dictionary:
	if item == null or item.category != ItemDefinition.Category.CONSUMABLE:
		return {"used": false, "message": "Предмет нельзя использовать."}
	match item.consumable_effect:
		ItemDefinition.ConsumableEffect.HEAL, ItemDefinition.ConsumableEffect.NONE:
			if item.healing_amount <= 0:
				return {"used": false, "message": "Предмет нельзя использовать."}
			if health >= effective_max_health():
				return {"used": false, "message": "Здоровье уже полное."}
			var healed := restore_health(item.healing_amount)
			return {"used": healed > 0, "message": "+%d HP" % healed}
		ItemDefinition.ConsumableEffect.ENERGY:
			if definition == null or energy >= effective_max_energy():
				return {"used": false, "message": "Энергия уже полная."}
			var previous := energy
			energy += item.effective_consumable_value()
			var restored := energy - previous
			return {"used": restored > 0, "message": "+%d Энергии" % restored}
		ItemDefinition.ConsumableEffect.ATTACK:
			strength_bonus = maxi(strength_bonus, item.effective_consumable_value())
			strength_phases = maxi(strength_phases, item.effect_duration_phases)
			_recalculate_equipment_stats()
			return {"used": true, "message": "Атака +%d (%d фаз)" % [strength_bonus, strength_phases]}
		ItemDefinition.ConsumableEffect.RESIST:
			vitality_percent = maxi(vitality_percent, item.effective_consumable_value())
			vitality_phases = maxi(vitality_phases, item.effect_duration_phases)
			return {"used": true, "message": "Получаемый урон −%d%% (%d фаз)" % [vitality_percent, vitality_phases]}
		ItemDefinition.ConsumableEffect.VISION:
			vision_bonus = maxi(vision_bonus, item.effective_consumable_value())
			vision_phases = maxi(vision_phases, item.effect_duration_phases)
			return {"used": true, "message": "Обзор +%d (%d фаз)" % [vision_bonus, vision_phases]}
	return {"used": false, "message": "Предмет нельзя использовать."}


func exploration_phase_length() -> int:
	return action_slot_capacity() + 1


func advance_effects() -> void:
	_potion_phase_progress += 1
	if _potion_phase_progress >= exploration_phase_length():
		_potion_phase_progress = 0
		advance_phase_effects()


func advance_phase_effects(applied_consumable: int = ItemDefinition.ConsumableEffect.NONE) -> void:
	if strength_phases > 0 and applied_consumable != ItemDefinition.ConsumableEffect.ATTACK:
		strength_phases -= 1
		if strength_phases == 0:
			strength_bonus = 0
			_recalculate_equipment_stats()
	if vitality_phases > 0 and applied_consumable != ItemDefinition.ConsumableEffect.RESIST:
		vitality_phases -= 1
		if vitality_phases == 0:
			vitality_percent = 0
	if vision_phases > 0 and applied_consumable != ItemDefinition.ConsumableEffect.VISION:
		vision_phases -= 1
		if vision_phases == 0:
			vision_bonus = 0


func has_vision_effect() -> bool:
	return vision_phases > 0 and vision_bonus > 0


func apply_overworld_status(status_id: String, label: String, damage: int, ticks: int, interval_steps: int) -> bool:
	return apply_overworld_status_range(status_id, label, DamageRange.fixed(damage), ticks, interval_steps)


func apply_overworld_status_range(status_id: String, label: String, damage: DamageRange, ticks: int, interval_steps: int) -> bool:
	var clean_id := status_id.strip_edges()
	if clean_id.is_empty() or damage == null or not damage.validation_error().is_empty() or damage.maximum <= 0 or ticks <= 0 or interval_steps <= 0:
		return false
	var current: Dictionary = overworld_statuses.get(clean_id, {})
	var effect := AbilityEffectDefinition.new()
	effect.kind = AbilityEffectDefinition.Kind.APPLY_STATUS
	effect.status_id = clean_id
	effect.status_clock = AbilityEffectDefinition.Clock.OWNER_PHASE
	effect.duration_ticks = maxi(ticks, int(current.get("ticks", 0)))
	var current_range := BattleStatusRules.tick_range(current)
	effect.tick_damage_range = DamageRange.between(maxi(damage.minimum, current_range.minimum), maxi(damage.maximum, current_range.maximum))
	BattleStatusRules.apply(overworld_statuses, effect, -1, false)
	var status: Dictionary = overworld_statuses[clean_id]
	status["label"] = label if not label.strip_edges().is_empty() else clean_id
	status["interval_steps"] = interval_steps
	status["steps_until_tick"] = mini(int(current.get("steps_until_tick", interval_steps)), interval_steps)
	return true


func reset_exploration_phase() -> void:
	_potion_phase_progress = 0
	for status_id in overworld_statuses:
		var status: Dictionary = overworld_statuses[status_id]
		status["steps_until_tick"] = int(status.get("interval_steps", exploration_phase_length()))
		status["applied_tick"] = -1
		status["skip_partial_phase"] = false
		var instances: Array = status.get("instance_ticks", [])
		for instance in instances:
			instance["applied_tick"] = -1
			instance["skip_partial_phase"] = false


func advance_overworld_statuses(rng: RandomNumberGenerator = null) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	for status_id in overworld_statuses.keys():
		var status: Dictionary = overworld_statuses[status_id]
		var clock: int = int(status.get("clock", AbilityEffectDefinition.Clock.OWNER_PHASE))
		if clock == AbilityEffectDefinition.Clock.INCOMING_ATTACK:
			continue
		var interval: int = maxi(int(status.get("interval_steps", exploration_phase_length())), 1)
		status["steps_until_tick"] = int(status.get("steps_until_tick", interval)) - 1
		if int(status["steps_until_tick"]) > 0:
			continue
		var single: Dictionary = {status_id: status}
		for entry in BattleStatusRules.ticking_entries(single, clock, rng):
			var before: int = health
			health = maxi(health - int(entry["damage"]), 0)
			events.append({"status_id": str(status_id), "label": str(status.get("label", status_id)),
				"damage": before - health, "ticks_remaining": maxi(int(status.get("ticks", 0)) - 1, 0)})
		var old_limit: int = effective_max_health()
		BattleStatusRules.advance(single, clock)
		if single.has(status_id):
			var updated: Dictionary = single[status_id]
			updated["steps_until_tick"] = interval
			overworld_statuses[status_id] = updated
		else:
			overworld_statuses.erase(status_id)
		var new_limit: int = effective_max_health()
		if new_limit > old_limit and health > 0:
			health = mini(health + new_limit - old_limit, new_limit)
		if health <= 0:
			break
	return events


func active_effects_summary() -> String:
	var parts: Array[String] = []
	if strength_phases > 0:
		parts.append("Сила +%d · %d ф." % [strength_bonus, strength_phases])
	if vitality_phases > 0:
		parts.append("Живучесть %d%% · %d ф." % [vitality_percent, vitality_phases])
	if vision_phases > 0:
		parts.append("Всевиденье +%d · %d ф." % [vision_bonus, vision_phases])
	for status_id in overworld_statuses:
		var status: Dictionary = overworld_statuses[status_id]
		parts.append("%s · %s" % [str(status.get("label", status_id)), BattleStatusRules.describe(status)])
	return "  |  ".join(parts)


## Отдельный боевой снимок, чтобы вычисления не меняли героя прохождения.
## Ресурс HeroDefinition остаётся общим и неизменяемым.
func copy_for_battle() -> HeroState:
	var copy := HeroState.new(definition)
	copy.max_health = max_health
	copy.health = health
	copy._experience = _experience
	copy.strength = strength
	copy.agility = agility
	copy.perception = perception
	copy.base_defense = base_defense
	copy.defense = defense
	copy.instance_id = instance_id
	copy.formation_slot = formation_slot
	copy._personal_armament = personal_armament.copy()
	copy.learned_ability_ids = learned_ability_ids.duplicate()
	copy.saved_action_slots = _normalized_saved_action_slots()
	copy.bonus_action_slots = bonus_action_slots
	copy.equipped_accessories = equipped_accessories.duplicate(true)
	copy.equipped_instance_ids = equipped_instance_ids.duplicate(true)
	copy.item_instances = item_instances
	copy.prepared_potions = prepared_potions.duplicate()
	copy.energy = energy
	copy.strength_bonus = strength_bonus
	copy.strength_phases = strength_phases
	copy.vitality_percent = vitality_percent
	copy.vitality_phases = vitality_phases
	copy.vision_bonus = vision_bonus
	copy.vision_phases = vision_phases
	copy.overworld_statuses = overworld_statuses.duplicate(true)
	copy.reset_exploration_phase()
	return copy


func copy_for_forecast() -> HeroState:
	var copy := copy_for_battle()
	copy.overworld_statuses = overworld_statuses.duplicate(true)
	copy._potion_phase_progress = _potion_phase_progress
	copy.known_traps_by_map = known_traps_by_map.duplicate(true)
	return copy


## Переносим из боя только изменяемые боевые поля. Золото, изученные
## предметы и остальные данные GameSession не должны перезаписываться.
func apply_battle_result(snapshot: HeroState) -> void:
	if snapshot == null:
		return
	health = snapshot.health
	equipped_accessories = snapshot.equipped_accessories.duplicate(true)
	equipped_instance_ids = snapshot.equipped_instance_ids.duplicate(true)
	energy = snapshot.energy
	strength_bonus = snapshot.strength_bonus
	strength_phases = snapshot.strength_phases
	vitality_percent = snapshot.vitality_percent
	vitality_phases = snapshot.vitality_phases
	vision_bonus = snapshot.vision_bonus
	vision_phases = snapshot.vision_phases
	overworld_statuses = snapshot.overworld_statuses.duplicate(true)
	reset_exploration_phase()
	_recalculate_equipment_stats()
	health = mini(health, effective_max_health())


func to_snapshot() -> Dictionary:
	return {
		"hero_id": definition.hero_id,
		"instance_id": instance_id,
		"formation_slot": formation_slot,
		"personal_armament": personal_armament.to_snapshot(),
		"max_health": max_health,
		"health": health,
		"equipment_health_version": EQUIPMENT_HEALTH_VERSION,
		"energy": energy,
		"experience": str(experience),
		"strength": strength,
		"agility": agility,
		"perception": perception,
		"known_traps_by_map": known_traps_by_map.duplicate(true),
		"base_defense": base_defense,
		"learned_ability_ids": learned_ability_ids.duplicate(),
		"saved_action_slots": _normalized_saved_action_slots(),
		"bonus_action_slots": bonus_action_slots,
		"equipped_accessories": equipped_accessories.duplicate(true),
		"equipped_instance_ids": equipped_instance_ids.duplicate(true),
		"prepared_potions": prepared_potions.duplicate(),
		"strength_bonus": strength_bonus,
		"strength_phases": strength_phases,
		"vitality_percent": vitality_percent,
		"vitality_phases": vitality_phases,
		"vision_bonus": vision_bonus,
		"vision_phases": vision_phases,
		"overworld_statuses": overworld_statuses.duplicate(true),
		"potion_phase_progress": _potion_phase_progress
	}


static func can_clamp_legacy_equipment_health(data: Dictionary) -> bool:
	if int(data.get("equipment_health_version", 0)) >= EQUIPMENT_HEALTH_VERSION:
		return false
	var equipment: Variant = data.get("equipped_accessories", {})
	if not equipment is Dictionary:
		return false
	for slot in EquipmentSlotRules.SLOT_IDS:
		var old_id: String = str(equipment.get(slot, ""))
		if not old_id.is_empty() and (EquipmentSlotRules.accepts(slot, ItemCatalog.get_item(old_id)) or (slot == "head" and ItemCatalog.RETIRED_ITEM_IDS.has(old_id))):
			return true
	return false


static func from_snapshot(data: Dictionary) -> HeroState:
	data = ProgressSnapshotCodec.migrate_character_ids(data)
	if data.has("equipment_health_version") and (not ProgressSnapshotCodec._is_integer(data.equipment_health_version) or int(data.equipment_health_version) not in [0, EQUIPMENT_HEALTH_VERSION]):
		return null
	for key in ["equipped_weapon_id", "equipped_shield_id"]:
		var old_item: Variant = data.get(key, "")
		if not old_item is String or (not old_item.is_empty() and not ItemCatalog.RETIRED_ARMAMENT_IDS.has(old_item)):
			return null
	var hero_id: String = str(data.get("hero_id", ""))
	if not HeroCatalog.has(hero_id):
		return null
	var required_numbers: Array[String] = [
		"max_health", "health", "strength", "agility", "base_defense",
		"bonus_action_slots", "strength_bonus", "strength_phases", "vitality_percent",
		"vitality_phases", "vision_bonus", "vision_phases", "potion_phase_progress"
	]
	for key in required_numbers:
		if not data.has(key) or typeof(data[key]) not in [TYPE_INT, TYPE_FLOAT]:
			return null
		if int(data[key]) != float(data[key]):
			return null
	if data.has("perception") and (typeof(data["perception"]) not in [TYPE_INT, TYPE_FLOAT] or float(data["perception"]) != float(int(data["perception"])) or int(data["perception"]) < 0):
		return null
	if int(data["max_health"]) <= 0 or int(data["health"]) < 0:
		return null
	if (data.has("gold") and ((typeof(data["gold"]) not in [TYPE_INT, TYPE_FLOAT] or float(data["gold"]) != float(int(data["gold"]))) or int(data["gold"]) < 0)) or int(data["strength_phases"]) < 0 or int(data["vitality_phases"]) < 0 or int(data["vision_phases"]) < 0:
		return null
	if int(data["bonus_action_slots"]) < 0 or int(data["potion_phase_progress"]) < 0:
		return null
	if not (data.get("learned_ability_ids") is Array) or not (data.get("saved_action_slots") is Array):
		return null
	if not (data.get("equipped_accessories") is Dictionary):
		return null
	if not (data.get("overworld_statuses") is Dictionary):
		return null
	var trap_knowledge: Variant = data.get("known_traps_by_map", {})
	if not (trap_knowledge is Dictionary):
		return null
	for map_id in trap_knowledge:
		if typeof(map_id) != TYPE_STRING or str(map_id).is_empty() or not (trap_knowledge[map_id] is Dictionary):
			return null
		for trap_id in trap_knowledge[map_id]:
			if typeof(trap_id) != TYPE_STRING or str(trap_id).is_empty() or typeof(trap_knowledge[map_id][trap_id]) != TYPE_BOOL or not trap_knowledge[map_id][trap_id]:
				return null
	var saved_experience: Variant = data.get("experience", "0")
	if not ProgressSnapshotCodec.valid_integer_text(saved_experience) or int(saved_experience) < 0:
		return null
	var result := HeroState.new(HeroCatalog.get_hero(hero_id))
	result._experience = int(saved_experience)
	var saved_slot: Variant = data.get("formation_slot", -1)
	if not ProgressSnapshotCodec._is_integer(saved_slot) or int(saved_slot) < -1 or int(saved_slot) >= HeroPartyRules.MAX_PARTY_SIZE:
		return null
	result.formation_slot = int(saved_slot)
	if data.has("personal_armament"):
		if not (data["personal_armament"] is Dictionary):
			return null
		var armament_data: Dictionary = data["personal_armament"]
		if not armament_data.is_empty() and not result.personal_armament.restore_snapshot(armament_data):
			return null
	result.known_traps_by_map = trap_knowledge.duplicate(true)
	result.max_health = int(data["max_health"])
	result.health = int(data["health"])
	if data.has("energy"):
		if typeof(data["energy"]) not in [TYPE_INT, TYPE_FLOAT] or float(data["energy"]) != float(int(data["energy"])):
			return null
	result.strength = int(data["strength"])
	result.agility = int(data["agility"])
	result.perception = int(data.get("perception", result.definition.perception))
	result.base_defense = int(data["base_defense"])
	if data.has("instance_id"):
		if not PlaythroughIdentity.is_valid(data["instance_id"], "hero_"):
			return null
		result.instance_id = data["instance_id"]
	result.bonus_action_slots = int(data["bonus_action_slots"])
	var learned: Array[String] = []
	for learned_id_raw in data["learned_ability_ids"]:
		if learned_id_raw in ["rest", "wait"]:
			continue
		if typeof(learned_id_raw) != TYPE_STRING or str(learned_id_raw).is_empty() or AbilityCatalog.get_ability(str(learned_id_raw)) == null or learned.has(str(learned_id_raw)):
			return null
		learned.append(str(learned_id_raw))
	result.learned_ability_ids = learned
	var prepared: Array[String] = []
	for action_id_raw in data["saved_action_slots"]:
		if typeof(action_id_raw) != TYPE_STRING:
			return null
		prepared.append(str(action_id_raw))
	result.saved_action_slots = prepared
	result.saved_action_slots = result._normalized_saved_action_slots()
	var accessories: Dictionary = data["equipped_accessories"].duplicate(true)
	for slot in ["main_hand", "off_hand"]:
		if accessories.has(slot):
			if accessories[slot] != "" and not ItemCatalog.RETIRED_ARMAMENT_IDS.has(accessories[slot]):
				return null
			accessories.erase(slot)
	var retired_slots: Array[String] = []
	for raw_slot in accessories.keys():
		var slot_id: String = str(raw_slot)
		var accessory_item_id: String = str(accessories[raw_slot])
		if slot_id not in EquipmentSlotRules.SLOT_IDS:
			return null
		if ItemCatalog.RETIRED_ITEM_IDS.has(accessory_item_id):
			retired_slots.append(slot_id)
			accessories.erase(raw_slot)
			continue
		if not accessory_item_id.is_empty() and not EquipmentSlotRules.accepts(slot_id, ItemCatalog.get_item(accessory_item_id)):
			return null
	result.equipped_accessories = accessories.duplicate(true)
	if data.has("equipped_instance_ids"):
		if not (data["equipped_instance_ids"] is Dictionary):
			return null
		for slot in data["equipped_instance_ids"]:
			if typeof(slot) != TYPE_STRING or typeof(data["equipped_instance_ids"][slot]) != TYPE_STRING:
				return null
			if str(data["equipped_instance_ids"][slot]).is_empty():
				return null
			if slot in ["main_hand", "off_hand"] or slot in retired_slots:
				continue
			if not EquipmentSlotRules.SLOT_IDS.has(slot):
				return null
			result.equipped_instance_ids[slot] = data["equipped_instance_ids"][slot]
	var saved_potions: Variant = data.get("prepared_potions", [])
	if not saved_potions is Array:
		return null
	for item_id in saved_potions:
		if not item_id is String or (not item_id.is_empty() and not GameSession.is_preparable_potion(ItemCatalog.get_item(item_id))):
			return null
		result.prepared_potions.append(item_id)
	trim_prepared_potions(result.prepared_potions)
	result.strength_bonus = int(data["strength_bonus"])
	result.strength_phases = int(data["strength_phases"])
	result.vitality_percent = int(data["vitality_percent"])
	result.vitality_phases = int(data["vitality_phases"])
	result.vision_bonus = int(data["vision_bonus"])
	result.vision_phases = int(data["vision_phases"])
	var statuses: Dictionary = data["overworld_statuses"]
	for status_id in statuses:
		if typeof(status_id) != TYPE_STRING or not (statuses[status_id] is Dictionary):
			return null
	result.overworld_statuses = statuses.duplicate(true)
	for status in result.overworld_statuses.values():
		if int(status.get("clock", -1)) == 6:
			status["clock"] = AbilityEffectDefinition.Clock.OWNER_PHASE
	result._potion_phase_progress = int(data["potion_phase_progress"])
	result._recalculate_equipment_stats()
	if data.has("energy"):
		if result.equipped_instance_ids.is_empty():
			result.energy = int(data["energy"])
		else:
			result._energy = maxi(int(data["energy"]), 0)
	if result.health > result.effective_max_health() and result.equipped_instance_ids.is_empty():
		if not can_clamp_legacy_equipment_health(data):
			return null
		result.health = result.effective_max_health()
	return result
