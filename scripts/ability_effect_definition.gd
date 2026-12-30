class_name AbilityEffectDefinition
extends Resource

## Данные эффекта отделены от алгоритма его исполнения.
enum Kind { DAMAGE, BLOCK, HEAL, APPLY_STATUS, REMOVE_STATUS, WAIT, DRAIN_ENERGY, TRANSFER_ENERGY, BARRIER, DELAYED_DAMAGE, MEDITATE, RESONANCE_SEAL, HP_COST, ENERGY_STRIKE }
enum Recipient { SELF, TARGET }
enum Clock { LEGACY_HERO_PHASE, OWNER_PHASE, INCOMING_ATTACK, BATTLE, MELEE_INCOMING_ATTACK, OUTGOING_ATTACK, SKIPPED_TURN, ROUND }
enum Stack { REFRESH, ADD, ONCE }
enum Stat { NONE, DODGE_PERCENT, AGILITY, ACCURACY, ATTACK_POWER, MELEE_DODGE_PERCENT, ARMOR_PIERCE_PERCENT, ARMOR }


@export var kind: Kind = Kind.DAMAGE
@export var recipient: Recipient = Recipient.TARGET
@export_range(0, 9999, 1) var amount: int = 0
@export_range(-1, 1000, 1) var block_attack_bonus_percent: int = -1
@export_range(0, 999, 1) var block_duration_turns: int = 0
@export_range(-1, 1000, 1) var base_damage: int = -1
@export var base_damage_range: DamageRange
@export var status_id: String = ""
@export var status_label: String = ""
@export var hold_combat_pose: bool = false
## Configurable damage rules. Only meaningful for DAMAGE.
@export_range(0.0, 10.0, 0.01) var damage_multiplier: float = 1.0
@export_range(0.0, 10.0, 0.01) var first_slot_multiplier: float = 0.0
## Доля урона, проходящая сквозь активный блок и будущую броню.
@export_range(0.0, 1.0, 0.01) var armor_pierce_fraction: float = 0.0
@export var hit_zones_override: HitZoneProfile
@export_range(-1, 1000000, 1) var armor_wear_damage_override: int = -1
@export var armor_wear_damage_range: DamageRange
@export var equipment_damage_only: bool = false
@export_range(0.0, 10.0, 0.01) var equipment_wear_multiplier: float = 1.0
@export_range(0.0, 10.0, 0.01) var vs_block_multiplier: float = 0.0
@export_range(0.0, 10.0, 0.01) var vs_protected_multiplier: float = 0.0
@export_range(0.0, 10.0, 0.01) var vs_undead_multiplier: float = 0.0
@export var target_status_id: String = ""
@export_range(0.0, 10.0, 0.01) var vs_target_status_multiplier: float = 0.0
@export var actor_status_id: String = ""
@export_range(0, 100, 1) var target_health_below_percent: int = 0
@export_range(0.0, 10.0, 0.01) var vs_low_health_multiplier: float = 0.0
@export var consume_target_status_on_hit: bool = false
@export_range(1, 20, 1) var hit_count: int = 1
@export_range(0, 20, 1) var distinct_targets: int = 0
@export_range(0, 20, 1) var adjacent_targets_each_side: int = 0
@export var include_source_neighbors: bool = false
@export_range(0, 100, 1) var secondary_damage_percent: int = 100
@export var repeat_targets: bool = false
@export_range(0, 20, 1) var fury_hit_count: int = 0
@export_range(0.0, 10.0, 0.01) var fury_hit_multiplier: float = 0.0
@export var full_owner_turns: bool = false
@export var independent_stack_duration: bool = false
## Параметры боевых ресурсов выражены через проценты от динамической базы.
## Нулевое значение использует damage_multiplier, положительное задаёт долю базы.
@export_range(0, 1000, 1) var damage_scale_percent: int = 0
@export_range(0, 1000, 1) var bonus_vs_damaged_armor_percent: int = 0
## APPLY_STATUS metadata: positive percentages, signed attribute changes.
@export var status_stat: Stat = Stat.NONE
@export var status_modifier: int = 0
@export_range(0, 999, 1) var armor_penalty: int = 0
@export var status_clock: Clock = Clock.LEGACY_HERO_PHASE
@export var stack_policy: Stack = Stack.REFRESH
@export var requires_unblocked_hit: bool = false
@export_range(0, 999, 1) var duration_ticks: int = 0
@export_range(0, 9999, 1) var tick_damage: int = 0
@export var tick_damage_range: DamageRange
@export_range(0, 999, 1) var next_block_penalty: int = 0
@export_range(0, 100, 1) var heal_percent_max: int = 0
@export_range(-100, 100, 1) var accuracy_offset_percent: int = 0
## Дебафф после атаки требует попадания (обычное попадание или через блок).
@export var requires_hit: bool = false
@export var rolls_status_hit: bool = false
@export_range(0.0, 10.0, 0.01) var accuracy_multiplier: float = 1.0
@export var requires_health_damage: bool = false
@export var requires_any_health_damage: bool = false
@export_range(0.0, 10.0, 0.01) var counter_damage_multiplier: float = 0.0
@export var counter_base_damage_range: DamageRange
@export_range(0, 100, 1) var incoming_damage_reduction_percent: int = 0
@export_range(0.0, 10.0, 0.01) var incoming_physical_damage_multiplier: float = 1.0
@export_range(0.0, 10.0, 0.01) var incoming_magic_damage_multiplier: float = 1.0
@export var counter_melee_only: bool = false
@export var counter_requires_hit: bool = false
@export_range(0, 1000, 1) var bonus_after_armor_damage_percent: int = 0
@export var immobilizes: bool = false
@export var interrupt_preparation: bool = false
@export var blocks_random_active_slot: bool = false
@export var randomizes_target: bool = false
@export var marks_damaged_armor: bool = false
@export var battle_only: bool = false
@export_range(0, 100, 1) var max_health_reduction_percent: int = 0
@export_range(1, 99, 1) var max_stacks: int = 99
@export_range(0, 100, 1) var heal_if_health_at_most_percent: int = 0
## Совместимость ресурсов стартовых способностей.
@export_range(0.0, 100.0, 0.01) var energy_damage_factor: float = 0.0
@export_range(0, 999, 1) var energy_damage_cap: int = 0
@export_range(0, 999, 1) var energy_floor: int = 0
@export var modifier_kind: Stat = Stat.NONE
@export var stack_mode: Stack = Stack.REFRESH
@export var expires_on_incoming_attack: bool = false


