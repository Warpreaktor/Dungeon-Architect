class_name BattleEnvironmentParticleProfile
extends Resource

@export var layer_id: String = ""
@export var plane: BattleEnvironmentLayer.LayerPlane = BattleEnvironmentLayer.LayerPlane.FLOOR
@export var bounds: Rect2 = Rect2(0.0, 0.1, 1.0, 0.65)
@export var texture: Texture2D
@export var color: Color = Color(0.78, 0.74, 0.64, 0.45)
@export_range(0, 128) var amount: int = 24
@export_range(0.1, 20.0) var lifetime: float = 7.0
@export var direction: Vector2 = Vector2(1.0, -0.25)
@export_range(0.0, 180.0) var spread: float = 40.0
@export var speed_range: Vector2 = Vector2(0.002, 0.008)
@export var size_range: Vector2 = Vector2(0.001, 0.002)
