@tool
class_name BattleActorView
extends BattleFigureSlot

@export_group("Editor preview")
@export var preview_profile: CombatVisualProfile
@export var preview_faces_right: bool = true
@export var preview_resource_kind: BattleResourceBar.Kind = BattleResourceBar.Kind.HERO_HEALTH
var _preview_profile: CombatVisualProfile
var _preview_faces_right: bool
var resource_meter: HealthMeter
var turn_marker: Panel
var _resource_placeholder: Control
var _resource_width: float
var _resource_gap: float
var _resource_height: float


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
	if Engine.is_editor_hint():
		resource_meter.set_preview_battle_style(preview_resource_kind)


func preview_figure() -> void:
	if not Engine.is_editor_hint() or preview_profile == null:
		return
	if _preview_profile != preview_profile or _preview_faces_right != preview_faces_right:
		_preview_profile = preview_profile
		_preview_faces_right = preview_faces_right
		apply_figure(preview_profile, preview_faces_right)
		var rig := BattleFigureLayout.rig_playback(portrait)
		if rig is CombatRigController:
			rig.initialize_playback()
		BattleFigureLayout.set_idle_rig_playing(portrait, false)
	var indicator := turn_marker.get_node("ActiveTurnIndicator") as ActiveTurnIndicator
	turn_marker.show_behind_parent = true
	BattleFigureLayout.fit_active_marker(turn_marker, indicator, preview_profile)


func apply_figure(profile: CombatVisualProfile, faces_right: bool) -> bool:
	portrait.remove_meta(&"combat_figure")
	portrait.remove_meta(&"combat_profile")
	var texture := BattleFigureLayout.idle_texture(profile)
	BattleFigureLayout.set_idle_rig(portrait, profile, texture)
	if texture == null:
		return false
	portrait.texture = texture
	portrait.flip_h = profile.should_flip(faces_right)
	if Engine.is_editor_hint() and portrait is BattleFigureImage:
		portrait.preview_visual_profile = profile
		portrait.preview_texture_active = true
		portrait.notify_property_list_changed()
	else:
		portrait.set_meta(&"combat_figure", true)
		portrait.set_meta(&"combat_profile", profile)
	return true


func attach_resources(meter: HealthMeter, space: Control) -> void:
	if resource_meter == meter and _resource_placeholder == space:
		return
	resource_meter = meter
	_resource_placeholder = space
	meter.set_anchors_preset(Control.PRESET_TOP_LEFT)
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
	_place_resources()


func _place_portrait() -> void:
	super._place_portrait()
	_place_resources()


func _place_resources() -> void:
	if not is_instance_valid(resource_meter) or not is_instance_valid(portrait):
		return
	var anchor := portrait.position + BattleFigureLayout.ground_point(portrait)
	var profile := BattleFigureLayout.combat_profile(portrait)
	var marker_bottom := 0.0
	if profile != null:
		var indicator := turn_marker.get_node_or_null("ActiveTurnIndicator") as ActiveTurnIndicator if is_instance_valid(turn_marker) else null
		marker_bottom = maxf(0.0, BattleFigureLayout.marker_rect(portrait, profile, indicator).end.y)
	_resource_gap = maxf(minimum_resource_gap, _side * resource_gap_fraction)
	var width := minf(size.x, _resource_width) if _resource_width > 0.0 else size.x
	resource_meter.size = Vector2(maxf(width, 1.0), _resource_height)
	resource_meter.position = Vector2(anchor.x - resource_meter.size.x * 0.5, anchor.y + marker_bottom + _resource_gap)
	if _resource_placeholder != null:
		_resource_placeholder.custom_minimum_size.y = maxf(0.0, resource_meter.position.y + resource_meter.size.y - custom_minimum_size.y)
