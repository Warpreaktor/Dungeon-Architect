class_name MonsterDefinition
extends CharacterVisualDefinition

enum Rank { COMMON, ELITE, BOSS }
enum CreatureType { OTHER, UNDEAD }
enum MapMovement { LOCAL, ETHEREAL }

## Статические характеристики противника. Состояние здоровья хранится в CombatSession.
@export var monster_id: String = "":
	set(value):
		if monster_id == value:
			return
		monster_id = value
		emit_changed()
@export_range(1, 99, 1, "or_greater") var tier: int = 1
@export var rank: Rank = Rank.COMMON
@export var creature_type: CreatureType = CreatureType.OTHER
@export var loot_profile_id: String = ""
@export var display_name: String = ""
@export_file var portrait_path: String = ""

var portrait: Texture2D:
	get:
		return ResourceLoader.load(portrait_path) as Texture2D if not portrait_path.is_empty() else null
@export var portrait_flip_h: bool = false
@export var icon: Texture2D
@export var battle_bond: BattleBondDefinition:
	set(value):
		if battle_bond == value:
			return
		battle_bond = value
		emit_changed()
@export var fury_rules: MonsterFuryRules
@export var basic_ability_id: String = ""
@export var personal_ability_ids: Array[String] = []
@export var variant_base_donor_ids: Array[String] = []
@export_range(0.1, 10.0, 0.01) var variant_health_multiplier: float = 1.0
@export_range(0.1, 10.0, 0.01) var variant_attack_multiplier: float = 1.0
var variant_resolved: bool = false
@export var ai_profiles: Array[MonsterTacticProfile] = []
@export var ai_policy: MonsterAiPolicy
@export_storage var ai_basic_ability_id: String = ""
@export_storage var ai_rest_ability_id: String = ""
@export var reconsider_tactics_each_phase: bool = false
@export var intermission_actions: Array[MonsterIntermissionAction] = []
@export_range(0, 8, 1) var max_intermission_actions: int = 1
@export var starting_resources: Dictionary = {}
@export_range(0, 999, 1) var max_energy: int = 0
## Гарантированные способности для индивидуальных правил арсенала.
@export var guaranteed_card_ids: Array[String] = []
## Случайный добор для индивидуальных правил арсенала.
@export_range(0, 8, 1) var random_card_count: int = 1
@export var personal_armament: PersonalArmamentDefinition
@export var weapon_replaced_ability_id: String = ""
@export var shield_item_id: String = ""
## Вместимость слотов для боссов и процедурных монстров.
@export_range(1, 8, 1) var base_action_slots: int = 3
@export_range(1, 999, 1) var max_health: int = 1
## Урон атак задают сами приёмы и характеристики существа.
@export_range(0, 999, 1) var strength: int = 0
@export_range(0, 999, 1) var agility: int = 0
## Base probability of avoiding an attack, without active buffs.
@export_range(0, 100, 1) var base_dodge_percent: int = 0
## Дополнительные очки меткости сверх вклада Ловкости.
@export_range(-100, 999, 1) var accuracy_bonus: int = 0
## Пассивная броня монстра, отдельно от активного блока.
@export_range(0, 999, 1) var defense: int = 0

@export_group("Map movement")
@export var map_movement: MapMovement = MapMovement.LOCAL
@export_range(0, 64, 1, "or_greater") var movement_radius: int = 0
@export_range(0.05, 10.0, 0.05, "or_greater") var movement_step_seconds: float = 0.8
@export var movement_pause_seconds: Vector2 = Vector2(2.0, 5.0)


@export_group("Population")
@export var population_requires_permission: bool = false
@export_range(0.0, 100.0, 0.01, "or_greater") var population_weight: float = 1.0
@export var population_cell_kinds: Array[String] = []
@export var population_can_group: bool = true


func sample_movement_pause(rng: RandomNumberGenerator) -> float:
	var minimum := maxf(0.0, minf(movement_pause_seconds.x, movement_pause_seconds.y))
	var maximum := maxf(minimum, maxf(movement_pause_seconds.x, movement_pause_seconds.y))
	return rng.randf_range(minimum, maximum)


func uses_tiered_loadout() -> bool:
	return rank != Rank.BOSS and variant_base_donor_ids.is_empty() and not variant_resolved


func action_slot_capacity() -> int:
	return maxi(1, tier) + 1 if uses_tiered_loadout() else clampi(base_action_slots, 1, BattleChainPlanner.MAX_ACTIONS)


func base_ability_ids() -> Array[String]:
	if not uses_tiered_loadout() and not guaranteed_card_ids.is_empty():
		return guaranteed_card_ids.duplicate()
	var basic := MonsterAiPlanner._basic_ability_id(self)
	if not basic.is_empty() and personal_ability_ids.has(basic):
		return [basic]
	return [] if not basic_ability_id.is_empty() else personal_ability_ids.slice(0, 1)


func random_ability_ids() -> Array[String]:
	var result: Array[String] = []
	var base := base_ability_ids()
	for id in personal_ability_ids:
		if not base.has(id) and not result.has(id):
			result.append(id)
	return result
