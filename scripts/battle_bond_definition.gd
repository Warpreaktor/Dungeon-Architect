class_name BattleBondDefinition
extends Resource

@export var companion_monster_id: String = "":
	set(value):
		if companion_monster_id == value:
			return
		companion_monster_id = value
		emit_changed()
@export var commander_separated_name: String = ""
@export_file var commander_separated_portrait_path: String = ""

var commander_separated_portrait: Texture2D:
	get:
		return ResourceLoader.load(commander_separated_portrait_path) as Texture2D if not commander_separated_portrait_path.is_empty() else null

@export var commander_separated_visual: CombatVisualProfile

@export var command_ability_id: String = ""
@export var marked_status_id: String = ""
@export_file("*.png") var mark_icon_path: String = ""
@export_file("*.png") var mark_flash_path: String = ""
@export var heal_ability_id: String = ""
@export var split_ability_id: String = ""
@export var ranged_ability_id: String = ""
@export var rejoin_ability_id: String = ""
@export var protect_ability_id: String = ""
@export var mounted_attack_ability_id: String = ""
@export_range(1, 20, 1) var mounted_attack_target_count: int = 1
@export var marked_accuracy_bonus: int = 0
@export_range(0.0, 10.0, 0.01) var counter_multiplier: float = 0.0
