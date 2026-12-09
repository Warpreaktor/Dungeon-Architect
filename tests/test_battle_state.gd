extends SceneTree

const FixedMonsterFixture = preload("res://tests/support/fixed_monster_fixture.gd")

## DA-4.02: независимое состояние боя без создания сцены или Canvas.
func _initialize() -> void:
	var hero := HeroState.new(HeroCatalog.get_hero("petushan"))
	var monster: MonsterDefinition = FixedMonsterFixture.definition("hunter")
	monster.guaranteed_card_ids = ["basic_strike"]
	monster.random_card_count = 1
	var original_hp: int = hero.health
	var definition_hp: int = monster.max_health
	var fight_a: BattleState = BattleState.begin(monster, hero, 42)
	var fight_b: BattleState = BattleState.begin(monster, hero, 42)
	assert(fight_a != fight_b)
	assert(fight_a.get_hero() != fight_b.get_hero())
	assert(fight_a.get_participant("hero") != null)
	assert(fight_a.get_participant("enemy") != null)
	assert(fight_a.get_participant("missing") == null)
	assert(fight_a.get_enemy().health == definition_hp)
	var first_expected: int = maxi(AbilityExecutor.preview_damage(fight_a.get_hero(), AbilityCatalog.get_ability("basic_strike"), AbilityCatalog.get_ability("basic_strike").effects[0]) - monster.defense, 0)
	assert(fight_a.perform_basic_attack(2) == first_expected) # Старый аргумент не подменяет формулу.
	assert(fight_a.turn_index == 1 and fight_a.events.size() == 2)
	assert(fight_a.events[0]["actor_id"] == "hero")
	assert(fight_a.events[1]["actor_id"] == "enemy")
	assert(hero.health == original_hp) # Вычисление не изменяет реального героя.
	assert(fight_b.get_hero().health == original_hp)
	assert(fight_b.get_enemy().health == definition_hp)
	assert(monster.max_health == definition_hp) # Resource — определение, не состояние.

	var shield: ItemDefinition = ItemCatalog.get_item("shield")
	var guarded := HeroState.new(HeroCatalog.get_hero("petushan"))
	guarded.register_shield(shield)
	assert(guarded.equip_item(shield))
	var before_durability: int = guarded.current_shield_durability("shield")
	var shield_fight := BattleState.begin(monster, guarded, 42)
	assert(shield_fight.get_hero().equipped_shield_id == "shield")
	shield_fight.perform_basic_attack(1)
	assert(guarded.current_shield_durability("shield") == before_durability)
	# По новым правилам щит без блока вообще не изнашивается.
	assert(shield_fight.get_hero()._hero_snapshot.current_shield_durability("shield") == before_durability)
	shield_fight.get_hero().commit_hero_result(guarded)
	assert(guarded.health == shield_fight.get_hero().health)
	assert(guarded.current_shield_durability("shield") == shield_fight.get_hero()._hero_snapshot.current_shield_durability("shield"))

	# Старый интерфейс CombatSession сохраняет работу и сразу передаёт HP герою.
	var legacy_hero := HeroState.new(HeroCatalog.get_hero("petushan"))
	var old_hp: int = legacy_hero.health
	var combat := CombatSession.new(monster, legacy_hero, null, 42)
	assert(combat.battle_state.get_hero() != null)
	assert(combat.enemy_health == monster.max_health)
	assert(combat.hero_attack(1) == maxi(AbilityExecutor.preview_damage(combat.battle_state.get_hero(), AbilityCatalog.get_ability("basic_strike"), AbilityCatalog.get_ability("basic_strike").effects[0]) - monster.defense, 0))
	assert(legacy_hero.health == old_hp - combat.last_counter_damage)
	assert(combat.battle_state.get_hero().health == legacy_hero.health)
	assert(combat.hero == legacy_hero)

	var doomed := HeroState.new(HeroCatalog.get_hero("petushan"))
	doomed.health = 1
	var defeat := CombatSession.new(monster, doomed, null, 42)
	defeat.hero_attack(1)
	assert(defeat.is_defeat and doomed.health == 0)
	assert(defeat.hero_attack(1) == 0)

	var finisher := CombatSession.new(monster, HeroState.new(HeroCatalog.get_hero("petushan")), null, 42)
	for index in range(30):
		if finisher.is_victory or finisher.is_defeat:
			break
		finisher.hero_attack(1000)
	assert(finisher.is_victory and not finisher.is_defeat)
	assert(finisher.battle_state.events.size() >= 1)
	assert(finisher.hero_attack(1) == 0)
	quit()
