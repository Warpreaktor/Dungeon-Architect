class_name PersonalArmamentUpgradeDefinition
extends Resource

@export var upgrade_id: String = ""
@export var display_name: String = ""
@export_range(0, 999, 1) var physical_damage_per_level: int = 0
@export_range(0, 999, 1) var magical_damage_per_level: int = 0
@export_range(1, 999, 1) var maximum_level: int = 1
