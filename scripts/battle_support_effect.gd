class_name BattleSupportEffect
extends Node2D

var _catalog: BattleEffectCatalog
var _color: Color
var _radius: float
var _progress: float


func configure(catalog: BattleEffectCatalog, color: Color, reference_height: float) -> void:
	_catalog = catalog
	_color = color
	_radius = reference_height * catalog.support_radius_fraction
	z_index = 2


func advance(seconds: float) -> void:
	_progress = clampf(seconds / _catalog.support_seconds, 0.0, 1.0)
	queue_redraw()


func _draw() -> void:
	if _catalog == null or _progress >= 1.0:
		return
	var fade := 1.0 - _progress
	var radius := _radius * lerpf(0.45, 1.15, _progress)
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 48, Color(_color, fade * 0.75), maxf(1.0, _radius * 0.045), true)
	for i in _catalog.support_particles:
		var angle := TAU * float(i) / float(_catalog.support_particles) + _progress
		var point := Vector2.from_angle(angle) * radius - Vector2(0, _radius * _progress * 0.4)
		draw_circle(point, maxf(1.0, _radius * 0.045 * fade), Color(_color, fade), true, -1.0, true)
