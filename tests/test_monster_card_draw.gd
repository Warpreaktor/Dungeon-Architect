extends SceneTree

const UnlockedHeroFixture = preload("res://tests/support/unlocked_hero_fixture.gd")

## Гарантированная карта, случайный добор, фиксированный порядок и курсоры.
func _initialize() -> void:
	var monster := MonsterDefinition.new()
	monster.monster_id = "test_deck"
	monster.display_name = "Тестовый противник"
	monster.max_health = 999
	monster.tier = 1
	monster.basic_ability_id = "basic_strike"
	monster.personal_ability_ids = ["basic_strike", "guard", "crab_pincer", "lobar_charge"]
	var participant: BattleParticipant = BattleParticipant.from_monster(monster)
	var rng := RandomNumberGenerator.new()
	var observed: Dictionary = {}
	for seed_value in range(24):
		rng.seed = seed_value
		var selected: Array[String] = MonsterCardDraw.draw(monster, participant, rng)
		assert(selected.size() == 2)
		assert(selected[0] == "basic_strike")
		assert(selected[1] in ["guard", "crab_pincer", "lobar_charge"])
		observed[selected[1]] = true
	assert(observed.size() > 1)
	for level in range(1, 12):
		monster.tier = level
		participant = BattleParticipant.from_monster(monster)
		var cards := MonsterCardDraw.draw(monster, participant, rng)
		assert(participant.action_slot_capacity == level + 1)
		assert(cards.size() == mini(level + 1, monster.personal_ability_ids.size()))
		assert(cards[0] == monster.basic_ability_id)
		for id in cards:
			assert(cards.count(id) == 1)
	monster.tier = 1
	var old_cards: Array[String] = ["basic_strike", "lobar_charge", "guard"]
	assert(MonsterCardDraw.migrate_tiered(monster, old_cards, rng) == ["basic_strike", "lobar_charge"])
	monster.variant_resolved = true
	monster.basic_ability_id = ""
	monster.base_action_slots = 2
	monster.guaranteed_card_ids = ["basic_strike"]
	monster.random_card_count = 1
	var wolf := HeroState.new(UnlockedHeroFixture.definition("varg"))
	assert(wolf.equip_item(ItemCatalog.get_item("dagger")))
	var combat := BattleState.begin(monster, wolf)
	var deck: Array[String] = combat.default_chain("enemy")
	assert(deck.size() == 2 and deck[0] == "basic_strike")
	var hero_chain: Array[String] = ["varg_wolf_lunge", "varg_strike_and_rebound", "varg_wolf_instinct"]
	var result: Dictionary = BattlePhaseTestDriver.run_phase(combat, hero_chain, ["guard"])
	assert(result.success)
	assert(combat.get_enemy().action_chain == deck)
	assert(combat.get_hero().action_cursor == 0)
	assert(combat.get_enemy().action_cursor >= 0)
	assert(combat.get_enemy().action_cursor <= deck.size())
	var second_phase: Dictionary = BattlePhaseTestDriver.run_phase(combat, hero_chain, ["lobar_charge"])
	assert(second_phase.success)
	assert(combat.get_enemy().action_chain == deck)
	assert(combat.get_hero().action_cursor == 0)
	quit()
