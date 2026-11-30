class_name DungeonRewardBudgetRules
extends Resource

@export_range(1, 128, 1) var estimation_samples: int = 8
@export_range(1, 64, 1) var maximum_entries_per_source: int = 3
@export_range(0.0, 4.0, 0.01) var forecast_influence: float = 1.0


func is_valid() -> bool:
	return estimation_samples > 0 and estimation_samples <= 128 and maximum_entries_per_source > 0 and maximum_entries_per_source <= 64 and is_finite(forecast_influence) and forecast_influence >= 0.0
