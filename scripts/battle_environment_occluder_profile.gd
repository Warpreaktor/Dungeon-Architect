class_name BattleEnvironmentOccluderProfile
extends Resource

@export var occluder_id: String = ""
@export var polygon: PackedVector2Array = PackedVector2Array()
@export var closed: bool = true
@export var cull_mode: OccluderPolygon2D.CullMode = OccluderPolygon2D.CULL_DISABLED
