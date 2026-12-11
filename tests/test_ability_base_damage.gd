extends SceneTree


func _initialize() -> void:
	var luma := BattleParticipant.from_hero(HeroState.new(HeroCatalog.get_hero("luma")))
	var spear := AbilityCatalog.get_ability("luma_star_spear")
	var spear_effect := spear.effects[0] as AbilityEffectDefinition
	assert(spear_effect.base_damage == 7)
	assert(spear_effect.effective_base_damage() == 7)
	assert(AbilityExecutor.preview_damage(luma, spear, spear_effect) == 13)
	luma.outgoing_damage_multiplier = 1.5
	assert(AbilityExecutor.preview_damage(luma, spear, spear_effect) == 19)
	var spark := AbilityCatalog.get_ability("luma_wandering_spark")
	var spark_effect := spark.effects[0] as AbilityEffectDefinition
	assert(spark_effect.base_damage == -1)
	assert(spark_effect.effective_base_damage() == spark_effect.amount)
	print("Ability base damage and multiplier hooks OK")
	quit()
