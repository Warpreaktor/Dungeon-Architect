extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var issues := ContentWorkshopAudit.scan()
	for issue in issues:
		assert(issue.has("severity") and issue.has("category") and issue.has("id"))
		assert(issue.has("field") and issue.has("message"))
		assert(issue["severity"] in [ContentWorkshopAudit.ERROR, ContentWorkshopAudit.WARNING])
		assert(issue["severity"] != ContentWorkshopAudit.ERROR)
	var greb := ContentCatalog.get_resource(ContentCatalog.HERO, "petushan") as HeroDefinition
	assert(greb != null)
	var modified := greb.duplicate(true) as HeroDefinition
	modified.personal_ability_ids.append("unknown_battle_ability")
	modified.starting_weapon_id = "unknown_weapon"
	var broken := ContentWorkshopAudit.check_resource(ContentCatalog.HERO, "petushan", modified)
	assert(_has_problem(broken, "personal_ability_ids", "unknown_battle_ability"))
	assert(_has_problem(broken, "starting_weapon_id", "unknown_weapon"))
	modified.hero_id = "wrong_id"
	broken = ContentWorkshopAudit.check_resource(ContentCatalog.HERO, "petushan", modified)
	assert(_has_problem(broken, "hero_id", "не соответствует"))
	var ability := ContentCatalog.get_resource(ContentCatalog.ABILITY, "petushan_peck_while_hot") as AbilityDefinition
	assert(ability != null)
	var modified_ability := ability.duplicate(true) as AbilityDefinition
	modified_ability.description = "Описание {unknown_variable}"
	var broken_description := ContentWorkshopAudit.check_resource(ContentCatalog.ABILITY, ability.ability_id, modified_ability)
	assert(_has_problem(broken_description, "description", "unknown_variable"))
	modified_ability.description = ""
	broken_description = ContentWorkshopAudit.check_resource(ContentCatalog.ABILITY, ability.ability_id, modified_ability)
	assert(not _has_problem(broken_description, "description", "unknown_variable"))
	modified_ability.effects[0].kind = -1
	broken_description = ContentWorkshopAudit.check_resource(ContentCatalog.ABILITY, ability.ability_id, modified_ability)
	assert(not broken_description.is_empty())
	assert(not ContentWorkshopAudit.check_resource("unknown", "anything", greb).is_empty())
	assert(not ContentWorkshopAudit.check_resource(ContentCatalog.ITEM, "none", null).is_empty())
	print("Content audit: %d findings; validation and references OK" % issues.size())
	quit()


func _has_problem(issues: Array[Dictionary], field: String, message: String) -> bool:
	for issue in issues:
		if issue["field"] == field and str(issue["message"]).contains(message):
			return true
	return false
