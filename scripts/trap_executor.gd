class_name TrapExecutor
extends RefCounted


static func apply(session: GameSession, trap: TrapDefinition, target: HeroState, state: Dictionary, damage_scale: float = 1.0, forecast: bool = false) -> Array[String]:
	var parts: Array[String] = []
	var rng: RandomNumberGenerator = null if forecast else session.trap_random
	var direct_range := trap.effective_direct_damage_range()
	var armor_range := trap.effective_armor_durability_damage_range()
	if direct_range.maximum > 0:
		var health_before: int = target.health
		target.take_damage(scaled_damage(direct_range.roll(rng), damage_scale))
		var damage: int = health_before - target.health
		if damage > 0:
			session._record_party_damage(target, damage, trap.trap_id)
			parts.append("-%d HP" % damage)
	if armor_range.maximum > 0:
		var wear := session.damage_equipped_armor(target, scaled_damage(armor_range.roll(rng), damage_scale))
		if not wear.is_empty():
			session._record_party_damage(target, 0, trap.trap_id, int(wear.amount))
			parts.append("%s: -%d прочности" % [ItemCatalog.get_item(wear.item_id).display_name, wear.amount])
	if damage_scale < 1.0:
		return parts
	if target.health > 0 and trap.applies_overworld_status():
		var status_range := trap.effective_overworld_status_damage_range()
		if target.apply_overworld_status_range(trap.overworld_status_id, trap.overworld_status_label,
			status_range, trap.overworld_status_ticks, trap.overworld_status_interval_steps):
			parts.append("%s %s на %d фазы" % [
				trap.overworld_status_label, DescriptionTemplate.damage_range(status_range), trap.overworld_status_ticks
			])
	var before_hook := target.health
	parts.append_array(trap.on_failure_context(session, target, state))
	if target.health < before_hook:
		session._record_party_damage(target, before_hook - target.health, trap.trap_id)
	return parts


static func scaled_damage(base: int, scale: float) -> int:
	return maxi(1, roundi(base * scale)) if base > 0 and scale > 0.0 else 0


static func activate(session: GameSession, trap: TrapDefinition, trap_key: String, opener: HeroState, door_cell: Vector2i) -> void:
	AdventureRaidStatistics._increment(session._active_raid_statistics(), "traps_triggered", 1)
	session.revealed_traps[trap_key] = true
	var damage_start := session._party_damage_events.size()
	var targets: Array[HeroState] = session._living_party_members()
	if trap.target_policy == "actor":
		targets.clear()
		if opener == null:
			opener = session._door_opener(null)
		if opener != null and opener.health > 0 and session.party.has(opener):
			targets.append(opener)
	for target in targets:
		var avoided: bool = trap.check(target, session.trap_random)
		var target_damage_start := session._party_damage_events.size()
		if avoided:
			session._append_trap_result("%s: избежал ловушки «%s»." % [target.definition.display_name, trap.display_name])
		else:
			session._apply_trap_effects(trap, target, trap_key)
		if trap.can_attach_to("door") and trap.visual_key() != "none":
			session._queue_trap_visual(trap, {"cell": door_cell, "opener_cell": session.player_pos, "avoided": avoided}, target_damage_start)
	if trap.can_attach_to("floor") and trap.visual_key() != "none":
		session._queue_trap_visual(trap, {"cell": session.player_pos}, damage_start)
	if trap.disarm_on_trigger:
		session.disarmed_traps[trap_key] = true
		session.discharged_traps[trap_key] = true


static func disarm(session: GameSession, trap: TrapDefinition, entity: Dictionary, actor: HeroState) -> void:
	var entity_id := str(entity.get("id", ""))
	if entity_id.is_empty() or session.is_entity_removed(entity) or not session.can_disarm_trap(entity):
		return
	if actor == null or actor.health <= 0 or not session.party.has(actor):
		return
	session.disarmed_traps[entity_id] = true
	actor.award_experience(ExperienceRules.current().trap_disarm_experience)
	AdventureRaidStatistics.add_hero(session._active_raid_statistics(), actor, "traps_disarmed")
	session.discharged_traps.erase(entity_id)
	session.revealed_traps[entity_id] = true
	session._append_trap_result("%s: ловушка «%s» обезврежена." % [actor.definition.display_name, trap.display_name])
	trap.on_disarmed(session, entity, actor)
