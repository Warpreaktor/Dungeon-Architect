@tool
class_name BattleAbilityBar
extends HBoxContainer

@export_range(0.01, 1.0) var height_fraction: float = 0.21
@export var minimum_panel_height: float = 100.0
@export var maximum_panel_height: float = 203.0

var _slots: Array[BattleAbilitySlot] = []
var _panel_size := Vector2.ZERO


func prepare_slots(count: int) -> void:
	var capacity: int = $AbilityPanel/Slots.get_child_count()
	var panels := maxi(1, ceili(float(count) / capacity))
	var panel_scene := load($AbilityPanel.scene_file_path) as PackedScene
	while get_child_count() < panels:
		add_child(panel_scene.instantiate())
	while get_child_count() > panels:
		var panel := get_child(get_child_count() - 1)
		remove_child(panel)
		panel.queue_free()
	_slots.clear()
	for panel in get_children():
		for slot in panel.get_node("Slots").get_children():
			slot.visible = _slots.size() < count
			if slot.visible:
				_slots.append(slot)
	fit_available(_panel_size.x, _panel_size.y)


func slot_count() -> int:
	return _slots.size()


func slot_at(index: int) -> BattleAbilitySlot:
	return _slots[index]


func panel_size() -> Vector2:
	return _panel_size


func fit_available(available_width: float, preferred_height: float) -> void:
	if available_width <= 0.0 or preferred_height <= 0.0:
		return
	var reference: Vector2 = $AbilityPanel/Frame.texture.get_size()
	_panel_size = reference * minf(available_width / reference.x, preferred_height / reference.y)
	for panel in get_children():
		panel.custom_minimum_size = _panel_size
