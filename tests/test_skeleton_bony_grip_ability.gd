extends SceneTree

const ID := "skeleton_bony_grip"
const STATUS := "skeleton_bony_grip_agility_down"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var ability := AbilityCatalog.get_ability(ID)
	assert(ability != null and ability.validation_error().is_empty())
	var monster := MonsterCatalog.get_monster("skeleton")
	assert(ID in monster.personal_ability_ids)
	var hits := 0
	var misses := 0
	var choices := 0
	for seed_value in range(1, 150):
		var hero := HeroState.new(HeroCatalog.get_hero("volcha"))
		var battle := BattleState.begin(monster, hero, seed_value)
		var enemy := battle.get_enemy()
		assert(ID in AbilityCatalog.known_ability_ids(enemy))
		var choice := MonsterAiPlanner.choose_round_action(monster, battle.create_context(), battle.enemy_id)
		if choice.get("ability_id") == ID:
			choices += 1
		var outcome := battle.execute_ability(battle.enemy_id, battle.hero_id, ID)
		assert(outcome.get("success", false))
		var attacks: Array = outcome.events.filter(func(event: Dictionary) -> bool: return event.get("type") == "attack" and event.get("ability_id") == ID)
		assert(attacks.size() == 1)
		var target := battle.get_hero()
		if BattleImpactProfile.is_miss(attacks[0]):
			misses += 1
			assert(not target.statuses.has(STATUS))
		else:
			hits += 1
			assert(target.statuses.has(STATUS))
			assert(int(target.statuses[STATUS].modifier) == ability.effects[1].status_modifier)
	assert(hits > 0 and misses > 0 and choices > 0)
	print("Bony grip: real hits=%d misses=%d AI selections=%d" % [hits, misses, choices])
	quit()
