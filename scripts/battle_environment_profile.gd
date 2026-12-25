@tool
class_name BattleEnvironmentProfile
extends Resource

@export var environment_id: String = ""
@export var display_name: String = ""
@export var background: Texture2D
@export var backdrop_color: Color = Color("#12151c")
@export var background_tint: Color = Color.WHITE
@export var crop_alignment: Vector2 = Vector2(0.5, 0.5)
@export_range(0.0, 1.0, 0.01) var ground_line: float = 0.67
@export var anchors: Dictionary[String, Vector2] = {}
@export var layers: Array[BattleEnvironmentLayer] = []
@export var environment_scene: PackedScene
@export var ambient_tint: Color = Color.WHITE
@export var lights: Array[BattleEnvironmentLightProfile] = []
@export var background_normal: Texture2D
@export var occluders: Array[BattleEnvironmentOccluderProfile] = []
@export var fog_layers: Array[BattleEnvironmentFogProfile] = []
@export var ambient_particles: Array[BattleEnvironmentParticleProfile] = []
@export var figure_shadows: BattleEnvironmentShadowProfile
@export var reactions: BattleEnvironmentReactionProfile

@export_range(0.0, 0.25, 0.01) var parallax_overscan: float = 0.0
@export var parallax_depths: Vector3 = Vector3.ZERO
@export var parallax_idle_amplitude: Vector2 = Vector2.ZERO
@export_range(0.0, 2.0, 0.01) var parallax_idle_speed: float = 0.3


func is_valid() -> bool:
	return is_usable(self)


static func is_usable(value: BattleEnvironmentProfile) -> bool:
	return value != null and ResourceCatalog.is_valid_id(value.environment_id) and value.background != null and value.background.get_size().x > 0.0 and value.background.get_size().y > 0.0
