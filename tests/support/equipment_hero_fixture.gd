extends RefCounted


static func create() -> HeroState:
	var definition := HeroDefinition.new()
	definition.hero_id = "equipment_fixture"
	definition.display_name = "Equipment fixture"
	definition.max_health = 100
	definition.max_energy = 100
	definition.strength = 8
	definition.agility = 4
	return HeroState.new(definition, false)
