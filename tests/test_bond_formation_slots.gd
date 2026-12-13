extends SceneTree


func _initialize() -> void:
	var boss := MonsterCatalog.get_monster("rabbit_symbiont")
	assert(boss.battle_bond != null)
	var combat := CombatSession.new(boss, HeroState.new())
	combat.set_enemy_formation_slots(["", "", "", "rabbit_symbiont"])
	assert(combat.enemy_formation_positions[combat.battle_state.enemy_id] == 3)
	assert(combat.enemy_formation_positions[combat.battle_state.support_enemy_id] == 2)
	print("Bond formation slots: OK")
	quit()
