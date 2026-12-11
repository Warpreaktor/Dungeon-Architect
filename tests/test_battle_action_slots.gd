extends SceneTree

const UnlockedHeroFixture = preload("res://tests/support/unlocked_hero_fixture.gd")


func _initialize() -> void:
	var wolf := HeroState.new(UnlockedHeroFixture.definition("volcha"))
	var rooster := HeroState.new(UnlockedHeroFixture.definition("petushan"))
	var monster := MonsterCatalog.get_monster("hunter")
	assert(wolf.action_slot_capacity() == 2)
	assert(rooster.action_slot_capacity() == 2)
	assert(not wolf.equip_item(ItemCatalog.get_item("dagger")))
	var battle := BattleState.begin(monster, wolf)
	assert(battle.get_enemy().action_slot_capacity == 3)
	assert(battle.get_hero().action_slot_capacity == 2)
	assert(BattleChainPlanner.validate(["volcha_wolf_lunge", "volcha_strike_and_rebound"], battle.get_hero()).is_empty())
	assert(not BattleChainPlanner.validate(["volcha_wolf_instinct", "volcha_strike_and_rebound", "volcha_wolf_lunge"], battle.get_hero()).is_empty())
	assert(not BattleChainPlanner.validate(["hunter_shot", "hunter_shot", "hunter_shot", "hunter_shot"], battle.get_enemy()).is_empty())
	var saved: Array[String] = ["volcha_wolf_lunge", ""]
	assert(wolf.save_action_slots(saved))
	saved[0] = "volcha_strike_and_rebound"
	assert(wolf.get_saved_action_slots() == ["volcha_wolf_lunge", ""])
	var received: Array[String] = wolf.get_saved_action_slots()
	received[0] = "volcha_strike_and_rebound"
	assert(wolf.get_saved_action_slots()[0] == "volcha_wolf_lunge")
	assert(rooster.get_saved_action_slots() == rooster.definition.personal_ability_ids.slice(0, rooster.action_slot_capacity()))
	var copy: HeroState = wolf.copy_for_battle()
	assert(copy.get_saved_action_slots() == wolf.get_saved_action_slots())
	assert(copy.save_action_slots(["volcha_strike_and_rebound", ""]))
	assert(wolf.get_saved_action_slots()[0] == "volcha_wolf_lunge")
	wolf.bonus_action_slots = 2
	assert(wolf.action_slot_capacity() == 4)
	var expanded := BattleState.begin(monster, wolf)
	assert(expanded.get_hero().action_slot_capacity == 4)
	assert(wolf.get_saved_action_slots() == ["volcha_wolf_lunge", "", "", ""])
	assert(not wolf.save_action_slots(["volcha_wolf_instinct"]))
	assert(not wolf.save_action_slots(["volcha_wolf_lunge", "volcha_wolf_lunge", "", ""]))
	assert(not wolf.save_action_slots(["guard", "", "", ""]))
	wolf.learned_ability_ids.append("guard")
	assert(wolf.save_action_slots(["guard", "volcha_wolf_lunge", "", ""]))
	assert(not wolf.save_action_slots(["basic_strike", "", "", ""]))
	assert(not wolf.save_action_slots(["rest", "", "", ""]))
	assert(not wolf.save_action_slots(["petushan_peck_while_hot", "", "", ""]))
	assert(not rooster.save_action_slots(["petushan_red_comb", ""]))
	var legacy: Dictionary = wolf.to_snapshot()
	legacy["saved_action_slots"] = ["volcha_wolf_lunge", "guard", "wolf_feint", "volcha_wolf_lunge"]
	var migrated: HeroState = HeroState.from_snapshot(legacy)
	assert(migrated != null)
	assert(migrated.get_saved_action_slots() == ["volcha_wolf_lunge", "guard", "", ""])
	quit()
