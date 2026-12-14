extends SceneTree


func _initialize() -> void:
	var hero := HeroState.new(HeroCatalog.get_hero(HeroCatalog.DEFAULT_HERO_ID))
	var actor := BattleParticipant.from_hero(hero)
	for ability_id in AbilityCatalog.list_ids():
		var ability := AbilityCatalog.get_ability(ability_id)
		assert(not BattleAbilityTooltip.describe(ability).strip_edges().is_empty(), ability_id)
	for ability_id in AbilityCatalog.known_ability_ids(actor):
		var ability := AbilityCatalog.get_ability(ability_id)
		assert(not BattleAbilityTooltip.describe(ability, actor).strip_edges().is_empty(), ability_id)
	quit()
