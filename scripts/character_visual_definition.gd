class_name CharacterVisualDefinition
extends Resource

@export_file("*.tres") var combat_visual_profile_path: String = ""
@export_file("*.tscn") var map_rig_scene_path: String = ""

var combat_visual_profile: CombatVisualProfile:
	get:
		return ResourceLoader.load(combat_visual_profile_path) as CombatVisualProfile if not combat_visual_profile_path.is_empty() else null

var map_rig_scene: PackedScene:
	get:
		return ResourceLoader.load(map_rig_scene_path) as PackedScene if not map_rig_scene_path.is_empty() else null
