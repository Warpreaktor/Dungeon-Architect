class_name BattleDeliveryEffect
extends Node2D

var config: BattleBeamVisual
var _sprite: Sprite2D
var _length: float
var _height: float
var _progress: float


func configure(definition: BattleBeamVisual) -> void:
	config = definition
	z_index = 3
	if config.texture != null:
		_sprite = Sprite2D.new()
		_sprite.texture = config.texture
		_sprite.centered = false
		_sprite.self_modulate = config.tint
		add_child(_sprite)


func advance(progress: float, origin: Vector2, destination: Vector2, reference_height: float) -> void:
	_progress = clampf(progress, 0.0, 1.0)
	var delta := destination - origin
	_height = maxf(1.0, reference_height * config.height_fraction)
	_length = delta.length() * _progress
	position = origin.lerp(destination, _progress) if config.motion == BattleBeamVisual.Motion.PROJECTILE else origin
	rotation = delta.angle()
	if _sprite != null:
		var texture_size := config.texture.get_size()
		var scale_y := _height / texture_size.y
		if config.motion == BattleBeamVisual.Motion.PROJECTILE:
			_sprite.offset = -texture_size * config.projectile_anchor.clamp(Vector2.ZERO, Vector2.ONE)
			_sprite.scale = Vector2.ONE * scale_y
			_sprite.rotation = TAU * config.projectile_turns * _progress
		else:
			_sprite.offset = Vector2(0, -texture_size.y * 0.5)
			_sprite.scale = Vector2(maxf(_length, 0.001) / texture_size.x, scale_y)
	queue_redraw()


func contact() -> void:
	if config.motion == BattleBeamVisual.Motion.PROJECTILE:
		hide()


func _draw() -> void:
	if config == null or _sprite != null:
		return
	var color := config.tint
	if config.motion == BattleBeamVisual.Motion.EXTEND:
		draw_line(Vector2.ZERO, Vector2(_length, 0), Color(color, 0.22), _height, true)
		draw_line(Vector2.ZERO, Vector2(_length, 0), color, _height * 0.28, true)
	else:
		draw_line(Vector2(-_height * 2.2, 0), Vector2.ZERO, Color(color, 0.36), _height * 0.48, true)
		draw_circle(Vector2.ZERO, _height * 0.5, Color(color, 0.34), true, -1.0, true)
		draw_circle(Vector2.ZERO, _height * 0.25, color.lerp(Color.WHITE, 0.55), true, -1.0, true)
