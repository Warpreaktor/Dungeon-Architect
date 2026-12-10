extends SceneTree

func _initialize() -> void:
	call_deferred("_check")


func _check() -> void:
	var scene: PackedScene = load("res://scenes/battle_view.tscn") as PackedScene
	var hero := HeroState.new(HeroCatalog.get_hero("volcha"))
	assert(not hero.save_action_slots(["wolf_feint", "guard", "basic_strike"]))
	var view: BattleView = scene.instantiate() as BattleView
	root.add_child(view)
	view.begin(CombatSession.new(MonsterCatalog.get_monster("hunter"), hero), hero)
	assert(hero.get_saved_action_slots() == [hero.definition.personal_ability_ids[0], hero.definition.personal_ability_ids[1], ""])
	assert((view.get_node("%HeroDefenseValue") as Label).text == "0")
	assert((view.get_node("%EnemyDefenseValue") as Label).text == "0")
	view._display_phase_event({"type": "block", "actor_id": "enemy", "target_id": "enemy", "armor": 2})
	assert((view.get_node("%EnemyDefenseValue") as Label).text == "0 / 2")
	view._set_block_display("enemy", 0)
	assert((view.get_node("%EnemyDefenseValue") as Label).text == "0")
	var yours: BattleAbilityBar = view._sequence_slots
	var theirs: HBoxContainer = view._enemy_sequence_slots
	assert(yours.get_child_count() == 3)
	assert(theirs.get_child_count() == view._enemy_chain.size())
	assert(AbilityCatalog.get_ability("rest") == null)
	assert(not ResourceLoader.exists("res://assets/abilities/rest.png"))
	assert(view._hero_chain == [hero.definition.personal_ability_ids[0], hero.definition.personal_ability_ids[1], AbilityCatalog.UNARMED_ABILITY_ID])
	view.queue_free()
	quit()
