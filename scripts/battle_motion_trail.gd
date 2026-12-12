class_name BattleMotionTrail
extends Node2D

const TINT_SHADER = preload("res://shaders/battle_motion_trail.gdshader")

@export_range(1, 12, 1) var clone_count: int = 5
@export_range(0.01, 1.0, 0.01) var spacing_fraction: float = 0.15
@export_range(0.0, 1.0, 0.01) var opacity: float = 0.8
@export var head_color: Color = Color("74ebff")
@export var tail_color: Color = Color("08111f")

var _clones: Array[Sprite2D] = []
var _origin: Vector2
var _destination: Vector2
var _offset: Vector2
var _spacing: float
var _lift: float


func _ready() -> void:
	var tint := ShaderMaterial.new()
	tint.shader = TINT_SHADER
	for i in range(clone_count):
		var clone := Sprite2D.new()
		clone.centered = false
		clone.material = tint
		add_child(clone)
		move_child(clone, 0)
		_clones.append(clone)
	clear()


func begin(texture: Texture2D, origin: Vector2, destination: Vector2, size: Vector2,
		anchor: Vector2, flip_h: bool, lift: float) -> void:
	clear()
	if texture == null or size.x <= 0.0 or size.y <= 0.0 or origin.is_equal_approx(destination):
		return
	_origin = origin
	_destination = destination
	_offset = CombatVisualPose.point_offset(anchor, size, flip_h)
	_spacing = maxf(size.y * spacing_fraction, 1.0)
	_lift = lift
	for clone in _clones:
		clone.texture = texture
		clone.scale = size / texture.get_size()
		clone.flip_h = flip_h
	modulate.a = 1.0
	show()
	advance(0.0)


func advance(progress: float, fade_end: bool = false) -> void:
	if not visible:
		return
	var p := clampf(progress, 0.0, 1.0)
	var distance := _origin.distance_to(_destination)
	for i in range(_clones.size()):
		var clone := _clones[i]
		var t := p - _spacing * float(i + 1) / distance
		if t < 0.0:
			clone.hide()
			continue
		var age := float(i) / maxf(float(_clones.size() - 1), 1.0)
		clone.position = _origin.lerp(_destination, t) - Vector2(0.0, sin(t * PI) * _lift) - _offset
		var tint := head_color.lerp(tail_color, age)
		tint.a *= opacity * lerpf(1.0, 0.25, age)
		clone.self_modulate = tint
		clone.show()
	modulate.a = 1.0 - smoothstep(0.72, 1.0, p) if fade_end else 1.0


func fade(progress: float) -> void:
	modulate.a = 1.0 - clampf(progress, 0.0, 1.0)


func clear() -> void:
	hide()
	for clone in _clones:
		clone.hide()
		clone.texture = null
