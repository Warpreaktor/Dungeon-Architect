class_name AdventureDifficultySettings
extends Resource

@export var profiles: Array[AdventureDifficultyProfile] = []

var level_count: int:
	get:
		return profiles.size()


func is_valid() -> bool:
	if profiles.is_empty():
		return false
	var seen: Dictionary[String, bool] = {}
	for profile in profiles:
		if profile == null or seen.has(profile.difficulty_id) or not profile.is_valid():
			return false
		seen[profile.difficulty_id] = true
	return true


func profile(difficulty_id: String) -> AdventureDifficultyProfile:
	for entry in profiles:
		if entry != null and entry.difficulty_id == difficulty_id:
			return entry
	return null
