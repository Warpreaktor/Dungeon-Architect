@tool
class_name BattleEnvironmentLayer
extends Resource

enum LayerPlane { BACKGROUND, FLOOR, FOREGROUND }

@export var layer_id: String = ""
@export var plane: LayerPlane = LayerPlane.BACKGROUND
@export var bounds: Rect2 = Rect2(Vector2.ZERO, Vector2.ONE)
@export var texture: Texture2D
@export var normal_map: Texture2D
@export var scene: PackedScene
@export var tint: Color = Color.WHITE
@export var wave_amplitude: Vector2 = Vector2.ZERO
@export_range(0.0, 5.0, 0.01) var wave_speed: float = 0.7
@export_range(0.0, 4.0, 0.01) var wave_cycles: float = 0.65
@export var wave_phase: float = 0.0
@export var wave_pin_top: bool = true
@export_range(-1, 1) var wave_pin_side: int = 0
