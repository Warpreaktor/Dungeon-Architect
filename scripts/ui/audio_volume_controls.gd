class_name AudioVolumeControls
extends VBoxContainer

var _manager: GameAudioManager
var _sliders: Dictionary = {}
var _values: Dictionary = {}


func _ready() -> void:
	_manager = GameAudioManager.instance(get_tree())
	if _manager == null:
		hide()
		return
	for channel in GameAudioManager.CHANNELS:
		var row := get_node(NodePath(String(channel)))
		var value_label: Label = row.get_node("Header/Value")
		var slider: HSlider = row.get_node("Slider")
		_sliders[channel] = slider
		_values[channel] = value_label
		_update_volume(channel, _manager.channel_volume(channel))
		slider.value_changed.connect(_on_slider_changed.bind(channel))
	_manager.volume_changed.connect(_update_volume)


func _on_slider_changed(value: float, channel: StringName) -> void:
	_manager.set_channel_volume(channel, value / 100.0)


func _update_volume(channel: StringName, value: float) -> void:
	var slider: HSlider = _sliders[channel]
	var label: Label = _values[channel]
	var percent: int = roundi(value * 100.0)
	slider.set_value_no_signal(percent)
	label.text = "%d%%" % percent
