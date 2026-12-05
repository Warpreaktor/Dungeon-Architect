class_name MonsterAiTacticModifier
extends MonsterAiModifier


func modify_abilities(context: MonsterAiContext, abilities: Array[String]) -> Array[String]:
	var definition := context.definition
	if definition == null:
		return abilities
	var actor := context.battle_context.get_participant(context.actor_id)
	var profiles: Array[MonsterTacticProfile] = []
	for profile in definition.ai_profiles:
		if profile == null or not profile.accepts(actor) or _profile_abilities(profile, abilities).is_empty():
			continue
		if profiles.is_empty() or profile.priority > profiles[0].priority:
			profiles.clear()
		if profiles.is_empty() or profile.priority == profiles[0].priority:
			profiles.append(profile)
	if profiles.is_empty():
		context.memory.data.erase("tactic_profile_id")
		context.memory.data.erase("tactic_round")
		return abilities
	var current_id: String = str(context.memory.data.get("tactic_profile_id", ""))
	if not definition.reconsider_tactics_each_phase or int(context.memory.data.get("tactic_round", -1)) == context.round_number:
		for profile in profiles:
			if profile.profile_id == current_id:
				return _profile_abilities(profile, abilities)
	var total: int = 0
	for profile in profiles:
		total += maxi(profile.weight, 1)
	var draw := context.rng.randi_range(1, total)
	for profile in profiles:
		draw -= maxi(profile.weight, 1)
		if draw <= 0:
			context.memory.data["tactic_profile_id"] = profile.profile_id
			context.memory.data["tactic_round"] = context.round_number
			return _profile_abilities(profile, abilities)
	return abilities


static func _profile_abilities(profile: MonsterTacticProfile, abilities: Array[String]) -> Array[String]:
	var result: Array[String] = []
	for id in abilities:
		if profile.card_ids.has(id):
			result.append(id)
	return result
