class_name MonsterAiContext
extends RefCounted

var definition: MonsterDefinition
var actor_id: String
var battle_context: BattleContext
var round_number: int
var turn_number: int
var memory: MonsterAiMemory
var rng: RandomNumberGenerator:
	get:
		return battle_context.rng


func _init(context: BattleContext, id: String, round_index: int = 0, turn_index: int = 0, monster_definition: MonsterDefinition = null) -> void:
	definition = monster_definition
	battle_context = context
	actor_id = id
	round_number = round_index
	turn_number = turn_index
	memory = context.get_participant(id).ai_memory
