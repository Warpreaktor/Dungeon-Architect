class_name BattleActorView
extends BattleFigureSlot

var resource_meter: HealthMeter
var turn_marker: Panel
var _resource_placeholder: Control
var _resource_parent: Control
var _resource_width: float
var _resource_gap: float
var _resource_height: float


func attach_resources(meter: HealthMeter) -> void:
	if resource_meter == meter:
		return
	resource_meter = meter
	_resource_parent = meter.get_parent() as Control
	_resource_placeholder = Control.new()
	_resource_placeholder.name = "ResourceSpace"
	_resource_placeholder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_resource_parent.add_child(_resource_placeholder)
	_resource_parent.move_child(_resource_placeholder, meter.get_index())
	meter.reparent(self, false)
	meter.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	meter.minimum_size_changed.connect(_refresh_resource_space)
	_refresh_resource_space()


func set_turn_marker(value: Panel) -> void:
	turn_marker = value


func fit_resources(width: float, font_size: int, height_limit: float) -> void:
	if resource_meter == null:
		return
	_resource_width = width
	resource_meter.fit_battle_style(width, font_size, height_limit)
	_refresh_resource_space()
	_place_portrait()


func _refresh_resource_space() -> void:
	if not is_instance_valid(resource_meter):
		return
	_resource_height = resource_meter.get_combined_minimum_size().y
	_resource_placeholder.custom_minimum_size.y = _resource_height
	_place_resources()


func _place_portrait() -> void:
	super._place_portrait()
	_place_resources()


func _place_resources() -> void:
	if not is_instance_valid(resource_meter) or not is_instance_valid(portrait):
		return
	var anchor := portrait.position + BattleFigureLayout.ground_point(portrait)
	var profile := portrait.get_meta(&"combat_profile", null) as CombatVisualProfile
	var marker_depth := 0.0
	if profile != null:
		marker_depth = BattleFigureLayout.reference_height(portrait, profile) * profile.idle.height_scale * profile.stance_width_fraction * BattleFigureLayout.MARKER_WIDTH_FACTOR * BattleFigureLayout.MARKER_DEPTH_RATIO
	_resource_gap = maxf(4.0, _side * 0.025)
	var width := minf(size.x, _resource_width) if _resource_width > 0.0 else size.x
	resource_meter.size = Vector2(maxf(width, 1.0), _resource_height)
	resource_meter.position = Vector2(anchor.x - resource_meter.size.x * 0.5, anchor.y + marker_depth * 0.5 + _resource_gap)
	resource_meter.z_index = 1
