extends Node

@export var base_sprites: Array[NodePath] = []
@export var alternate_sprites: Array[NodePath] = []
@export_range(0.0, 1.0, 0.01) var weight: float = 0.0:
	set(value):
		weight = clampf(value, 0.0, 1.0)
		if is_node_ready():
			_apply_weight()

var _base: Array[Sprite2D] = []
var _alternate: Array[Sprite2D] = []


func _ready() -> void:
	for path in base_sprites:
		_base.append(get_node(path) as Sprite2D)
	for path in alternate_sprites:
		_alternate.append(get_node(path) as Sprite2D)
	_apply_weight()


func _apply_weight() -> void:
	for sprite in _base:
		sprite.modulate.a = 1.0 - weight
	for sprite in _alternate:
		sprite.modulate.a = weight
		sprite.visible = weight > 0.0
