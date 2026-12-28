class_name BattleItemPicker
extends PanelContainer

signal item_selected(item_id: String)
signal prepared_item_selected(actor_id: String, slot_index: int, item_id: String)
signal closed
signal info_requested(content: String)

const CHOICE_SCENE := preload("res://scenes/ui/battle/components/battle_item_choice.tscn")

@onready var _item_list: VBoxContainer = %Items
@onready var _prepared_list: VBoxContainer = %PreparedItems
@onready var _scroll: ScrollContainer = %Scroll
@onready var _bag_title: Label = %BagTitle
@onready var _prepared_title: Label = %PreparedTitle


func _ready() -> void:
	%Close.pressed.connect(func() -> void: closed.emit())


func refresh_items(session: GameSession, battle: BattleState, available_height: float = INF) -> void:
	for list in [_item_list, _prepared_list]:
		for child in list.get_children():
			list.remove_child(child)
			child.queue_free()
	if session == null or battle == null:
		return
	var actor_id := battle.combat_item_actor_id()
	var participant := battle.get_participant(actor_id)
	var prepared := session.prepared_combat_items(battle)
	var entries := session.combat_item_ids()
	_prepared_title.visible = not prepared.is_empty()
	_prepared_list.visible = not prepared.is_empty()
	_bag_title.visible = not entries.is_empty()
	_item_list.visible = not entries.is_empty()
	for index: int in prepared:
		var item_id: String = prepared[index]
		_add_choice(_prepared_list, item_id, "", participant, prepared_item_selected.emit.bind(actor_id, index, item_id))
	for item_id in entries:
		var count: int = int(session.carried_items.get(item_id, 0))
		_add_choice(_item_list, item_id, "   ×%d" % count, participant, item_selected.emit.bind(item_id))
	var sections := _scroll.get_child(0) as Control
	_scroll.custom_minimum_size.y = minf(minf(268.0, maxf(56.0, available_height - 90.0)), maxf(56.0, sections.get_combined_minimum_size().y))
	reset_size()


func _add_choice(list: VBoxContainer, item_id: String, suffix: String, participant: BattleParticipant, action: Callable) -> void:
	var item := ItemCatalog.get_item(item_id)
	if item == null:
		return
	var row := CHOICE_SCENE.instantiate() as HBoxContainer
	var choice := row.get_node("Choice") as Button
	var info := row.get_node("Info") as Button
	choice.text = item.display_name + suffix
	choice.icon = item.icon
	choice.tooltip_text = item.get_description()
	var reason := GameSession.combat_item_unavailable_reason(item, participant)
	if not reason.is_empty():
		choice.disabled = true
		choice.tooltip_text += "\n" + reason
	choice.pressed.connect(action)
	info.pressed.connect(func() -> void: info_requested.emit(choice.tooltip_text))
	list.add_child(row)
