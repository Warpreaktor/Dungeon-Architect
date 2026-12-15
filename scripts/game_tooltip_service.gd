extends Node

const HOVER_LAYER = preload("res://scripts/game_tooltip_hover.gd")


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().node_added.connect(_on_node_added)
	_install.call_deferred(get_tree().root.get_instance_id())


func _on_node_added(node: Node) -> void:
	if node is Window:
		_install.call_deferred(node.get_instance_id())


func _install(window_id: int) -> void:
	var window := instance_from_id(window_id) as Window
	if not is_instance_valid(window) or not window.is_inside_tree() or window.has_node("GameTooltipHover"):
		return
	var layer := HOVER_LAYER.new()
	layer.name = "GameTooltipHover"
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	window.add_child(layer)
