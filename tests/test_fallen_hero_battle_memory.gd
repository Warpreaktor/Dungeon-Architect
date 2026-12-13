extends SceneTree

const ID := "fallen_hero_battle_memory"


func _initialize() -> void:
	call_deferred("_run")


func _fighter(id: String, team: String) -> BattleParticipant:
	var actor := BattleParticipant.new()
	actor.participant_id = id
	actor.team_id = team
	actor.max_health = 100
	actor.health = 100
	actor.strength = 21
	actor.accuracy_bonus = 100
	actor.personal_ability_ids = [ID]
	return actor


func _hits(context: BattleContext, source: String, target: String) -> Dictionary:
	var outcome := AbilityExecutor.execute(context, source, target, ID)
	assert(outcome.success)
	var hits := {}
	for event in outcome.events:
		if event.type != "attack" or event.actor_id != source:
			continue
		assert(not hits.has(event.target_id), "Duplicate hit: " + event.target_id)
		hits[event.target_id] = event
	return hits


func _run() -> void:
	var ability := AbilityCatalog.get_ability(ID)
	assert(ability != null and ability.validation_error().is_empty())
	var effect := ability.effects[0]
	assert(effect.maximum_adjacent_targets() == 5)
	assert(DescriptionTemplate.unresolved_tokens(ability.get_description()).is_empty())
	assert(ability.get_description().contains("100%") and ability.get_description().contains("50%"))
	var fighters := {}
	for id in ["e0", "e1", "e2", "e3", "h0", "h1", "h2", "h3"]:
		fighters[id] = _fighter(id, "enemies" if id.begins_with("e") else "heroes")
	var context := BattleContext.new(fighters)
	context.formation_slots = {"e0": 0, "e1": 1, "e2": 2, "e3": 3, "h0": 0, "h1": 1, "h2": 2, "h3": 3}
	var source: BattleParticipant = fighters.e1
	source.block_attack_bonus_percent = 25
	var full := AbilityExecutor.preview_damage(source, ability, effect, fighters.h1)
	var half := AbilityExecutor.preview_damage(source, ability, effect, fighters.h1, -1, -999999, false, effect.secondary_damage_percent)
	var hits := _hits(context, "e1", "h1")
	assert(hits.size() == 5 and hits.h1.raw_damage == full)
	for id in ["h0", "h2", "e0", "e2"]:
		assert(hits[id].raw_damage == half and hits[id].sweep_source_side == id.begins_with("e"))
	assert(not hits.has("e1") and not hits.has("e3") and not hits.has("h3"))
	assert(source.block_attack_bonus_percent == 0)
	fighters.h2.health = 0
	context.formation_slots.h0 = 4
	context.formation_slots.e2 = 4
	hits = _hits(context, "e1", "h1")
	assert(hits.size() == 2 and hits.has("e0") and hits.has("h1"))
	fighters.h2.health = 100
	context.formation_slots.h2 = 2
	context.redirects.h1 = "h2"
	hits = _hits(context, "e1", "h1")
	assert(hits.has("h2") and not hits.has("h1"))
	var duel := BattleContext.new({"e": _fighter("e", "enemies"), "h": _fighter("h", "heroes")})
	assert(_hits(duel, "e", "h").size() == 1)
	_check_session_slots(ability)
	print("Battle memory: primary, secondary, friendly fire, fixed slots, redirect, duel OK")
	quit()


func _check_session_slots(ability: AbilityDefinition) -> void:
	var heroes: Array[HeroState] = []
	for id in ["varg", "petushan", "burolom"]:
		heroes.append(HeroState.new(HeroCatalog.get_hero(id)))
	for index in range(heroes.size()):
		heroes[index].formation_slot = [0, 2, 3][index]
	var monsters: Array[MonsterDefinition] = [MonsterCatalog.get_monster("skeleton"), MonsterCatalog.get_monster("fallen_hero"), MonsterCatalog.get_monster("skeleton")]
	var combat := CombatSession.for_encounter(monsters, heroes[0], 7331, heroes)
	assert(combat != null)
	combat.set_enemy_formation_slots(["skeleton", "", "fallen_hero", "skeleton"])
	var context := combat.battle_state.create_context()
	var targets := context.sweep_target_ids(BattleState.SUPPORT_ENEMY_ID, "hero_2", ability, ability.effects[0].adjacent_targets_each_side)
	assert(targets == ["hero_2", "hero_3", "enemy_3"])
