class_name PersonalArmamentState
extends RefCounted

enum UpgradeStatus { AVAILABLE, INVALID, COMPLETE, REQUIREMENTS_NOT_MET }

var definition: PersonalArmamentDefinition
var upgrade_levels: Dictionary = {}
var installed_components: Dictionary = {}


func _init(source: PersonalArmamentDefinition) -> void:
	definition = source


func damage(magical: bool = false, ranged: bool = false) -> int:
	return floori(damage_range(magical, ranged).average())


func damage_range(magical: bool = false, ranged: bool = false) -> DamageRange:
	if definition == null:
		return DamageRange.fixed(0)
	if magical:
		return definition.magical_damage_range_with_components(installed_components, upgrade_levels)
	var source := PersonalArmamentDefinition.PhysicalSource.RANGED if ranged else PersonalArmamentDefinition.PhysicalSource.MELEE
	if definition.physical_source != source:
		return DamageRange.fixed(0)
	return definition.physical_damage_range_with_components(installed_components, upgrade_levels)


func has_magical_upgrades() -> bool:
	if definition == null:
		return false
	for upgrade in definition.allowed_upgrades:
		if upgrade != null and upgrade.damage_bonus(upgrade.level_limit(), true) > 0:
			return true
	return false


func install_component(slot_id: String, component_id: String) -> bool:
	if definition == null or not definition.supports_component(slot_id, component_id):
		return false
	installed_components[slot_id] = component_id
	return true


func upgrade_status(upgrade_id: String) -> UpgradeStatus:
	var upgrade := definition.upgrade_by_id(upgrade_id) if definition != null else null
	if upgrade == null or not upgrade.validation_error().is_empty():
		return UpgradeStatus.INVALID
	var current: Variant = upgrade_levels.get(upgrade_id, 0)
	if not ProgressSnapshotCodec._is_integer(current) or current < 0 or current > upgrade.level_limit():
		return UpgradeStatus.INVALID
	if current == upgrade.level_limit():
		return UpgradeStatus.COMPLETE
	var tier := upgrade.level_definition(int(current) + 1)
	for prerequisite_id in tier.required_upgrade_levels:
		var prerequisite := definition.upgrade_by_id(prerequisite_id)
		var required: int = tier.required_upgrade_levels[prerequisite_id]
		var acquired: Variant = upgrade_levels.get(prerequisite_id, 0)
		if prerequisite == null or not ProgressSnapshotCodec._is_integer(acquired) or acquired > prerequisite.level_limit() or acquired < required:
			return UpgradeStatus.REQUIREMENTS_NOT_MET
	return UpgradeStatus.AVAILABLE


func advance_upgrade(upgrade_id: String, expected_level: int) -> bool:
	if upgrade_status(upgrade_id) != UpgradeStatus.AVAILABLE:
		return false
	if expected_level != int(upgrade_levels.get(upgrade_id, 0)) + 1:
		return false
	return set_upgrade_level(upgrade_id, expected_level)


func set_upgrade_level(upgrade_id: String, level: int) -> bool:
	if upgrade_id.is_empty() or level < 0:
		return false
	var upgrade: PersonalArmamentUpgradeDefinition = definition.upgrade_by_id(upgrade_id) if definition != null else null
	if upgrade != null and level > upgrade.level_limit():
		return false
	if level == 0:
		upgrade_levels.erase(upgrade_id)
	else:
		upgrade_levels[upgrade_id] = level
	return true


func copy() -> PersonalArmamentState:
	var result := PersonalArmamentState.new(definition)
	result.upgrade_levels = upgrade_levels.duplicate(true)
	result.installed_components = installed_components.duplicate(true)
	return result


func to_snapshot() -> Dictionary:
	return {
		"armament_id": definition.armament_id,
		"upgrade_levels": upgrade_levels.duplicate(true),
		"installed_components": installed_components.duplicate(true)
	}


func restore_snapshot(data: Dictionary) -> bool:
	if definition == null or str(data.get("armament_id", "")) != definition.armament_id:
		return false
	var levels: Variant = data.get("upgrade_levels", {})
	var components: Variant = data.get("installed_components", {})
	if not (levels is Dictionary) or not (components is Dictionary):
		return false
	for upgrade_id in levels:
		if typeof(upgrade_id) != TYPE_STRING or str(upgrade_id).is_empty() or not ProgressSnapshotCodec._is_integer(levels[upgrade_id]) or int(levels[upgrade_id]) < 0:
			return false
		var upgrade: PersonalArmamentUpgradeDefinition = definition.upgrade_by_id(str(upgrade_id))
		if upgrade != null and int(levels[upgrade_id]) > upgrade.level_limit():
			return false
	for slot_id in components:
		if typeof(slot_id) != TYPE_STRING or typeof(components[slot_id]) != TYPE_STRING or not definition.supports_component(str(slot_id), str(components[slot_id])):
			return false
	upgrade_levels = {}
	for upgrade_id in levels:
		upgrade_levels[upgrade_id] = int(levels[upgrade_id])
	installed_components = components.duplicate(true)
	return true
