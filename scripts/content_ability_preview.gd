class_name ContentAbilityPreview
extends RefCounted

static func owners_for(ability_id: String) -> Array[Dictionary]:
	var owners: Array[Dictionary] = []
	for category in [ContentCatalog.HERO, ContentCatalog.MONSTER]:
		for resource_id in ContentCatalog.list_ids(category):
			if not ContentCatalog.ability_ids_for(category, resource_id).has(ability_id):
				continue
			var resource := ContentCatalog.get_resource(category, resource_id)
			owners.append({"category": category, "id": resource_id, "name": ContentWorkshopIndex.display_name(category, resource_id, resource)})
	return owners


static func participant(category: String, resource_id: String) -> BattleParticipant:
	match category:
		ContentCatalog.HERO:
			var hero := ContentCatalog.get_resource(category, resource_id) as HeroDefinition
			return BattleParticipant.from_hero(HeroState.new(hero)) if hero != null and hero.validation_error().is_empty() else null
		ContentCatalog.MONSTER:
			var monster := ContentCatalog.get_resource(category, resource_id) as MonsterDefinition
			return BattleParticipant.from_monster(monster) if monster != null else null
	return null


static func draft(ability: AbilityDefinition, edited: Resource, changes: Dictionary) -> AbilityDefinition:
	if ability == null:
		return null
	var copy := ability.duplicate(true) as AbilityDefinition
	if copy == null:
		return null
	var destination: Resource = copy
	if edited != null and edited != ability:
		var effect_index := ability.effects.find(edited)
		if effect_index >= 0:
			destination = copy.effects[effect_index]
		elif ability.description_data == edited:
			destination = copy.description_data
		else:
			return copy
	for key in changes:
		var property_name := str(key).get_slice(".", 0)
		if str(key).contains("."):
			var dictionary := destination.get(property_name) as Dictionary
			if dictionary == null:
				continue
			dictionary = dictionary.duplicate(true)
			dictionary[str(key).substr(property_name.length() + 1)] = changes[key]
			destination.set(property_name, dictionary)
		else:
			destination.set(property_name, changes[key])
	return copy


static func description(ability: AbilityDefinition, actor: BattleParticipant = null) -> String:
	if ability == null:
		return ""
	return ability.get_description(actor)


static func mechanics(ability: AbilityDefinition) -> PackedStringArray:
	return AbilityMechanicsText.mechanics(ability)


static func outcome(ability: AbilityDefinition, actor: BattleParticipant, target: BattleParticipant) -> PackedStringArray:
	var lines := PackedStringArray()
	if ability == null or actor == null:
		return lines
	for index in ability.effects.size():
		var effect := ability.effects[index]
		if effect == null:
			continue
		var recipient := actor if effect.recipient == AbilityEffectDefinition.Recipient.SELF else target
		match effect.kind:
			AbilityEffectDefinition.Kind.DAMAGE:
				var raw := AbilityExecutor.preview_damage_range(actor, ability, effect, target)
				lines.append("Эффект %d · Урон до защиты: %s" % [index + 1, DescriptionTemplate.damage_range(raw)])
			AbilityEffectDefinition.Kind.BLOCK:
				lines.append("Эффект %d · Блок: %s" % [index + 1, DescriptionTemplate.number(actor.preview_block_armor(effect.amount))])
			AbilityEffectDefinition.Kind.HEAL:
				if recipient != null:
					lines.append("Эффект %d · Восстановление HP: %s" % [index + 1, DescriptionTemplate.number(effect.healing_amount(recipient))])
			AbilityEffectDefinition.Kind.APPLY_STATUS:
				lines.append("Эффект %d · %s %s" % [index + 1, effect.status_label if not effect.status_label.is_empty() else effect.status_id, effect.status_duration_description()])
	return lines
