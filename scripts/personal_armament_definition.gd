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
	var result: int = physical_damage + damage_from_upgrades(upgrade_levels)
	for slot_id in installed_components:
		var component: PersonalArmamentComponentDefinition = component_by_id(str(installed_components[slot_id]))
		if component != null and component.slot_id == str(slot_id):
			result += component.physical_damage
	return result


func magical_damage_with_components(installed_components: Dictionary, upgrade_levels: Dictionary = {}) -> int:
	var result: int = magical_damage + damage_from_upgrades(upgrade_levels, true)
	for slot_id in installed_components:
		var component: PersonalArmamentComponentDefinition = component_by_id(str(installed_components[slot_id]))
		if component != null and component.slot_id == str(slot_id):
			result += component.magical_damage
	return result


func physical_damage_range_with_components(installed_components: Dictionary, upgrade_levels: Dictionary = {}) -> DamageRange:
	var base := DamageRange.resolve(physical_damage_range, physical_damage)
	return base.with_bonus(physical_damage_with_components(installed_components, upgrade_levels) - physical_damage)


func magical_damage_range_with_components(installed_components: Dictionary, upgrade_levels: Dictionary = {}) -> DamageRange:
	var base := DamageRange.resolve(magical_damage_range, magical_damage)
	return base.with_bonus(magical_damage_with_components(installed_components, upgrade_levels) - magical_damage)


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
