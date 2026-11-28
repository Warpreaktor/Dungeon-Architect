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