func effective_base_damage_range() -> DamageRange:
	return DamageRange.resolve(base_damage_range, effective_base_damage())


func effective_tick_damage_range() -> DamageRange:
	return DamageRange.resolve(tick_damage_range, tick_damage)


func effective_armor_wear_damage_range() -> DamageRange:
	if armor_wear_damage_range == null and armor_wear_damage_override < 0:
		return null
	return DamageRange.resolve(armor_wear_damage_range, armor_wear_damage_override)


func hit_count_for(actor: BattleParticipant) -> int:
	return fury_hit_count if actor != null and actor.is_fury_unleashed() and fury_hit_count > 0 else hit_count


func effective_damage_multiplier() -> float:
	return float(damage_scale_percent) / 100.0 if damage_scale_percent > 0 else damage_multiplier


func is_area_damage() -> bool:
	return kind == Kind.DAMAGE and (adjacent_targets_each_side > 0 or distinct_targets > 1)


func distinct_target_count(hit_total: int) -> int:
	return mini(distinct_targets, hit_total) if repeat_targets else distinct_targets


func maximum_adjacent_targets() -> int:
	return 1 + adjacent_targets_each_side * 2 * (2 if include_source_neighbors else 1)


func effective_base_damage() -> int:
	if base_damage_range != null:
		return floori(base_damage_range.average())
	return base_damage if base_damage >= 0 else amount


func effective_status_stat() -> int:
	return modifier_kind if modifier_kind != Stat.NONE else status_stat


func effective_status_modifier() -> int:
	if status_modifier != 0:
		return status_modifier
	return amount if effective_status_stat() != Stat.NONE else 0


func effective_status_clock() -> int:
	return Clock.INCOMING_ATTACK if expires_on_incoming_attack else status_clock


func effective_stack_policy() -> int:
	return stack_policy if stack_policy != Stack.REFRESH else stack_mode


func healing_amount(recipient: BattleParticipant) -> int:
	if recipient == null:
		return 0
	if heal_if_health_at_most_percent > 0 and recipient.health * BattleMath.PERCENT_SCALE > recipient.max_health * heal_if_health_at_most_percent:
		return 0
	return maxi(amount, ceili(float(recipient.max_health) * float(heal_percent_max) / float(BattleMath.PERCENT_SCALE)))


func status_duration_description() -> String:
	if effective_status_clock() == Clock.SKIPPED_TURN:
		return "на %s цели" % DescriptionTemplate.quantity(duration_ticks, "собственный ход", "собственных хода", "собственных ходов")
	if effective_status_clock() == Clock.MELEE_INCOMING_ATTACK:
		return "до следующей входящей ближней атаки"
	if effective_status_clock() == Clock.OUTGOING_ATTACK:
		return "до следующей собственной атаки"
	if effective_status_clock() == Clock.BATTLE:
		return "до конца боя"
	if effective_status_clock() == Clock.ROUND:
		return "на %s (снимается в начале хода носителя)" % DescriptionTemplate.quantity(duration_ticks, "раунд", "раунда", "раундов")
	if effective_status_clock() == Clock.INCOMING_ATTACK:
		return "до следующей входящей атаки" if duration_ticks == 1 else "на %s" % DescriptionTemplate.quantity(duration_ticks, "входящую атаку", "входящие атаки", "входящих атак")
	if effective_status_clock() == Clock.OWNER_PHASE and full_owner_turns:
		return "на %s цели" % DescriptionTemplate.quantity(duration_ticks, "собственный ход", "собственных хода", "собственных ходов")
	return "на %s" % DescriptionTemplate.phases(duration_ticks)


