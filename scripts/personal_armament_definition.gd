class_name PersonalArmamentDefinition
extends Resource

enum PhysicalSource { NONE, MELEE, RANGED }

@export var armament_id: String = ""
@export var display_name: String = ""
@export var icon: Texture2D
@export_file var combat_icon_path: String = ""

var combat_icon: Texture2D:
	get:
		return ResourceLoader.load(combat_icon_path) as Texture2D if not combat_icon_path.is_empty() else null

@export var physical_source: PhysicalSource = PhysicalSource.NONE
@export var physical_damage: int = 0
@export var physical_damage_range: DamageRange
@export var magical_damage: int = 0
@export var magical_damage_range: DamageRange
@export var protection: int = 0
@export var enables_block: bool = false
@export var enables_parry: bool = false
@export var component_slots: PackedStringArray = []
@export var allowed_components: Array[PersonalArmamentComponentDefinition] = []
@export var allowed_upgrades: Array[PersonalArmamentUpgradeDefinition] = []


func upgrade_by_id(upgrade_id: String) -> PersonalArmamentUpgradeDefinition:
	for upgrade in allowed_upgrades:
		if upgrade != null and upgrade.upgrade_id == upgrade_id:
			return upgrade
	return null


func upgrade_validation_error() -> String:
	var seen: Dictionary = {}
	for upgrade in allowed_upgrades:
		if upgrade == null:
			return "Не задана модернизация"
		var error := upgrade.validation_error()
		if not error.is_empty():
			return "%s: %s" % [upgrade.upgrade_id, error]
		if seen.has(upgrade.upgrade_id):
			return "Повтор ID модернизации: " + upgrade.upgrade_id
		seen[upgrade.upgrade_id] = upgrade
	for upgrade in allowed_upgrades:
		for tier in upgrade.levels:
			for prerequisite_id in tier.required_upgrade_levels:
				var prerequisite := upgrade_by_id(prerequisite_id)
				if prerequisite == null or tier.required_upgrade_levels[prerequisite_id] > prerequisite.level_limit():
					return "%s: недостижимое требование %s" % [upgrade.upgrade_id, prerequisite_id]
	return ""


func damage_from_upgrades(upgrade_levels: Dictionary, magical: bool = false) -> int:
	var result: int = 0
	for upgrade_id in upgrade_levels:
		var upgrade: PersonalArmamentUpgradeDefinition = upgrade_by_id(str(upgrade_id))
		if upgrade != null:
			var level: int = clampi(int(upgrade_levels[upgrade_id]), 0, upgrade.level_limit())
			result += upgrade.damage_bonus(level, magical)
	return result


func component_by_id(component_id: String) -> PersonalArmamentComponentDefinition:
	for component in allowed_components:
		if component != null and component.component_id == component_id and component_slots.has(component.slot_id):
			return component
	return null


func supports_component(slot_id: String, component_id: String) -> bool:
	var component: PersonalArmamentComponentDefinition = component_by_id(component_id)
	return component != null and component.slot_id == slot_id


func physical_damage_with_components(installed_components: Dictionary, upgrade_levels: Dictionary = {}) -> int:
	return floori(physical_damage_range_with_components(installed_components, upgrade_levels).average())


func magical_damage_with_components(installed_components: Dictionary, upgrade_levels: Dictionary = {}) -> int:
	return floori(magical_damage_range_with_components(installed_components, upgrade_levels).average())


func _damage_bonus_with_components(installed_components: Dictionary, upgrade_levels: Dictionary, magical: bool = false) -> int:
	var result := damage_from_upgrades(upgrade_levels, magical)
	for slot_id in installed_components:
		var component := component_by_id(str(installed_components[slot_id]))
		if component != null and component.slot_id == str(slot_id):
			result += component.magical_damage if magical else component.physical_damage
	return result


func physical_damage_range_with_components(installed_components: Dictionary, upgrade_levels: Dictionary = {}) -> DamageRange:
	return DamageRange.resolve(physical_damage_range, physical_damage).with_bonus(_damage_bonus_with_components(installed_components, upgrade_levels))


func magical_damage_range_with_components(installed_components: Dictionary, upgrade_levels: Dictionary = {}) -> DamageRange:
	return DamageRange.resolve(magical_damage_range, magical_damage).with_bonus(_damage_bonus_with_components(installed_components, upgrade_levels, true))


func protection_with_components(installed_components: Dictionary) -> int:
	var result: int = protection
	for slot_id in installed_components:
		var component: PersonalArmamentComponentDefinition = component_by_id(str(installed_components[slot_id]))
		if component != null and component.slot_id == str(slot_id):
			result += component.protection
	return result


func can_block_with_components(installed_components: Dictionary) -> bool:
	if enables_block:
		return true
	for slot_id in installed_components:
		var component: PersonalArmamentComponentDefinition = component_by_id(str(installed_components[slot_id]))
		if component != null and component.slot_id == str(slot_id) and component.enables_block:
			return true
	return false


func can_parry_with_components(installed_components: Dictionary) -> bool:
	if enables_parry:
		return true
	for slot_id in installed_components:
		var component: PersonalArmamentComponentDefinition = component_by_id(str(installed_components[slot_id]))
		if component != null and component.slot_id == str(slot_id) and component.enables_parry:
			return true
	return false
