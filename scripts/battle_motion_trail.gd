extends Node2D

@export var width_fraction: float = 0.14
@export var length_fraction: float = 0.9
@export var tail_color: Color = Color("080d22")
@export var middle_color: Color = Color("1745aa")
@export var head_color: Color = Color("29c5ff")
@export var core_color: Color = Color("b9f1ff")

var _lines: Array[Line2D] = []
var _origin: Vector2
var _destination: Vector2
var _height: float
var _lift: float


func _ready() -> void:
	for i in range(3):
		var line := Line2D.new()
		line.antialiased = true
		line.joint_mode = Line2D.LINE_JOINT_ROUND
		var shape := Curve.new()
		shape.add_point(Vector2(0.0, 0.0))
		shape.add_point(Vector2(0.38, 0.65))
		shape.add_point(Vector2(0.82, 1.0))
		shape.add_point(Vector2(1.0, 0.18))
		line.width_curve = shape
		var gradient := Gradient.new()
		gradient.offsets = PackedFloat32Array([0.0, 0.25, 0.62, 1.0])
		gradient.colors = PackedColorArray([Color(tail_color, 0.0), tail_color, middle_color, head_color if i == 0 else core_color])
		line.gradient = gradient
		add_child(line)
		_lines.append(line)
	clear()


func begin(origin: Vector2, destination: Vector2, height: float, lift: float) -> void:
	_origin = origin
	_destination = destination
	_height = maxf(height, 1.0)
	_lift = lift
	modulate.a = 1.0
	show()
	advance(0.0)


func advance(progress: float, fade_end: bool = false) -> void:
	var p := clampf(progress, 0.0, 1.0)
	var distance := _origin.distance_to(_destination)
	if distance < 1.0 or p <= 0.0:
		for line in _lines:
			line.clear_points()
		return
	var span := minf(1.0, _height * length_fraction / distance)
	var tail := maxf(0.0, p - span)
	var normal := (_destination - _origin).normalized().orthogonal()
	for i in range(_lines.size()):
		var points := PackedVector2Array()
		var offset := (float(i) - 1.0) * _height * 0.085
		for j in range(17):
			var t := lerpf(tail, p, float(j) / 16.0)
			var path := _origin.lerp(_destination, t) - Vector2(0.0, sin(t * PI) * _lift)
			var ripple := sin(t * 11.0 + float(i) * 2.0) * _height * 0.015
			points.append(path + normal * (offset + ripple))
		var line := _lines[i]
		line.width = _height * width_fraction * (1.0 if i == 0 else 0.28)
		line.points = points
	modulate.a = 1.0 - smoothstep(0.72, 1.0, p) if fade_end else 1.0


func fade(progress: float) -> void:
	modulate.a = 1.0 - clampf(progress, 0.0, 1.0)


func clear() -> void:
	hide()
	for line in _lines:
		line.clear_points()
