extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var standard := AbilityCatalog.get_ability("basic_strike")
	assert(standard.description.is_empty())
	assert(standard.get_description() == standard.get_mechanics_description())
	var greb := AbilityCatalog.get_ability("petushan_peck_while_hot")
	var actor := ContentAbilityPreview.participant(ContentCatalog.HERO, "petushan")
	var target := ContentAbilityPreview.participant(ContentCatalog.MONSTER, "skeleton")
	assert(greb != null and actor != null and target != null)
	assert(ContentAbilityPreview.owners_for(greb.ability_id).any(func(owner: Dictionary) -> bool: return owner["id"] == "petushan"))
	assert(ContentAbilityPreview.description(greb, actor) == greb.get_description(actor))
	var mechanics := "\n".join(ContentAbilityPreview.mechanics(greb))
	assert(mechanics.contains("строго ниже 50%") and mechanics.contains("×1,25"))
	assert(not mechanics.contains("повреждённой броне"))
	var full_damage := AbilityExecutor.preview_damage(actor, greb, greb.effects[0], target)
	assert(full_damage > 0)
	target.health = maxi(target.max_health / 3, 1)
	var injured_damage := AbilityExecutor.preview_damage(actor, greb, greb.effects[0], target)
	assert(injured_damage > full_damage)
	assert("\n".join(ContentAbilityPreview.outcome(greb, actor, target)).contains(str(injured_damage)))
	var changed := ContentAbilityPreview.draft(greb, greb.effects[0], {"target_health_below_percent": 25, "vs_low_health_multiplier": 2.0})
	assert(changed.effects[0].target_health_below_percent == 25)
	assert(changed.effects[0].vs_low_health_multiplier == 2.0)
	assert(greb.effects[0].target_health_below_percent == 50)
	assert("\n".join(ContentAbilityPreview.mechanics(changed)).contains("строго ниже 25%"))
	var buff := AbilityCatalog.get_ability("petushan_not_in_brow_but_eye")
	var buff_rules := "\n".join(ContentAbilityPreview.mechanics(buff))
	assert(buff_rules.contains("-20") and buff_rules.contains("2"))
	assert("\n".join(ContentAbilityPreview.outcome(buff, actor, target)).contains("petushan_accuracy_down"))
	var healed := false
	for ability_id in AbilityCatalog.list_ids():
		var ability := AbilityCatalog.get_ability(ability_id)
		assert(ability != null)
		assert(not ContentAbilityPreview.mechanics(ability).is_empty())
		for effect in ability.effects:
			if effect.kind != AbilityEffectDefinition.Kind.HEAL:
				continue
			var recipient := actor if effect.recipient == AbilityEffectDefinition.Recipient.SELF else target
			assert(recipient != null)
			var expected := effect.healing_amount(recipient)
			var output := "\n".join(ContentAbilityPreview.outcome(ability, actor, target))
			assert(output.contains(str(expected)))
			healed = true
	assert(healed)
	print("Content ability preview: current mechanics, model calculations, draft and full catalog OK")
	quit()
