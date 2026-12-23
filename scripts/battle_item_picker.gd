class_name BattleItemPicker
extends PanelContainer

## Компактный пояс зелий. Не изменяет GameSession самостоятельно.
signal item_selected(item_id: String)
signal closed
signal info_requested(content: String)

var _item_list: VBoxContainer
var _scroll: ScrollContainer
var _close_button: Button


func _ready() -> void:
	_close_button = %Close
	_scroll = %Scroll
	_item_list = %Items
	_close_button.pressed.connect(func() -> void: closed.emit())


func refresh_items(session: GameSession, participant: BattleParticipant, available_height: float = INF) -> void:
	for child in _item_list.get_children():
		_item_list.remove_child(child)
		child.queue_free()
	if session == null or session.hero == null:
		return
	var entries: Array[String] = session.combat_item_ids()
	for item_id in entries:
		var item: ItemDefinition = ItemCatalog.get_item(item_id)
		var count: int = int(session.carried_items.get(item_id, 0))
		var choice := Button.new()
		choice.text = "%s   ×%d" % [item.display_name, count]
		choice.icon = item.icon
		choice.expand_icon = true
		choice.clip_text = true
		choice.alignment = HORIZONTAL_ALIGNMENT_LEFT
		choice.add_theme_constant_override("icon_max_width", 32)
		choice.custom_minimum_size = Vector2(282, 52)
		choice.tooltip_text = item.get_description()
		var reason := GameSession.combat_item_unavailable_reason(item, participant)
		if not reason.is_empty():
			choice.disabled = true
			choice.tooltip_text += "\n" + reason
		choice.pressed.connect(_choose.bind(item_id))
		var row := HBoxContainer.new()
		choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		choice.custom_minimum_size.x = 0.0
		row.add_child(choice)
		var info := Button.new()
		info.text = "ⓘ"
		info.custom_minimum_size = Vector2(46, 46)
		info.pressed.connect(_request_info.bind(choice))
		row.add_child(info)
		_item_list.add_child(row)
	_scroll.custom_minimum_size.y = minf(minf(268.0, maxf(56.0, available_height - 90.0)), maxf(56.0, float(entries.size()) * 57.0))
	reset_size()


func _choose(item_id: String) -> void:
	item_selected.emit(item_id)


func _request_info(choice: Button) -> void:
	info_requested.emit(choice.tooltip_text)
