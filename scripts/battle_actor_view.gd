class_name BattleActorView
extends BattleFigureSlot

var resource_meter: HealthMeter
var turn_marker: Panel
var _resource_placeholder: Control
var _resource_width: float
var _resource_gap: float
var _resource_height: float
var _resource_anchors: Vector4
var _resource_offsets: Vector4
var _resource_reference_side: float


@export var resource_gap_fraction: float = 0.025
@export var minimum_resource_gap: float = 4.0


func setup_visual_nodes() -> void:
	attach($Figure)
	var space := get_parent().get_node_or_null("ResourceSpace") as Control
	if space == null:
		space = get_parent().get_node_or_null("EnemyColumn/ResourceSpace") as Control
	if space == null:
		space = get_parent().get_node_or_null("Column/ResourceSpace") as Control
	attach_resources($ResourceMeter, space)
	set_turn_marker($Figure/TurnFrame)


func apply_figure(profile: CombatVisualProfile, faces_right: bool) -> bool:
	portrait.remove_meta(&"combat_figure")
	portrait.remove_meta(&"combat_profile")
	var texture := BattleFigureLayout.idle_texture(profile)
	BattleFigureLayout.set_idle_rig(portrait, profile, texture)
	if texture == null:
		return false
	portrait.texture = texture
	portrait.flip_h = profile.should_flip(faces_right)
	portrait.set_meta(&"combat_figure", true)
	portrait.set_meta(&"combat_profile", profile)
	return true


func attach_resources(meter: HealthMeter, space: Control) -> void:
	if resource_meter == meter and _resource_placeholder == space:
		return
	resource_meter = meter
	_resource_placeholder = space
	_resource_reference_side = maxf(custom_minimum_size.y, 1.0)
	_resource_anchors = Vector4(meter.anchor_left, meter.anchor_top, meter.anchor_right, meter.anchor_bottom)
	_resource_offsets = Vector4(meter.offset_left, meter.offset_top, meter.offset_right, meter.offset_bottom)
	meter.set_anchors_preset(Control.PRESET_TOP_LEFT)
	meter.minimum_size_changed.connect(_refresh_resource_space)
	_refresh_resource_space()


func set_turn_marker(value: Panel) -> void:
	turn_marker = value


func fit_resources(width: float, font_size: int, height_limit: float) -> void:
	if resource_meter == null:
		return
	_resource_width = width
	var authored_width := width * (_resource_anchors.z - _resource_anchors.x) + (_resource_offsets.z - _resource_offsets.x) * _side / _resource_reference_side
	resource_meter.fit_battle_style(maxf(authored_width, 1.0), font_size, height_limit)
	_refresh_resource_space()
	_place_portrait()


func _refresh_resource_space() -> void:
	if not is_instance_valid(resource_meter):
		return
	_resource_height = resource_meter.get_combined_minimum_size().y
	_place_resources()


func _place_portrait() -> void:
	super._place_portrait()
	_place_resources()


func _place_resources() -> void:
	if not is_instance_valid(resource_meter) or not is_instance_valid(portrait) or _side <= 0.0:
		return
	var anchor := portrait.position + BattleFigureLayout.ground_point(portrait)
	var profile := BattleFigureLayout.combat_profile(portrait)
	var marker_bottom := 0.0
	if profile != null:
		var indicator := turn_marker.get_node_or_null("ActiveTurnIndicator") as ActiveTurnIndicator if is_instance_valid(turn_marker) else null
		marker_bottom = maxf(0.0, BattleFigureLayout.marker_rect(portrait, profile, indicator).end.y)
	_resource_gap = maxf(minimum_resource_gap, _side * resource_gap_fraction)
	var available := minf(size.x, _resource_width) if _resource_width > 0.0 else size.x
	var factor := _side / _resource_reference_side
	var left := available * (_resource_anchors.x - 0.5) + _resource_offsets.x * factor
	var right := available * (_resource_anchors.z - 0.5) + _resource_offsets.z * factor
	var top := _side * (_resource_anchors.y - 1.0) + _resource_offsets.y * factor
	resource_meter.size = Vector2(maxf(right - left, 1.0), _resource_height)
	resource_meter.position = Vector2(anchor.x + (left + right - resource_meter.size.x) * 0.5, anchor.y + marker_bottom + _resource_gap + top)
	if _resource_placeholder != null:
		_resource_placeholder.custom_minimum_size.y = maxf(0.0, resource_meter.position.y + resource_meter.size.y - custom_minimum_size.y)
