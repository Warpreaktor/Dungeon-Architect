class_name PlaythroughSaveProfile
extends Resource

@export_range(1, 100, 1, "or_greater") var campaign_slots: int
@export_range(1, 100, 1, "or_greater") var adventure_slots: int
@export_range(1, 3600, 1, "or_greater") var autosave_interval_seconds: int


func is_valid() -> bool:
	return campaign_slots > 0 and adventure_slots > 0 and autosave_interval_seconds > 0


func slot_limit(category: String) -> int:
	match category:
		PlaythroughCategory.CAMPAIGN:
			return campaign_slots
		PlaythroughCategory.ADVENTURE:
			return adventure_slots
		_:
			return 0
