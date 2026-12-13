extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var context := GameSession.new()
	assert(context._generation_forecast_profile == DungeonHeroForecastProfile.default_profile())
	var replacement := DungeonHeroForecastProfile.new()
	context._generation_forecast_profile = replacement
	assert(context._generation_forecast_profile == replacement)
	var item := ItemCatalog.get_item("sword")
	assert(DungeonRewardValue.evaluate_item(item).valid)
	var rewards: Array = [{"item_id": "gold", "quantity": 3}]
	assert(DungeonRewardValue.evaluate_rewards(rewards).valid)
	assert(DungeonRewardProgression.eligible_weights({"sword": 5}, 1.0).get("sword", 0) == 5)
	for path in ["res://scripts/expedition_preparation.gd", "res://scripts/dungeon_reward_service.gd", "res://scripts/dungeon_trap_generation_service.gd", "res://scripts/dungeon_trap_budget.gd"]:
		var script := load(path) as GDScript
		assert(script != null and script.can_instantiate())
	print("Reward script dependencies: OK")
	quit()
