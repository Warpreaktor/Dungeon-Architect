class_name TrapExecutor
extends RefCounted


static func apply(session: GameSession, trap: TrapDefinition, target: HeroState, state: Dictionary) -> Array[String]:
	var parts: Array[String] = []
	if trap.direct_damage > 0:
		var health_before: int = target.health
		target.take_damage(trap.direct_damage)
		var damage: int = health_before - target.health
		if damage > 0:
			session._record_party_damage(target, damage, trap.trap_id)
			parts.append("-%d HP" % damage)
	if trap.armor_durability_damage > 0:
		var wear := session.damage_equipped_armor(target, trap.armor_durability_damage)
		if not wear.is_empty():
			parts.append("%s: -%d прочности" % [ItemCatalog.get_item(wear.item_id).display_name, wear.amount])
	if target.health > 0 and trap.applies_overworld_status():
		if target.apply_overworld_status(trap.overworld_status_id, trap.overworld_status_label,
			trap.overworld_status_damage, trap.overworld_status_ticks, trap.overworld_status_interval_steps):
			parts.append("%s %d на %d фазы" % [
				trap.overworld_status_label, trap.overworld_status_damage, trap.overworld_status_ticks
			])
	var before_hook := target.health
	parts.append_array(trap.on_failure_context(session, target, state))
	if target.health < before_hook:
		session._record_party_damage(target, before_hook - target.health, trap.trap_id)
	return parts


static func activate(session: GameSession, trap: TrapDefinition, trap_key: String, opener: HeroState, door_cell: Vector2i) -> void:
	AdventureRaidStatistics._increment(session._active_raid_statistics(), "traps_triggered", 1)
	session.revealed_traps[trap_key] = true
	if trap.visual_key() != "none" and trap.can_attach_to("floor"):
		session._trap_visual_events.append({"effect": trap.visual_key(), "cell": session.player_pos})
	var targets: Array[HeroState] = session._living_party_members()
	if trap.target_policy == "actor":
		targets.clear()
		if opener == null:
			opener = session._door_opener(null)
		if opener != null and opener.health > 0 and session.party.has(opener):
			targets.append(opener)
	for target in targets:
		var avoided: bool = trap.check(target, session.trap_random)
		if trap.can_attach_to("door") and trap.visual_key() != "none":
			session._trap_visual_events.append({"effect": trap.visual_key(), "cell": door_cell, "opener_cell": session.player_pos, "avoided": avoided})
		if avoided:
			session._append_trap_result("%s: избежал ловушки «%s»." % [target.definition.display_name, trap.display_name])
			continue
		session._apply_trap_effects(trap, target, trap_key)
	if trap.disarm_on_trigger:
		session.disarmed_traps[trap_key] = true
		session.discharged_traps[trap_key] = true


static func disarm(session: GameSession, trap: TrapDefinition, entity: Dictionary, actor: HeroState) -> void:
	var entity_id := str(entity.id)
	session.disarmed_traps[entity_id] = true
	AdventureRaidStatistics.add_hero(session._active_raid_statistics(), actor, "traps_disarmed")
	session.discharged_traps.erase(entity_id)
	session.revealed_traps[entity_id] = true
	session._append_trap_result("%s: ловушка «%s» обезврежена." % [actor.definition.display_name, trap.display_name])
	trap.on_disarmed(session, entity, actor)
