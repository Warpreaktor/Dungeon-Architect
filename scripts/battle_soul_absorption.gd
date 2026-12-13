class_name BattleSoulAbsorption
extends Node2D

const PEARL_SHADER := preload("res://shaders/battle_soul_absorption.gdshader")

@export_range(0.01, 2.0, 0.01) var windup_seconds: float = 0.3
@export_range(0.01, 3.0, 0.01) var travel_seconds: float = 0.85
@export_range(0.0, 2.0, 0.01) var hold_seconds: float = 0.2
@export_range(0.0, 2.0, 0.01) var recover_seconds: float = 0.25
@export_range(1, 8, 1) var echo_count: int = 4
@export_range(0.01, 0.25, 0.01) var echo_delay: float = 0.09
@export_range(0.0, 1.0, 0.01) var opacity: float = 0.85
@export_range(0.0, 0.5, 0.01) var lift_fraction: float = 0.16

var _clones: Array[TextureRect] = []
var _origin: Vector2
var _destination: Vector2
var _source_scale: Vector2
var _lift: float


func begin(source: TextureRect, destination_global: Vector2) -> void:
	if source == null or source.texture == null:
		return
	var transform_from_source := get_global_transform().affine_inverse() * source.get_global_transform()
	_origin = transform_from_source * (source.size * 0.5)
	_destination = to_local(destination_global)
	_source_scale = transform_from_source.get_scale().abs()
	_lift = source.size.y * _source_scale.y * lift_fraction
	for index in range(echo_count + 1):
		var clone := TextureRect.new()
		clone.texture = source.texture
		clone.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		clone.stretch_mode = source.stretch_mode
		clone.flip_h = source.flip_h
		clone.flip_v = source.flip_v
		clone.mouse_filter = Control.MOUSE_FILTER_IGNORE
		clone.size = source.size
		clone.pivot_offset = clone.size * 0.5
		var material := ShaderMaterial.new()
		material.shader = PEARL_SHADER
		clone.material = material
		add_child(clone)
		move_child(clone, 0)
		_clones.append(clone)
	advance(0.0)


func advance(progress: float) -> void:
	var p := clampf(progress, 0.0, 1.0)
	for index in range(_clones.size()):
		var clone := _clones[index]
		var t := p - float(index) * echo_delay
		clone.visible = t >= 0.0 and p < 1.0
		if not clone.visible:
			continue
		var flight := pow(smoothstep(0.13, 1.0, t), 1.35)
		var center := _origin.lerp(_destination, flight) - Vector2(0.0, sin(flight * PI) * _lift)
		clone.position = center - clone.size * 0.5
		clone.scale = _source_scale * lerpf(1.0, 0.015, flight)
		var alpha := opacity * smoothstep(0.0, 0.16, t) * (1.0 - smoothstep(0.8, 1.0, p)) * pow(0.64, float(index))
		var material := clone.material as ShaderMaterial
		material.set_shader_parameter("pearl_phase", t * 5.0 - float(index) * 0.4)
		material.set_shader_parameter("ghost_opacity", alpha)
