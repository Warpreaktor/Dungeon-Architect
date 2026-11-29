class_name DungeonGenerationService
extends RefCounted


static func generate(parameters: DungeonGenerationParameters) -> Dictionary:
	if parameters == null or parameters.to_dict().is_empty():
		return {"ok": false, "error": "invalid_parameters"}
	var graph_result := DungeonGenerationGraphBuilder.build(parameters)
	if not graph_result["ok"]:
		return {"ok": false, "error": graph_result["error"], "seed": parameters.to_dict()["seed"], "validation": graph_result}
	var draft := DungeonGenerationDraft.new(parameters)
	draft.graph = graph_result["graph"]
	var validation := DungeonGenerationGeometryBuilder.build(draft)
	if not validation["ok"]:
		return {"ok": false, "error": validation["error"], "seed": parameters.to_dict()["seed"], "validation": validation}
	return {
		"ok": true,
		"draft": draft,
		"seed": parameters.to_dict()["seed"],
		"validation": validation
	}
