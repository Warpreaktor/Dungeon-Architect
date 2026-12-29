@tool
class_name BattleActorView
extends BattleFigureSlot

var resource_meter: HealthMeter
var turn_marker: Panel


func setup_visual_nodes() -> void:
	if Engine.is_editor_hint():
		$Figure.set_meta(&"_editor_preview", true)
		$Figure.notify_property_list_changed()
	attach($Figure)
	resource_meter = $ResourceMeter
	turn_marker = $Figure/TurnFrame
	if not resource_meter.resized.is_connected(_fit_resources):
		resource_meter.resized.connect(_fit_resources)
		_fit_resources()


func apply_figure(profile: CombatVisualProfile, faces_right: bool) -> bool:
	portrait.remove_meta(&"combat_figure")
	portrait.remove_meta(&"combat_profile")
	if not BattleFigureLayout.set_idle_rig(portrait, profile):
		_place_portrait()
		return false
	portrait.flip_h = profile.should_flip(faces_right)
	portrait.set_meta(&"combat_figure", true)
	portrait.set_meta(&"combat_profile", profile)
	_place_portrait()
	return true


func set_turn_marker(value: Panel) -> void:
	turn_marker = value


func _fit_resources() -> void:
	if is_instance_valid(resource_meter):
		resource_meter.fit_battle_style(maxf(resource_meter.size.x, 1.0), clampi(roundi(resource_meter.size.x / 8.0), 10, 17), resource_meter.size.y)