func stack_description() -> String:
	match effective_stack_policy():
		Stack.ADD:
			return "Повторные применения складываются."
		Stack.ONCE:
			return "Одинаковые эффекты не складываются."
		_:
			return "Повтор обновляет длительность."


func validation_error() -> String:
	for damage_range: DamageRange in [base_damage_range, tick_damage_range, armor_wear_damage_range, counter_base_damage_range]:
		if damage_range != null and not damage_range.validation_error().is_empty():
			return damage_range.validation_error()
	if counter_base_damage_range != null and (kind != Kind.APPLY_STATUS or counter_damage_multiplier <= 0.0):
		return "Диапазон контратаки требует ответного удара"
	if amount < 0 or duration_ticks < 0 or hit_count <= 0 or damage_multiplier < 0.0 or tick_damage < 0:
		return "Отрицательные параметры эффекта"
	if armor_wear_damage_override < -1 or armor_wear_damage_override > 1000000:
		return "Некорректная величина износа брони"
	if not is_finite(equipment_wear_multiplier) or equipment_wear_multiplier < 0.0 or equipment_wear_multiplier > 10.0:
		return "Некорректный множитель износа"
	if kind != Kind.DAMAGE and (hit_zones_override != null or armor_wear_damage_override != -1 or armor_wear_damage_range != null or equipment_damage_only or equipment_wear_multiplier != 1.0):
		return "Настройки износа брони требуют атакующего эффекта"
	if hit_zones_override != null:
		var zone_error := hit_zones_override.validation_error()
		if not zone_error.is_empty():
			return zone_error
	if adjacent_targets_each_side > 0 and (kind != Kind.DAMAGE or hit_count != 1 or distinct_targets != 0 or repeat_targets):
		return "Атака по соседям несовместима с повторными или случайными целями"
	if (include_source_neighbors or secondary_damage_percent != 100) and (adjacent_targets_each_side <= 0 or recipient != Recipient.TARGET):
		return "Дополнительные цели требуют атаки по соседям"
	if secondary_damage_percent < 0 or secondary_damage_percent > 100:
		return "Некорректная мощность побочных попаданий"
	if kind == Kind.DRAIN_ENERGY and energy_floor < 0:
		return "Некорректная нижняя граница Энергии"
	if kind < Kind.DAMAGE or kind > Kind.ENERGY_STRIKE:
		return "Неизвестный тип эффекта"
	if recipient < Recipient.SELF or recipient > Recipient.TARGET:
		return "Некорректная цель эффекта"
	if kind in [Kind.APPLY_STATUS, Kind.REMOVE_STATUS] and status_id.strip_edges().is_empty():
		return "Для эффекта состояния нужен status_id"
	if immobilizes and (kind != Kind.APPLY_STATUS or recipient != Recipient.TARGET or status_clock != Clock.SKIPPED_TURN or not battle_only):
		return "Захват требует боевого эффекта пропуска хода цели"
	if randomizes_target and (kind != Kind.APPLY_STATUS or not battle_only or effective_status_clock() != Clock.OWNER_PHASE or not full_owner_turns):
		return "Перенаправление цели требует боевого эффекта с полными ходами носителя"
	if blocks_random_active_slot and (kind != Kind.APPLY_STATUS or recipient != Recipient.TARGET or not battle_only or not full_owner_turns or effective_status_clock() != Clock.OWNER_PHASE or effective_stack_policy() != Stack.REFRESH):
		return "Блокировка слота требует обновляемого боевого эффекта полных ходов цели"
	if not is_finite(incoming_physical_damage_multiplier) or not is_finite(incoming_magic_damage_multiplier) or incoming_physical_damage_multiplier < 0.0 or incoming_magic_damage_multiplier < 0.0:
		return "Некорректный множитель входящего урона"
	if kind != Kind.APPLY_STATUS and (incoming_physical_damage_multiplier != 1.0 or incoming_magic_damage_multiplier != 1.0):
		return "Множители входящего урона требуют состояния"
	if kind == Kind.APPLY_STATUS and duration_ticks == 0:
		return "Эффект состояния должен иметь длительность"
	return ""
