extends SceneTree


func _initialize() -> void:
	var luma := BattleParticipant.from_hero(HeroState.new(HeroCatalog.get_hero("luma")))
	var spear := AbilityCatalog.get_ability("luma_star_spear")
	var spear_effect := spear.effects[0] as AbilityEffectDefinition
	var base := spear_effect.effective_base_damage_range()
	assert(base == spear_effect.base_damage_range)
	var power := AbilityExecutor.preview_damage_range(luma, spear, spear_effect)
	assert(power.minimum < power.maximum)
	assert(AbilityExecutor.preview_damage(luma, spear, spear_effect) == floori(power.average()))
	luma.outgoing_damage_multiplier = 1.5
	var boosted := AbilityExecutor.preview_damage_range(luma, spear, spear_effect)
	assert(boosted.minimum == floori(power.minimum * luma.outgoing_damage_multiplier))
	assert(boosted.maximum == floori(power.maximum * luma.outgoing_damage_multiplier))
	var legacy := AbilityEffectDefinition.new()
	legacy.amount = 3
	assert(legacy.effective_base_damage_range().minimum == legacy.amount)
	assert(legacy.effective_base_damage_range().maximum == legacy.amount)
	print("Ability base damage and multiplier hooks OK")
	quit()
