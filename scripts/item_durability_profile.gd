class_name ItemDurabilityProfile
extends Resource

@export var enabled: bool = true
@export_range(0, 1000000, 1) var default_maximum: int = 0
@export_range(0, 100, 1) var wear_chance_percent: int = 0
@export_range(0, 1000000, 1) var wear_damage: int = 0
@export_range(1, 1000000, 1) var minimum_absorbed_damage: int = 1
@export_range(0, 100, 1) var armor_contact_chance_bonus_percent: int = 0
@export_range(0, 1000000, 1) var armor_contact_damage_bonus: int = 0
@export var repairable: bool = false
@export_range(1, 1000000, 1) var repair_maximum_loss: int = 1
