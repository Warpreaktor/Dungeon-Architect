extends SceneTree

const ID := "skeleton_dead_grip"


func _fighter(id: String, team: String, agility: int) -> BattleParticipant:
	var fighter := BattleParticipant.new()
	fighter.participant_id = id
	fighter.team_id = team
	fighter.max_health = 1000
	fighter.health = 1000
	fighter.strength = 20
	fighter.energy_enabled = false
	fighter.agility = agility
	fighter.personal_ability_ids = ["basic_strike", "guard"]
	if team == "enemies":
		fighter.personal_ability_ids.append(ID)
	fighter.action_chain = ["basic_strike"]
	return fighter


func _battle() -> BattleState:
	var battle := BattleState.new()
	battle.rng.seed = 123
	battle.party_hero_ids = ["hero", "hero_2"]
	battle.participants = {"hero": _fighter("hero", "heroes", 20), "hero_2": _fighter("hero_2", "heroes", 30),
		"enemy": _fighter("enemy", "enemies", 40), "enemy_support": _fighter("enemy_support", "enemies", 10)}
	battle.get_enemy().accuracy_bonus = 100
	return battle


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var ability := AbilityCatalog.get_ability(ID)
	assert(ability != null and ability.validation_error().is_empty())
	assert(ability.display_name == "Хватка мертвеца" and ability.effects.size() == 1)
	assert(ability.effects[0].accuracy_offset_percent == -25)
	assert(ID in MonsterCatalog.get_monster("skeleton").personal_ability_ids)
	assert(not ability.get_description().contains("{"))
	var battle := _battle()
	var hero := battle.get_hero()
	var enemy := battle.get_enemy()
	var context := battle.create_context()
	assert(context.preferred_target_ids(ability, ["hero", "hero_2"]) == ["hero", "hero_2"])
	# Временно проверяем приоритет на существующем предмете, не меняя каталог на диске.
	var weapon := ItemCatalog.get_item("battle_axe")
	var old_kind := weapon.weapon_kind
	weapon.weapon_kind = ItemDefinition.WeaponKind.RANGED
	battle.get_participant("hero_2").equipped_weapon_id = weapon.item_id
	assert(context.choose_target_id("enemy", ability) == "hero_2")
	assert(MonsterAiPlanner.useful_target_ids(context, "enemy", ability) == ["hero_2"])
	weapon.weapon_kind = old_kind
	battle.get_participant("hero_2").equipped_weapon_id = ""
	var hp := hero.health
	hero.block_armor = 10
	var hit := battle.execute_ability("enemy", "hero", ID)
	assert(hit.success)
	assert(hit.events.any(func(event: Dictionary) -> bool: return event.get("type") == "grip" and not event.dodged))
	assert(not hit.events.any(func(event: Dictionary) -> bool: return event.get("type") in ["attack", "counter"]))
	assert(hero.health == hp and hero.block_armor == 10)
	assert(context.action_blocked("hero") and context.action_blocked("enemy"))
	assert(not battle.execute_ability("hero", "enemy", "basic_strike").success)
	assert(not battle.execute_ability("enemy", "hero_2", "basic_strike").success)
	assert(context.target_ids("enemy_support", AbilityCatalog.get_ability("basic_strike")).has("hero"))
	assert(context.target_ids("hero_2", AbilityCatalog.get_ability("basic_strike")).has("enemy"))
	assert(not context.target_ids("enemy_support", ability).has("hero"))
	battle.get_participant("enemy_support").strength = 200
	battle.get_participant("enemy_support").accuracy_bonus = 100
	assert(battle.execute_ability("enemy_support", "hero", "basic_strike").success)
	assert(hero.health < hp and context.action_blocked("hero"))
	assert(battle.start_round_combat().success)
	assert(battle.prepare_next_round() == "enemy")
	assert(battle.run_round_turn().success and context.action_blocked("hero"))
	assert(battle.prepare_next_round() == "hero_2")
	assert(battle.run_round_turn("enemy", "basic_strike").success)
	assert(battle.prepare_next_round() == "hero")
	assert(battle.combat_item_actor_id().is_empty())
	assert(battle.run_round_turn().success)
	assert(not context.action_blocked("hero") and not context.action_blocked("enemy"))
	assert(battle.events.any(func(event: Dictionary) -> bool: return event.get("type") == "status_removed" and event.get("immobilizes", false)))
	var death := _battle()
	assert(death.execute_ability("enemy", "hero", ID).success)
	death.get_enemy().health = 1
	death.get_participant("hero_2").accuracy_bonus = 100
	var kill := death.execute_ability("hero_2", "enemy", "basic_strike")
	assert(kill.success and not death.get_enemy().is_alive() and not death.is_victory)
	assert(not death.create_context().action_blocked("hero"))
	assert(kill.events.any(func(event: Dictionary) -> bool: return event.get("type") == "status_removed" and event.get("immobilizes", false)))
	var miss := _battle()
	miss.get_enemy().accuracy_bonus = -100
	miss.get_hero().base_dodge_percent = 100
	var avoided := miss.execute_ability("enemy", "hero", ID)
	assert(avoided.success and not miss.create_context().action_blocked("hero"))
	assert(avoided.events.any(func(event: Dictionary) -> bool: return event.get("type") == "grip" and event.dodged))
	print("Dead grip mechanics: OK")
	quit()
