class_name InventoryView
extends CanvasLayer

signal closed
signal item_use_requested(item_id: String, bag_index: int)
signal equipment_changed
signal shop_start_requested

@onready var _card: PanelContainer = %Card
@onready var _columns: Control = %Columns
@onready var _bag: Control = %Bag
@onready var _equipment_area: Control = %EquipmentArea
@onready var _item_tooltip_layer: CanvasLayer = %ItemTooltipLayer
@onready var _item_tooltip: PanelContainer = %ItemTooltip
@onready var _detail_scroll: ScrollContainer = %DetailScroll
@onready var _details: VBoxContainer = %Details
@onready var _tooltip_close: Button = %TooltipClose
@onready var _use_button: Button = %UseButton
@onready var _rest_button: Button = %RestButton
@onready var _repair_button: Button = %RepairButton
@onready var _item_comparison: RichTextLabel = %ItemComparison
@onready var _comparison_separator: HSeparator = %ComparisonSeparator
@onready var _bag_grid: GridContainer = %BagGrid
@onready var _bag_overflow: ScrollContainer = %BagOverflow
@onready var _gold_bar: HBoxContainer = %GoldBar
@onready var _gold_icon: TextureRect = %GoldIcon
@onready var _gold_label: Label = %GoldLabel
@onready var _item_icon: TextureRect = %ItemIcon
@onready var _item_name: Label = %ItemName
@onready var _item_description: RichTextLabel = %ItemDescription
@onready var _item_properties: Label = %ItemProperties
@onready var _price_footer: VBoxContainer = %PriceFooter
@onready var _trade_price: Label = %TradePrice
@onready var _trade_action: Button = %TradeAction
@onready var _shop_upgrade_confirmation: GameConfirmationDialog = %UpgradeConfirmation
@onready var _equip_target: OptionButton = %EquipTarget
@onready var _equip_button: Button = %EquipButton
@onready var _unequip_button: Button = %UnequipButton
@onready var _use_feedback: Label = %UseFeedback
@onready var _mannequin: EquipmentMannequin = %EquipmentMannequin
@onready var _hero_selector: HFlowContainer = %HeroSelector
@onready var _close_button: Button = %CloseButton

var _session: GameSession
var _shop_mode := false
var _shop_shelf: ShopShelf
var _shop_footer: HFlowContainer
var _shop_scroll: ScrollContainer
var _shop_body: BoxContainer
var _shop_pages: HBoxContainer
var _shop_owned_page: Button
var _shop_vendor_page: Button
var _shop_narrow := false
var _shop_page := 0
var _shop_feedback: Tween
var _shop_owned_panel: PanelContainer
var _shop_vendor_panel: PanelContainer
var _shop_owned_filter: OptionButton
var _shop_services: Button
var _shop_owned_title: Label
var _shop_vendor_title: Label
var _shop_owned_gold: HBoxContainer
var _shop_owned_gold_label: Label
var _shop_owned_upgrades: VBoxContainer
var _shop_title: Label
var _shop_filter_member: HeroState
var _shop_category := -1
var _shop_equipped_tiles: Dictionary = {}
var _shop_sale_confirmation: GameConfirmationDialog
var _pending_equipped_sale: Dictionary = {}
var _shop_touch_scroll: ScrollContainer
var _shop_touch_scrolled := false
var _shop_drag_last_y := 0.0
var _inventory_content: VBoxContainer
var _columns_index := 0
var _inventory_grid_spacing := Vector2i.ZERO
var _shop_start: StoneMenuButton
var _shop_exit: StoneMenuButton
var _shop_confirmation: GameConfirmationDialog
var _shop_error: Label
var _shop_offer_source: Control
var _pending_upgrade_quote: Dictionary = {}
var _trade_action_quote: Dictionary = {}
var _trade_actions_parent: Control
var _trade_tooltip_frame: StyleBoxTexture
var _shop_background: TextureRect
var _shop_merchant: Texture2D
var _shop_merchant_region := Rect2()
var _inventory_card_style: StyleBox
var _shop_card_style: StyleBoxFlat
var _shop_panel_style: StyleBoxFlat
var _shop_artwork_loaded := false
var _inventory_tooltip_style: StyleBox
var _shop_tooltip_style: StyleBoxFlat
const SHOP_BACKGROUND_PATH := "res://assets/ui/shop/shop_background.png"
const SHOP_MERCHANT_PATH := "res://assets/ui/shop/merchant_badger.png"
const SHOP_THEME: Theme = preload("res://themes/inventory/shop.tres")
const SHOP_TITLE_FONT := preload("res://themes/battle_display_font.tres")
const TRADE_FRAME_PATH := "res://assets/ui/shop/trade_panel_frame.png"
var _shop_hero_context: HeroState
var _rest_quote: Dictionary = {}
var _repair_quote: Dictionary = {}
@onready var _armament_upgrades: VBoxContainer = %PersonalArmamentUpgrades
var _service_touch_button: Button
var _rest_touch_index := -1
var _rest_touch_started := 0
var _shop_state_signature: Array = []
var _shop_sale_quotes: Dictionary = {}
var _selected_member: HeroState
var _entries: Array[String] = []
var _bag_slots: Array[InventoryGridSlot] = []
var _selector_members: Array[HeroState] = []
var _formation_touch_index: int = -1
var _formation_touch_source: int = -1
var _formation_touch_origin: Vector2
var _formation_touch_dragging: bool = false
var _formation_touch_preview: TextureRect
var _highlighted_index: int = -1
var _selected_instance_id: String = ""
var _selected_item_id: String = ""
var _selected_index: int = -1
var _selected_equipped_slot: String = ""
var _selected_potion_slot := -1
var _selected_armament := false
var _comparison_target: String = ""
var _comparison_text: String = ""
var _bag_cell_size: float = 52.0
var _touch_index: int = -1
var _touch_origin: Vector2
var _touch_started_at: int = 0
var _touch_source: Dictionary = {}
var _touch_dragging: bool = false
var _touch_target: Dictionary = {}
var _touch_preview: TextureRect
var _tooltip_layout_pending: bool = false

const HERO_SELECTOR_BUTTON_SIZE := Vector2(72, 72)
const HERO_SELECTOR_PORTRAIT_MARGIN := 6
const HERO_SELECTOR_STYLE_NORMAL := Color(0.09, 0.13, 0.18, 0.98)
const HERO_SELECTOR_STYLE_HOVER := Color(0.12, 0.18, 0.24, 1.0)
const HERO_SELECTOR_STYLE_SELECTED := Color(0.18, 0.25, 0.32, 1.0)
const HERO_SELECTOR_STYLE_BORDER := Color(0.27, 0.42, 0.56, 1.0)
const HERO_SELECTOR_STYLE_SELECTED_BORDER := Color(0.86, 0.7, 0.4, 1.0)


func _ready() -> void:
	_tooltip_close.pressed.connect(_close_item_tooltip)
	_details.minimum_size_changed.connect(_queue_tooltip_layout)
	_item_tooltip.resized.connect(_reposition_item_tooltip)
	_use_button.pressed.connect(_use_selected)
	_rest_button.pressed.connect(_rest_selected)
	_repair_button.pressed.connect(_repair_selected)
	_close_button.pressed.connect(close_by_player)
	_equip_button.pressed.connect(_equip_selected)
	_unequip_button.pressed.connect(_unequip_selected)
	_equip_target.item_selected.connect(_on_comparison_target_changed)
	_mannequin.item_transferred.connect(_transfer_item)
	_mannequin.slot_selected.connect(_select_equipped)
	_mannequin.prepared_potion_selected.connect(_select_prepared_potion)
	_mannequin.prepared_potion_double_selected.connect(_return_prepared_potion)
	_mannequin.personal_armament_selected.connect(_select_personal_armament)
	for slot: EquipmentSlotControl in _mannequin.slots.values():
		slot.drag_started.connect(_hide_item_tooltip)
	_build_shop_controls()
	_build_trade_tooltip()
	_shop_upgrade_confirmation.ok_button_text = "Улучшить"
	_shop_upgrade_confirmation.confirmed.connect(_confirm_personal_upgrade)
	_shop_upgrade_confirmation.canceled.connect(_cancel_personal_upgrade)
	_columns.resized.connect(_layout_body)
	get_viewport().size_changed.connect(_resize_card)
	_resize_card()
	visibility_changed.connect(_update_shop_music)
	visibility_changed.connect(_sync_tooltip_layer)
	hide()
	_sync_tooltip_layer()
	set_process_input(false)


func open_for(session: GameSession) -> void:
	_open_inventory(session, false)


func open_shop(session: GameSession) -> void:
	_open_inventory(session, true)


func _open_inventory(session: GameSession, shop_mode: bool) -> void:
	if session == null or session.hero == null or (shop_mode and session.expedition != null and session.expedition.departure_confirmed):
		return
	if not is_node_ready():
		_open_inventory.call_deferred(session, shop_mode)
		return
	_cancel_drag()
	if _session != null:
		_session.inventory_member = null
		_session.item_durability_changed.disconnect(_on_durability_changed)
	_session = session
	_shop_mode = shop_mode
	_shop_page = 0
	_shop_sale_confirmation.hide()
	_pending_equipped_sale.clear()
	_cancel_personal_upgrade()
	_set_shop_layout(shop_mode)
	_shop_shelf.visible = shop_mode
	_shop_footer.visible = shop_mode and session.expedition != null
	_close_button.visible = not _shop_footer.visible
	show_shop_error("")
	_close_button.text = ("Сохранить и выйти" if session.expedition != null else "Выйти") if shop_mode else "Закрыть"
	for slot: EquipmentSlotControl in _mannequin.slots.values():
		slot.drop_validator = _can_transfer if shop_mode else Callable()
		slot.double_action_enabled = shop_mode
	if shop_mode:
		_shop_shelf.configure(session)
	else:
		_shop_shelf.clear()
	_session.item_durability_changed.connect(_on_durability_changed)
	_shop_filter_member = null
	_shop_category = -1
	_selected_member = null if shop_mode else session.hero
	_session.inventory_member = _selected_member
	_rebuild_hero_selector()
	if shop_mode:
		_build_shop_filters()
	_hide_item_tooltip()
	_reset_selection()
	_use_feedback.text = ""
	_resize_card()
	_refresh_contents()
	show()
	_update_shop_music()
	_layout_body()
	set_process_input(true)
	set_process(_shop_mode)
	if _shop_footer.visible:
		_shop_start.grab_focus()
	else:
		_close_button.grab_focus()



func _update_shop_music() -> void:
	var audio := GameAudioManager.instance(get_tree())
	if audio == null:
		return
	if visible and _shop_mode:
		audio.begin_shop_music(self)
	else:
		audio.end_shop_music(self)


func _exit_tree() -> void:
	var audio := GameAudioManager.instance(get_tree())
	if audio != null:
		audio.end_shop_music(self)


func _rebuild_hero_selector() -> void:
	_selector_members = PartyFormation.member_slots(_session.party_members())
	if _shop_mode:
		return
	while _hero_selector.get_child_count() < PartyFormation.SLOT_COUNT:
		var index: int = _hero_selector.get_child_count()
		var button := Button.new()
		button.toggle_mode = true
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = HERO_SELECTOR_BUTTON_SIZE
		button.pressed.connect(_select_member_at.bind(index))
		button.set_drag_forwarding(_get_formation_drag.bind(index), _can_drop_formation.bind(index), _drop_formation.bind(index))
		var portrait := TextureRect.new()
		portrait.name = "Portrait"
		portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
		portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		portrait.anchor_right = 1.0
		portrait.anchor_bottom = 1.0
		portrait.offset_left = HERO_SELECTOR_PORTRAIT_MARGIN
		portrait.offset_top = HERO_SELECTOR_PORTRAIT_MARGIN
		portrait.offset_right = -HERO_SELECTOR_PORTRAIT_MARGIN
		portrait.offset_bottom = -HERO_SELECTOR_PORTRAIT_MARGIN
		button.add_child(portrait)
		_hero_selector.add_child(button)
	for index in range(_selector_members.size()):
		var button: Button = _hero_selector.get_child(index) as Button
		var member: HeroState = _selector_members[index]
		var portrait: TextureRect = button.get_node("Portrait") as TextureRect
		portrait.texture = member.definition.portrait if member != null else null
		button.text = ""
		button.tooltip_text = member.definition.display_name if member != null else ""
		button.set_pressed_no_signal(member == _selected_member)
		_apply_hero_selector_button_theme(button, member == _selected_member)


func _get_formation_drag(_position: Vector2, index: int) -> Variant:
	if _session == null or index < 0 or index >= _selector_members.size():
		return null
	var member: HeroState = _selector_members[index]
	if member == null or member.health <= 0:
		return null
	var button := _hero_selector.get_child(index) as Button
	var preview := TextureRect.new()
	preview.texture = member.definition.portrait
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview.custom_minimum_size = button.size
	preview.size = button.size
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.set_drag_preview(preview)
	return {"formation_owner": self, "source_slot": index, "member_id": member.instance_id}


func _can_drop_formation(_position: Vector2, data: Variant, index: int) -> bool:
	if not data is Dictionary or data.get("formation_owner") != self or _session == null:
		return false
	var source: int = int(data.get("source_slot", -1))
	if source < 0 or source >= _selector_members.size() or index < 0 or index >= PartyFormation.SLOT_COUNT or source == index:
		return false
	var member: HeroState = _selector_members[source]
	return member != null and member.health > 0 and member.instance_id == str(data.get("member_id", ""))


func _drop_formation(position: Vector2, data: Variant, index: int) -> void:
	if _can_drop_formation(position, data, index):
		_move_formation_member(int(data["source_slot"]), index)


func _move_formation_member(source: int, target: int) -> void:
	if _session == null or source < 0 or source >= _selector_members.size():
		return
	var member: HeroState = _selector_members[source]
	if member == null or member.health <= 0:
		return
	if not PartyFormation.swap_members(_session.party_members(), source, target):
		return
	_hide_item_tooltip()
	_rebuild_hero_selector()


func _formation_slot_at(point: Vector2) -> int:
	if not _hero_selector.is_visible_in_tree():
		return -1
	for index in range(_hero_selector.get_child_count()):
		var button := _hero_selector.get_child(index) as Button
		if button.is_visible_in_tree() and button.get_global_rect().has_point(point):
			return index
	return -1


func _handle_formation_touch(event: InputEvent) -> bool:
	if event is InputEventScreenTouch:
		if event.pressed:
			if _formation_touch_index >= 0:
				return false
			var source := _formation_slot_at(event.position)
			if source < 0 or source >= _selector_members.size():
				return false
			var member: HeroState = _selector_members[source]
			if member == null or member.health <= 0:
				return false
			_formation_touch_index = event.index
			_formation_touch_source = source
			_formation_touch_origin = event.position
			get_viewport().set_input_as_handled()
			return true
		if event.index != _formation_touch_index:
			return false
		var source := _formation_touch_source
		if not event.canceled:
			if _formation_touch_dragging:
				var target := _formation_slot_at(event.position)
				if target >= 0:
					_move_formation_member(source, target)
			elif event.position.distance_to(_formation_touch_origin) < 16.0:
				_select_member_at(source)
		_cancel_formation_touch()
		get_viewport().set_input_as_handled()
		return true
	if event is InputEventScreenDrag and event.index == _formation_touch_index:
		if not _formation_touch_dragging and event.position.distance_to(_formation_touch_origin) > 16.0:
			_formation_touch_dragging = true
			var member: HeroState = _selector_members[_formation_touch_source]
			_formation_touch_preview = TextureRect.new()
			_formation_touch_preview.texture = member.definition.portrait
			_formation_touch_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			_formation_touch_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			_formation_touch_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_formation_touch_preview.size = _hero_selector.get_child(_formation_touch_source).size
			add_child(_formation_touch_preview)
		if _formation_touch_preview != null:
			_formation_touch_preview.global_position = event.position + Vector2(12, -60)
		get_viewport().set_input_as_handled()
		return true
	return false


func _cancel_formation_touch() -> void:
	_formation_touch_index = -1
	_formation_touch_source = -1
	_formation_touch_dragging = false
	if _formation_touch_preview != null:
		_formation_touch_preview.queue_free()
		_formation_touch_preview = null


func _select_member_at(index: int) -> void:
	if index >= 0 and index < _selector_members.size() and _selector_members[index] != null:
		_select_member(_selector_members[index])


func _select_member(member: HeroState) -> void:
	if _session == null or not _session.party.has(member) or member.health <= 0:
		return
	_cancel_drag()
	_hide_item_tooltip()
	_selected_member = member
	_session.inventory_member = member
	_reset_selection()
	_rebuild_hero_selector()
	_update_gold_displays()
	_mannequin.show_hero(_session)
	_selected_index = _first_occupied_slot()
	_update_selection()
	if _shop_mode:
		_refresh_sale_quotes()
		_shop_state_signature = _shop_signature()


func _apply_hero_selector_button_theme(button: Button, selected: bool) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = HERO_SELECTOR_STYLE_SELECTED if selected else HERO_SELECTOR_STYLE_NORMAL
	normal.border_width_left = 2
	normal.border_width_top = 2
	normal.border_width_right = 2
	normal.border_width_bottom = 2
	normal.border_color = HERO_SELECTOR_STYLE_SELECTED_BORDER if selected else HERO_SELECTOR_STYLE_BORDER
	normal.corner_radius_top_left = 8
	normal.corner_radius_top_right = 8
	normal.corner_radius_bottom_right = 8
	normal.corner_radius_bottom_left = 8
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = HERO_SELECTOR_STYLE_SELECTED if selected else HERO_SELECTOR_STYLE_HOVER
	hover.border_color = HERO_SELECTOR_STYLE_SELECTED_BORDER if selected else Color(0.39, 0.58, 0.74, 1.0)
	var pressed := hover.duplicate() as StyleBoxFlat
	pressed.bg_color = HERO_SELECTOR_STYLE_SELECTED
	pressed.border_color = HERO_SELECTOR_STYLE_SELECTED_BORDER
	var focus := pressed.duplicate() as StyleBoxFlat
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("hover_pressed", pressed)
	button.add_theme_stylebox_override("focus", focus)
	button.add_theme_stylebox_override("disabled", normal)


func _reset_selection() -> void:
	_selected_potion_slot = -1
	_selected_armament = false
	_mannequin.armament_control.set_selected(false)
	_selected_index = -1
	_selected_equipped_slot = ""
	_selected_instance_id = ""
	_selected_item_id = ""
	_comparison_target = ""


func _ensure_bag_slots(count: int) -> void:
	while _bag_slots.size() > count:
		var slot: InventoryGridSlot = _bag_slots.pop_back()
		_bag_grid.remove_child(slot)
		slot.queue_free()
	while _bag_slots.size() < count:
		var slot := preload("res://scenes/ui/inventory/components/inventory_grid_slot.tscn").instantiate() as InventoryGridSlot
		_bag_grid.add_child(slot)
		slot.activated.connect(_on_bag_slot_activated)
		slot.double_activated.connect(_on_bag_slot_double_activated)
		slot.transferred.connect(_transfer_item)
		_bag_slots.append(slot)


func _on_durability_changed(_instance_id: String) -> void:
	if visible and _session != null and not _shop_mode:
		_refresh_contents()


func _refresh_contents() -> void:
	_cancel_touch_drag()
	_entries = _session.inventory_slot_ids()
	_ensure_bag_slots(_entries.size())
	_layout_body()
	_update_gold_displays()
	if not _shop_mode:
		_mannequin.show_hero(_session)
	_restore_selection()
	var owners := InventoryFootprint.occupancy(_entries)
	for index in range(_entries.size()):
		var item_id: String = _entries[index]
		var definition: ItemDefinition = ItemCatalog.get_item(item_id) if not item_id.is_empty() else null
		var quantity: int = _session.inventory_slot_quantity(index)
		if _shop_mode:
			_bag_slots[index].configure(index, definition, quantity, index == _selected_index, _bag_cell_size, _session)
		else:
			var owner: int = owners[index] if index < owners.size() else -1
			var anchor_item := ItemCatalog.get_item(_entries[owner]) if owner >= 0 else null
			_bag_slots[index].configure_bag_cell(index, owner, anchor_item, _session.inventory_slot_quantity(owner), owner >= 0 and owner == _selected_index, _bag_cell_size, _session)
		_bag_slots[index].drop_validator = _can_transfer if _shop_mode else Callable()
	_update_selection()
	if _shop_mode:
		_shop_shelf.upgrade_member = _shop_filter_member
		_shop_shelf.refresh()
		_refresh_sale_quotes()
		_refresh_shop_owned()
		_refresh_upgrade_layout()
		_shop_state_signature = _shop_signature()
		_shop_start.disabled = _session.is_party_defeated()
		_rebuild_hero_selector()
		_layout_body()


func _update_gold_displays() -> void:
	if _session == null:
		_gold_label.text = "0"
		if _shop_owned_gold_label != null:
			_shop_owned_gold_label.text = "0"
		return
	var gold_text := "%d" % _session.gold
	_gold_label.text = gold_text
	if _shop_owned_gold_label != null:
		_shop_owned_gold_label.text = gold_text


func _restore_selection() -> void:
	if _selected_potion_slot >= 0:
		if _selected_member != null and not _selected_member.prepared_potion_id(_selected_potion_slot).is_empty():
			return
		_reset_selection()
	if _selected_armament:
		if _selected_member != null and _selected_member.personal_armament != null:
			return
		_reset_selection()
	if not _selected_instance_id.is_empty():
		_selected_index = -1
		_selected_equipped_slot = ""
		for index in range(_entries.size()):
			if _session.inventory_instance_id(index) == _selected_instance_id:
				if _shop_mode and not _matches_shop_category(ItemCatalog.get_item(_entries[index])):
					_reset_selection()
					return
				_selected_index = index
				return
		for slot_id in EquipmentSlotRules.SLOT_IDS:
			if _session.equipment_instance_id(slot_id) == _selected_instance_id:
				if _shop_mode and not _matches_shop_category(ItemCatalog.get_item(_session.equipment_item_id(slot_id))):
					_reset_selection()
					return
				_selected_equipped_slot = slot_id
				return
		_reset_selection()
	elif not _selected_item_id.is_empty():
		if _selected_index < 0 or _selected_index >= _entries.size() or _entries[_selected_index] != _selected_item_id:
			_selected_index = _entries.find(_selected_item_id)
	if not _selected_equipped_slot.is_empty() and _session.equipment_item_id(_selected_equipped_slot).is_empty():
		_selected_equipped_slot = ""
	if _selected_equipped_slot.is_empty() and (_selected_index < 0 or _selected_index >= _entries.size() or _entries[_selected_index].is_empty()):
		_selected_index = -1 if _shop_mode else _first_occupied_slot()
		_comparison_target = ""


func _update_selection() -> void:
	for slot in _bag_slots:
		slot.set_selected(_selected_index >= 0 and slot.slot_index == _selected_index)
	_highlighted_index = _selected_index
	_mannequin.set_selected_slot(_selected_equipped_slot)
	_mannequin.set_selected_potion(_selected_potion_slot)
	_mannequin.armament_control.set_selected(_selected_armament)
	if _selected_armament and _selected_member != null and _selected_member.personal_armament != null:
		var was_open := _item_tooltip.visible
		_show_personal_armament(_selected_member)
		if was_open:
			_show_item_tooltip()
	elif _selected_potion_slot >= 0 and _selected_member != null:
		_selected_item_id = _selected_member.prepared_potion_id(_selected_potion_slot)
		_show_item_definition(_selected_item_id)
		_unequip_button.text = "В рюкзак"
		_unequip_button.show()
		_unequip_button.disabled = not _session.can_transfer_inventory_item("prepared_potion", _selected_potion_slot, "bag", -1)
		_item_properties.text = "Недоступно" if _selected_potion_slot >= _selected_member.potion_slot_capacity() else "На кушаке"
		_item_properties.show()
	elif not _selected_equipped_slot.is_empty():
		_selected_instance_id = _session.equipment_instance_id(_selected_equipped_slot)
		_selected_item_id = _session.equipment_item_id(_selected_equipped_slot)
		_show_item_definition(_selected_item_id, -1, _selected_equipped_slot)
	elif _selected_index >= 0:
		_selected_instance_id = _session.inventory_instance_id(_selected_index)
		_selected_item_id = _entries[_selected_index]
		_show_item_definition(_selected_item_id, _selected_index)
	else:
		_selected_instance_id = ""
		_selected_item_id = ""
		_clear_item_info()


func _first_occupied_slot() -> int:
	for index in range(_entries.size()):
		if not _entries[index].is_empty():
			return index
	return -1


func _transfer_item(from_kind: String, from_slot: Variant, to_kind: String, to_slot: Variant) -> void:
	if _shop_mode:
		if _shop_shelf.section == "upgrades":
			return
		if from_kind in ["stock", "buyback"]:
			if to_kind == "bag" and _can_transfer(from_kind, from_slot, to_kind, to_slot):
				_buy_offer(from_kind, str(from_slot), int(to_slot))
			return
		if to_kind == "shop":
			_sell_item(from_kind, from_slot)
			return
	if _session == null or not _session.execute(GameAction.transfer_item(from_kind, from_slot, to_kind, to_slot)).accepted:
		return
	_reset_selection()
	_selected_index = int(to_slot) if to_kind == "bag" else -1
	_selected_equipped_slot = str(to_slot) if to_kind == "equipment" else ""
	_selected_potion_slot = int(to_slot) if to_kind == "prepared_potion" else -1
	_refresh_contents()
	if _shop_mode:
		_session.checkpoint()
	if from_kind == "equipment" or to_kind == "equipment":
		equipment_changed.emit()
		if to_kind == "equipment" and not _shop_mode:
			var changed_slot: EquipmentSlotControl = _mannequin.slots.get(str(to_slot)) as EquipmentSlotControl
			if changed_slot != null:
				changed_slot.modulate = Color(1.35, 1.2, 0.82)
				create_tween().tween_property(changed_slot, "modulate", Color.WHITE, 0.25)


func _select_prepared_potion(index: int) -> void:
	if _session == null or _selected_member == null:
		return
	if _selected_member.prepared_potion_id(index).is_empty():
		if _selected_index >= 0 and _session.can_transfer_inventory_item("bag", _selected_index, "prepared_potion", index):
			_hide_item_tooltip()
			_transfer_item("bag", _selected_index, "prepared_potion", index)
		return
	_hide_item_tooltip()
	_reset_selection()
	_selected_potion_slot = index
	_update_selection()
	_show_item_tooltip()


func _return_prepared_potion(index: int) -> void:
	if _session == null or not _session.can_transfer_inventory_item("prepared_potion", index, "bag", -1):
		return
	_hide_item_tooltip()
	_transfer_item("prepared_potion", index, "bag", -1)


func _select_equipped(slot_id: String) -> void:
	if _session == null:
		return
	_hide_item_tooltip()
	_reset_selection()
	if EquipmentSlotRules.is_slot(slot_id) and not _session.equipment_item_id(slot_id).is_empty():
		_selected_equipped_slot = slot_id
	_update_selection()
	if not _selected_equipped_slot.is_empty():
		_show_item_tooltip()


func _select_personal_armament() -> void:
	if _session == null or _selected_member == null or _selected_member.personal_armament == null:
		return
	_hide_item_tooltip()
	_reset_selection()
	_selected_armament = true
	_update_selection()
	_show_item_tooltip()


func _clear_item_info() -> void:
	_item_icon.texture = null
	_item_name.text = ""
	_item_name.remove_theme_color_override("font_color")
	_item_description.text = ""
	_item_properties.text = ""
	_item_properties.hide()
	_price_footer.hide()
	_comparison_text = ""
	_item_comparison.text = ""
	_item_comparison.hide()
	_comparison_separator.hide()
	_equip_target.hide()
	_equip_button.hide()
	_unequip_button.hide()
	_use_button.hide()
	_hide_item_tooltip()
	_clear_personal_upgrades()


func _clear_personal_upgrades() -> void:
	if _armament_upgrades != null:
		_armament_upgrades.hide()
		for entry in _armament_upgrades.get_children():
			_armament_upgrades.remove_child(entry)
			entry.queue_free()


func _on_bag_slot_activated(index: int) -> void:
	if _session == null or index < 0 or index >= _entries.size():
		return
	if _entries[index].is_empty():
		_hide_item_tooltip()
		return
	_hide_item_tooltip()
	if _shop_mode:
		_shop_shelf.select_offer("")
		_selected_member = _shop_filter_member
		_session.inventory_member = _selected_member
		for tile: InventoryGridSlot in _shop_equipped_tiles.values():
			tile.set_selected(false)
		_refresh_sale_quotes()
		_shop_state_signature = _shop_signature()
	_show_item(index)
	_show_item_tooltip()


func _on_bag_slot_double_activated(index: int) -> void:
	if _session == null:
		return
	if _shop_mode:
		_on_bag_slot_activated(index)
		return
	var slot_id: String = _session.preferred_equipment_slot(index)
	if slot_id.is_empty():
		_on_bag_slot_activated(index)
		return
	_hide_item_tooltip()
	_transfer_item("bag", index, "equipment", slot_id)


func _use_selected() -> void:
	if _session == null or _selected_index < 0 or _selected_index >= _entries.size():
		return
	var index: int = _selected_index
	var item_id: String = _entries[index]
	var item: ItemDefinition = ItemCatalog.get_item(item_id)
	if item != null and item.category == ItemDefinition.Category.CONSUMABLE:
		if _shop_mode:
			if _shop_filter_member == null:
				return
			var result := _session.use_item(item_id, _selected_member, index)
			if result.get("used", false):
				_session.checkpoint()
			show_use_result(item_id, str(result.get("message", "")))
		else:
			item_use_requested.emit(item_id, index)


func _show_item(index: int) -> void:
	if index < 0 or index >= _entries.size() or _session == null:
		return
	var item_id := _entries[index]
	if item_id.is_empty():
		return
	_selected_potion_slot = -1
	_selected_armament = false
	if index != _selected_index or not _selected_equipped_slot.is_empty():
		_comparison_target = ""
	_selected_index = index
	_selected_equipped_slot = ""
	_update_selection()


func _show_item_definition(item_id: String, bag_index: int = -1, equipped_slot: String = "") -> void:
	_clear_personal_upgrades()
	var item: ItemDefinition = ItemCatalog.get_item(item_id)
	if item == null:
		_clear_item_info()
		return
	var instance_id: String = _session.inventory_instance_id(bag_index) if bag_index >= 0 else (_session.equipment_instance_id(equipped_slot) if not equipped_slot.is_empty() else "")
	var instance: ItemInstance = _session.item_instance(instance_id)
	_item_icon.texture = item.icon
	_item_name.text = ItemMagicCatalog.display_name(item, instance)
	_item_name.add_theme_color_override("font_color", ItemMagicCatalog.display_color(instance))
	_item_description.text = item.get_description(instance, true)
	_detail_scroll.scroll_vertical = 0
	_update_equipment_actions(item, instance, bag_index, equipped_slot)
	_use_button.visible = bag_index >= 0 and item.category == ItemDefinition.Category.CONSUMABLE
	_use_button.disabled = _shop_mode and _shop_filter_member == null
	_use_button.tooltip_text = "Выберите героя в фильтрах предметов" if _use_button.disabled else ""
	_use_feedback.text = ""
	_price_footer.hide()
	_trade_action_quote.clear()
	var details := PackedStringArray()
	if _shop_mode:
		var quality := TradeItemCard.quality_description(instance)
		if not quality.is_empty():
			details.append(quality)
	if item.stackable and bag_index >= 0:
		details.append("Количество: %d / %d" % [_session.inventory_slot_quantity(bag_index), item.stack_limit()])
	if not equipped_slot.is_empty():
		details.append("Надето: %s" % _selected_member.definition.display_name if _shop_mode and _selected_member != null else "Надето")
	if _shop_mode and (bag_index >= 0 or not equipped_slot.is_empty()):
		var sale := ShopTradeService.sell_quote(_session, "bag" if bag_index >= 0 else "equipment", bag_index if bag_index >= 0 else equipped_slot)
		_set_trade_action(sale, "Продать")
		if not sale.get("available", false) and not sale.is_empty():
			details.append(str(sale.reason))
	_item_properties.text = "\n".join(details)
	_item_properties.visible = not details.is_empty()
	_set_repair_quote(ShopTradeService.repair_quote(_session, instance_id) if _shop_mode and ItemDurabilityService.tracks(item) else {})
	_queue_tooltip_layout()


func _comparison_slot(item: ItemDefinition) -> String:
	var slots: Array[String] = EquipmentSlotRules.matching_slots(item)
	if slots.is_empty():
		return ""
	if slots.has(_comparison_target):
		return _comparison_target
	if _session != null and _selected_index >= 0:
		var preferred: String = _session.preferred_equipment_slot(_selected_index)
		if not preferred.is_empty():
			return preferred
	return slots[0]


func _update_equipment_actions(item: ItemDefinition, instance: ItemInstance, bag_index: int, equipped_slot: String) -> void:
	_comparison_text = ""
	_item_comparison.text = ""
	_item_comparison.hide()
	_comparison_separator.hide()
	_equip_target.hide()
	_equip_button.hide()
	_unequip_button.hide()
	_unequip_button.text = "Снять"
	_equip_button.tooltip_text = ""
	if _session != null and not _shop_mode and bag_index >= 0 and GameSession.is_preparable_potion(item):
		var capacity := _selected_member.potion_slot_capacity() if _selected_member != null else 0
		if capacity > 0:
			_equip_button.text = "На кушак"
			_equip_button.disabled = _session.first_free_prepared_potion_slot(bag_index) < 0
			_equip_button.show()
		return
	if _session == null or item.category != ItemDefinition.Category.EQUIPMENT:
		return
	if _shop_mode and equipped_slot.is_empty() and _shop_filter_member == null:
		_equip_button.show()
		_equip_button.text = "Надеть"
		_equip_button.disabled = true
		_equip_button.tooltip_text = "Выберите героя в фильтрах предметов"
		return
	if _selected_member == null:
		return
	if not equipped_slot.is_empty():
		_unequip_button.show()
		var destination := _session.inventory_first_fit(item)
		_unequip_button.disabled = destination < 0 or not _session.can_transfer_inventory_item("equipment", equipped_slot, "bag", destination)
		return
	if bag_index < 0:
		return
	var compare_slot: String = _comparison_slot(item)
	if compare_slot.is_empty():
		return
	if item.equipment_slot == ItemDefinition.EquipmentSlot.RING:
		_equip_target.clear()
		for ring_slot in ["ring_left", "ring_right"]:
			_equip_target.add_item(str(EquipmentSlotRules.LABELS[ring_slot]) + (" (левое)" if ring_slot == "ring_left" else " (правое)"))
			_equip_target.set_item_metadata(_equip_target.item_count - 1, ring_slot)
		_equip_target.select(0 if compare_slot == "ring_left" else 1)
		_equip_target.show()
	_equip_button.show()
	_equip_button.text = "Заменить" if not _session.equipment_item_id(compare_slot).is_empty() else "Надеть"
	_equip_button.disabled = not _session.can_transfer_inventory_item("bag", bag_index, "equipment", compare_slot)
	var equipped_id: String = _session.equipment_item_id(compare_slot)
	var equipped_item: ItemDefinition = ItemCatalog.get_item(equipped_id)
	var equipped_instance: ItemInstance = _session.item_instance(_session.equipment_instance_id(compare_slot))
	var equipped_name: String = ItemMagicCatalog.display_name(equipped_item, equipped_instance) if equipped_item != null else "Пусто"
	var before: Dictionary = CharacterStats.hero_values(_selected_member)
	var after: Dictionary = CharacterStats.preview_equipment(_selected_member, compare_slot, item, instance)
	var lines := PackedStringArray()
	var name_text: String = DescriptionTemplate.colored(equipped_name, ItemMagicCatalog.display_color(equipped_instance)) if equipped_item != null else equipped_name
	lines.append("Надето (%s): %s" % [EquipmentSlotRules.LABELS[compare_slot], name_text])
	if equipped_item != null:
		lines.append_array(DescriptionTemplate.equipment_properties(equipped_item, equipped_instance, true))
	if not after.is_empty():
		var differences: PackedStringArray = DescriptionTemplate.comparison_details(before, after)
		lines.append("")
		lines.append("После замены для %s:" % DescriptionTemplate.escape_bbcode(_selected_member.definition.display_name))
		lines.append_array(differences if not differences.is_empty() else PackedStringArray(["Характеристики не изменятся"]))
	_comparison_text = "\n".join(lines)
	_item_comparison.text = _comparison_text
	_item_comparison.show()
	_comparison_separator.show()


func _on_comparison_target_changed(index: int) -> void:
	if _session == null or _selected_index < 0:
		return
	_comparison_target = str(_equip_target.get_item_metadata(index))
	_show_item_definition(_entries[_selected_index], _selected_index)


func _equip_selected() -> void:
	if _session == null or _selected_index < 0 or _selected_index >= _entries.size() or (_shop_mode and _shop_filter_member == null):
		return
	var item: ItemDefinition = ItemCatalog.get_item(_entries[_selected_index])
	if item == null:
		return
	if not _shop_mode and GameSession.is_preparable_potion(item):
		var potion_slot := _session.first_free_prepared_potion_slot(_selected_index)
		if potion_slot >= 0:
			_hide_item_tooltip()
			_transfer_item("bag", _selected_index, "prepared_potion", potion_slot)
		return
	var slot_id: String = _comparison_slot(item)
	if not slot_id.is_empty():
		_transfer_item("bag", _selected_index, "equipment", slot_id)


func _unequip_selected() -> void:
	if _selected_potion_slot >= 0:
		_return_prepared_potion(_selected_potion_slot)
		return
	if _session == null or _selected_equipped_slot.is_empty():
		return
	var empty_index: int = _session.inventory_first_fit(ItemCatalog.get_item(_session.equipment_item_id(_selected_equipped_slot)))
	if empty_index >= 0:
		_transfer_item("equipment", _selected_equipped_slot, "bag", empty_index)


func show_use_result(item_id: String, message: String) -> void:
	if _session == null:
		return
	_refresh_contents()
	if _selected_item_id != item_id:
		var index: int = _entries.find(item_id)
		if index >= 0:
			_show_item(index)
		else:
			_hide_item_tooltip()
	_use_feedback.text = message
	_queue_tooltip_layout()


func show_equipment_result(item_id: String, message: String = "") -> void:
	if _session == null:
		return
	_refresh_contents()
	if _selected_item_id != item_id:
		var index: int = _entries.find(item_id)
		if index >= 0:
			_show_item(index)
	_use_feedback.text = message
	_queue_tooltip_layout()


func _resize_card() -> void:
	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	if _shop_mode:
		var margins := _inventory_content.get_parent() as MarginContainer
		var inner_width := viewport_size.x - 16.0 - margins.get_theme_constant("margin_left") - margins.get_theme_constant("margin_right")
		var separation := _shop_footer.get_theme_constant("h_separation")
		var action_width := minf(clampf(viewport_size.y * 0.31, 112.0, 180.0), maxf(1.0, floorf((inner_width - separation - 4.0) * 0.5)))
		var header := _shop_title.get_parent() as HBoxContainer
		var title_width := inner_width - header.get_theme_constant("separation") * 2.0
		if _gold_bar.visible:
			title_width -= _gold_bar.get_combined_minimum_size().x
		if _close_button.visible:
			title_width -= _close_button.get_combined_minimum_size().x
		title_width -= _shop_title.get_theme_stylebox("normal").get_minimum_size().x
		var title_font := _shop_title.get_theme_font("font")
		var full_width := title_font.get_string_size(_shop_title.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
		_shop_title.add_theme_font_size_override("font_size", clampi(floori(22.0 * title_width / maxf(full_width, 1.0)), 13, 22))
		for button in [_shop_exit, _shop_start]:
			button.custom_minimum_size = Vector2(action_width, button.height_for_width(action_width))
		_card.custom_minimum_size = Vector2(maxf(1.0, viewport_size.x - 16.0), maxf(1.0, viewport_size.y - 16.0))
		_layout_shop_body(viewport_size)
		return
	_card.custom_minimum_size = Vector2(
		minf(1190.0, maxf(1.0, viewport_size.x - 24.0)),
		minf(760.0, maxf(1.0, viewport_size.y - 24.0))
	)
	_layout_body()


func _layout_body() -> void:
	if _shop_mode:
		_layout_shop_body(get_viewport().get_visible_rect().size)
		return
	var available: Vector2 = _columns.size
	if available.x <= 0.0 or available.y <= 0.0:
		return
	_bag.position = Vector2.ZERO
	_bag_grid.columns = InventoryFootprint.COLUMNS
	var gap: float = 14.0
	var stacked: bool = available.x < available.y * 1.5
	var bag_size: Vector2
	var equipment_size: Vector2
	if stacked:
		var bag_height: float = maxf(0.0, available.y - gap) * 0.42
		bag_size = Vector2(available.x, bag_height)
		equipment_size = Vector2(available.x, maxf(0.0, available.y - bag_height - gap))
		_equipment_area.position = Vector2(0.0, bag_height + gap)
	else:
		var bag_width: float = maxf(0.0, available.x - gap) * 0.60
		bag_size = Vector2(bag_width, available.y)
		equipment_size = Vector2(maxf(0.0, available.x - bag_width - gap), available.y)
		_equipment_area.position = Vector2(bag_width + gap, 0.0)
	_bag.size = bag_size
	var fitted_width: float = minf(equipment_size.x, equipment_size.y * 1.2)
	_equipment_area.position.x += (equipment_size.x - fitted_width) * 0.5
	equipment_size.x = fitted_width
	_equipment_area.size = equipment_size
	var columns: int = _bag_grid.columns
	var rows: int = maxi(1, ceili(float(_bag_slots.size()) / float(columns)))
	var normal_rows := ceili(float(InventoryFootprint.BASE_CELL_COUNT) / InventoryFootprint.COLUMNS)
	var overflow := rows > normal_rows
	var grid_parent: Control = _bag_overflow if overflow else _bag
	if _bag_grid.get_parent() != grid_parent:
		_bag_grid.reparent(grid_parent, false)
	_bag_overflow.visible = overflow
	var width := bag_size.x - (_bag_overflow.get_v_scroll_bar().get_combined_minimum_size().x if overflow else 0.0)
	var display_rows := mini(rows, int(normal_rows))
	var h_gap: float = float(_bag_grid.get_theme_constant("h_separation"))
	var v_gap: float = float(_bag_grid.get_theme_constant("v_separation"))
	_bag_cell_size = maxf(1.0, floorf(minf(59.0, minf(
		(width - h_gap * (columns - 1)) / columns,
		(bag_size.y - v_gap * (display_rows - 1)) / display_rows
	))))
	for slot in _bag_slots:
		slot.set_cell_size(_bag_cell_size)
	var grid_size := Vector2(
		_bag_cell_size * columns + h_gap * (columns - 1),
		_bag_cell_size * rows + v_gap * (rows - 1)
	)
	_bag_grid.size = grid_size
	_bag_grid.position = Vector2.ZERO if overflow else (bag_size - grid_size) * 0.5
	_queue_tooltip_layout()


func _sync_tooltip_layer() -> void:
	_item_tooltip_layer.visible = visible
	if not visible:
		_item_tooltip.hide()


func _show_item_tooltip() -> void:
	_item_tooltip.show()
	_reposition_item_tooltip()
	_queue_tooltip_layout()
	if _shop_mode:
		var source := _tooltip_source()
		if is_instance_valid(source) and source.has_focus():
			_tooltip_close.grab_focus()


func _close_item_tooltip() -> void:
	var source := _tooltip_source() if _shop_mode else null
	_hide_item_tooltip()
	if is_instance_valid(source) and source.is_visible_in_tree() and source.focus_mode != Control.FOCUS_NONE:
		source.grab_focus()


func _hide_item_tooltip() -> void:
	_rest_button.hide()
	_rest_quote.clear()
	_repair_button.hide()
	_repair_quote = {}
	_service_touch_button = null
	_rest_touch_index = -1
	_shop_offer_source = null
	_shop_hero_context = null
	_trade_action_quote.clear()
	if is_instance_valid(_trade_action):
		_trade_action.hide()
	_item_tooltip.hide()


func _queue_tooltip_layout() -> void:
	if not _item_tooltip.visible or _tooltip_layout_pending:
		return
	_tooltip_layout_pending = true
	call_deferred("_layout_item_tooltip")


func _layout_item_tooltip() -> void:
	if not visible or not _item_tooltip.visible:
		_tooltip_layout_pending = false
		return
	if _shop_mode:
		_use_feedback.visible = not _use_feedback.text.is_empty()
		_trade_actions_parent.visible = _trade_actions_parent.get_children().any(func(child: Control) -> bool: return child.visible)
	var bounds: Rect2 = get_viewport().get_visible_rect().grow(-8.0)
	var width: float = _tooltip_width(bounds)
	_item_tooltip.size.x = width
	_reposition_item_tooltip()
	await get_tree().process_frame
	_tooltip_layout_pending = false
	if not visible or not _item_tooltip.visible:
		return
	bounds = get_viewport().get_visible_rect().grow(-8.0)
	if not is_equal_approx(width, _tooltip_width(bounds)):
		_queue_tooltip_layout()
		return
	var chrome: float = _item_tooltip.get_combined_minimum_size().y - _detail_scroll.get_combined_minimum_size().y
	var available_height: float = maxf(0.0, bounds.size.y * (0.9 if _shop_mode else 0.8) - chrome)
	var detail_height: float = minf(_details.get_combined_minimum_size().y, available_height)
	_detail_scroll.custom_minimum_size.y = detail_height
	_item_tooltip.size = Vector2(width, chrome + detail_height)
	_reposition_item_tooltip()


func _tooltip_width(bounds: Rect2) -> float:
	return minf(340.0 if _shop_mode else 380.0, bounds.size.x)


func _tooltip_source() -> Control:
	var source: Control
	if is_instance_valid(_shop_offer_source):
		source = _shop_offer_source
	elif _selected_armament:
		source = _shop_services if _shop_mode else _mannequin.armament_control
	elif _selected_potion_slot >= 0 and _selected_potion_slot < _mannequin.potion_slots.size():
		source = _mannequin.potion_slots[_selected_potion_slot]
	elif _selected_index >= 0 and _selected_index < _bag_slots.size():
		source = _bag_slots[_selected_index]
	elif not _selected_equipped_slot.is_empty():
		source = _shop_equipped_tiles.get(_selected_instance_id) as Control if _shop_mode else _mannequin.slots.get(_selected_equipped_slot) as Control
	return source


func _reposition_item_tooltip() -> void:
	if not visible or not _item_tooltip.visible:
		return
	var source := _tooltip_source()
	if source == null:
		_hide_item_tooltip()
		return
	var bounds: Rect2 = get_viewport().get_visible_rect().grow(-8.0)
	var extent: Vector2 = _item_tooltip.size
	var anchor: Rect2 = source.get_global_rect()
	var gap: float = 8.0
	var candidates: Array[Vector2] = [
		Vector2(anchor.end.x + gap, clampf(anchor.position.y, bounds.position.y, maxf(bounds.position.y, bounds.end.y - extent.y))),
		Vector2(anchor.position.x - extent.x - gap, clampf(anchor.position.y, bounds.position.y, maxf(bounds.position.y, bounds.end.y - extent.y))),
		Vector2(clampf(anchor.position.x, bounds.position.x, maxf(bounds.position.x, bounds.end.x - extent.x)), anchor.end.y + gap),
		Vector2(clampf(anchor.position.x, bounds.position.x, maxf(bounds.position.x, bounds.end.x - extent.x)), anchor.position.y - extent.y - gap)
	]
	for candidate in candidates:
		if bounds.encloses(Rect2(candidate, extent)):
			_item_tooltip.position = candidate
			return
	_item_tooltip.position = Vector2(
		clampf(candidates[0].x, bounds.position.x, maxf(bounds.position.x, bounds.end.x - extent.x)),
		clampf(candidates[0].y, bounds.position.y, maxf(bounds.position.y, bounds.end.y - extent.y))
	)


func _source_at(point: Vector2) -> Dictionary:
	if _shop_mode and _shop_shelf.section == "upgrades":
		for group in [[_shop_shelf._scroll, _shop_shelf._upgrade_list, "upgrade_offer"], [_shop_scroll, _shop_owned_upgrades, "upgrade_owned"]]:
			if not group[0].is_visible_in_tree() or not group[0].get_global_rect().has_point(point):
				continue
			for tile: ShopUpgradeTile in group[1].get_children():
				if tile.get_global_rect().has_point(point):
					return {"kind": group[2], "slot": tile}
		return {}
	if _shop_mode:
		var offer := _shop_shelf.offer_at(point)
		if not offer.is_empty():
			return offer
		if not _shop_scroll.is_visible_in_tree() or not _shop_scroll.get_global_rect().has_point(point):
			return {}
		for id in _shop_equipped_tiles:
			if _shop_equipped_tiles[id].get_global_rect().has_point(point):
				return {"kind": "owned_equipment", "slot": id}
	for child in _bag_slots:
		if child.visible and not child.item_id.is_empty() and child.get_global_rect().has_point(point) and (not _bag_overflow.visible or _bag_overflow.get_global_rect().has_point(point)):
			return {"kind": "bag", "slot": child.slot_index} if _shop_mode else {"kind": "bag", "slot": child.slot_index, "grab_offset": InventoryFootprint.coordinate(child.cell_index) - InventoryFootprint.coordinate(child.slot_index)}
	if not _shop_mode:
		for potion_slot in _mannequin.potion_slots:
			if potion_slot.is_visible_in_tree() and potion_slot.get_global_rect().has_point(point):
				return {"kind": "prepared_potion", "slot": potion_slot.slot_index}
		for slot_id in EquipmentSlotRules.SLOT_IDS:
			var slot: EquipmentSlotControl = _mannequin.slots[slot_id]
			if not slot.item_id.is_empty() and slot.get_global_rect().has_point(point):
				return {"kind": "equipment", "slot": slot_id}
	return {}


func _target_at(point: Vector2) -> Dictionary:
	if _shop_mode and _shop_shelf.section == "upgrades":
		return {}
	if _shop_mode and _shop_shelf.is_visible_in_tree() and _shop_shelf.get_global_rect().has_point(point):
		if _touch_source.get("kind") in ["stock", "buyback"]:
			return _shop_shelf.offer_at(point)
		return {"kind": "shop", "slot": ""}
	if _shop_mode and (not _shop_scroll.is_visible_in_tree() or not _shop_scroll.get_global_rect().has_point(point)):
		return {}
	for child in _bag_slots:
		if child.visible and child.get_global_rect().has_point(point) and (not _bag_overflow.visible or _bag_overflow.get_global_rect().has_point(point)):
			return {"kind": "bag", "slot": child.slot_index if _shop_mode else child.drop_anchor(_touch_source)}
	if not _shop_mode:
		for potion_slot in _mannequin.potion_slots:
			if potion_slot.is_visible_in_tree() and potion_slot.get_global_rect().has_point(point):
				return {"kind": "prepared_potion", "slot": potion_slot.slot_index}
		for slot_id in EquipmentSlotRules.SLOT_IDS:
			var slot: EquipmentSlotControl = _mannequin.slots[slot_id]
			if slot.get_global_rect().has_point(point):
				return {"kind": "equipment", "slot": slot_id}
	return {}


func _dismiss_tooltip_outside(point: Vector2) -> bool:
	if not _item_tooltip.visible:
		return false
	if _item_tooltip.get_global_rect().has_point(point):
		return true
	_hide_item_tooltip()
	return false


func _input(event: InputEvent) -> void:
	if not visible or _session == null:
		return
	if _shop_mode and (_shop_sale_confirmation.visible or _shop_upgrade_confirmation.visible):
		return
	if _shop_mode and _item_tooltip.visible and event.is_action_pressed("ui_cancel"):
		_close_item_tooltip()
		get_viewport().set_input_as_handled()
		return
	if not _shop_mode and event is InputEventScreenTouch and event.pressed and _item_tooltip.visible and _item_tooltip.get_global_rect().has_point(event.position):
		return
	if not _shop_mode and (event is InputEventScreenTouch or event is InputEventScreenDrag) and _handle_formation_touch(event):
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_dismiss_tooltip_outside(event.position)
	if _shop_mode and (event is InputEventScreenTouch or event is InputEventScreenDrag):
		if _rest_touch(event):
			return
		_shop_touch(event)
		return
	if event is InputEventScreenTouch:
		if event.pressed and _dismiss_tooltip_outside(event.position):
			return
		if event.pressed:
			if _touch_index >= 0:
				return
			_touch_source = _source_at(event.position)
			if _touch_source.is_empty():
				return
			_touch_index = event.index
			_touch_origin = event.position
			_touch_started_at = Time.get_ticks_msec()
			_touch_dragging = false
		elif event.index == _touch_index:
			if event.canceled:
				_cancel_touch_drag()
				return
			if _touch_dragging:
				var destination: Dictionary = _target_at(event.position)
				if not destination.is_empty():
					_transfer_item(str(_touch_source["kind"]), _touch_source["slot"], str(destination["kind"]), destination["slot"])
			elif event.position.distance_to(_touch_origin) < 16.0:
				var destination: Dictionary = _source_at(event.position)
				if destination == _touch_source:
					if destination["kind"] == "bag":
						_on_bag_slot_activated(int(destination["slot"]))
					elif destination["kind"] == "prepared_potion":
						_select_prepared_potion(int(destination["slot"]))
					else:
						_select_equipped(str(destination["slot"]))
			_cancel_touch_drag()
	elif event is InputEventScreenDrag and event.index == _touch_index:
		if _touch_source.get("kind") == "prepared_potion" and (_selected_member == null or _selected_member.prepared_potion_id(int(_touch_source["slot"])).is_empty()):
			return
		if not _touch_dragging and event.position.distance_to(_touch_origin) > 16.0 and Time.get_ticks_msec() - _touch_started_at >= 180:
			_touch_dragging = true
			_hide_item_tooltip()
			_touch_preview = TextureRect.new()
			var item_id: String = ""
			if str(_touch_source["kind"]) == "bag":
				item_id = _entries[int(_touch_source["slot"])]
			elif _touch_source["kind"] == "prepared_potion":
				item_id = _selected_member.prepared_potion_id(int(_touch_source["slot"]))
			else:
				item_id = _session.equipment_item_id(str(_touch_source["slot"]))
			var item: ItemDefinition = ItemCatalog.get_item(item_id)
			_touch_preview.texture = item.icon if item != null else null
			_touch_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_touch_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			_touch_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			_touch_preview.size = Vector2(56, 56)
			var offsets := InventoryFootprint.offsets(item)
			if offsets.size() > 1 and _touch_preview.texture != null:
				_touch_preview.stretch_mode = TextureRect.STRETCH_SCALE
				InventoryGridSlot.configure_piece_texture(_touch_preview, offsets, _bag_cell_size)
			add_child(_touch_preview)
		if _touch_dragging and _touch_preview != null:
			_touch_preview.global_position = event.position + Vector2(25, -75)
			_update_touch_target(_target_at(event.position))


func _set_touch_target_state(destination: Dictionary, state: int) -> void:
	if destination.is_empty() or destination["kind"] not in ["bag", "equipment", "prepared_potion"]:
		return
	if destination["kind"] == "bag":
		var index: int = int(destination["slot"])
		if index >= 0 and index < _bag_slots.size():
			_bag_slots[index].set_drag_drop_state(state, "touch")
	elif destination["kind"] == "prepared_potion":
		var index: int = int(destination["slot"])
		if index >= 0 and index < _mannequin.potion_slots.size():
			_mannequin.potion_slots[index].set_drag_drop_state(state, "touch")
	else:
		var slot: EquipmentSlotControl = _mannequin.slots.get(destination["slot"]) as EquipmentSlotControl
		if slot != null:
			slot.set_drag_drop_state(state, "touch")


func _update_touch_target(destination: Dictionary) -> void:
	if destination == _touch_target:
		return
	_set_touch_target_state(_touch_target, 0)
	_touch_target = destination.duplicate()
	if not destination.is_empty():
		var accepted: bool = _can_transfer(str(_touch_source["kind"]), _touch_source["slot"], str(destination["kind"]), destination["slot"])
		_set_touch_target_state(destination, 1 if accepted else 2)


func _cancel_touch_drag() -> void:
	_touch_index = -1
	_touch_source.clear()
	_touch_dragging = false
	_set_touch_target_state(_touch_target, 0)
	_touch_target.clear()
	if _touch_preview != null:
		_touch_preview.queue_free()
		_touch_preview = null


func _cancel_drag() -> void:
	_cancel_touch_drag()
	_cancel_formation_touch()
	if visible and get_viewport() != null and get_viewport().gui_is_dragging():
		get_viewport().gui_cancel_drag()
	for slot in _bag_slots:
		slot.cancel_gesture()
	for slot in _mannequin.slots.values():
		slot.set_drag_drop_state(0)


func close_by_player() -> void:
	dismiss()
	closed.emit()


func dismiss() -> void:
	if is_instance_valid(_shop_confirmation):
		_shop_confirmation.hide()
	_hide_item_tooltip()
	_cancel_drag()
	hide()
	set_process_input(false)
	if _session != null:
		_session.inventory_member = null
		_session.item_durability_changed.disconnect(_on_durability_changed)
	_shop_sale_confirmation.hide()
	_pending_equipped_sale.clear()
	_cancel_personal_upgrade()
	_shop_shelf.clear()
	_shop_mode = false
	_set_shop_layout(false)
	_shop_shelf.hide()
	_shop_footer.hide()
	_close_button.show()
	show_shop_error("")
	for slot: EquipmentSlotControl in _mannequin.slots.values():
		slot.double_action_enabled = false
		slot.drop_validator = Callable()
	set_process(false)
	_session = null
	_selected_member = null
	_selector_members.clear()
	for slot in _bag_slots:
		slot.session = null
	_mannequin.clear_session()
	_reset_selection()


func _build_shop_controls() -> void:
	_inventory_card_style = _card.get_theme_stylebox("panel")
	_shop_card_style = _inventory_card_style.duplicate() as StyleBoxFlat
	_shop_card_style.bg_color = Color("24201b")
	_shop_card_style.border_color = Color("937448")
	_shop_card_style.set_border_width_all(1)
	_shop_background = TextureRect.new()
	_shop_background.name = "ShopBackground"
	_shop_background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shop_background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_shop_background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_shop_background.self_modulate = Color(0.82, 0.80, 0.76)
	var lighting := ShaderMaterial.new()
	lighting.shader = preload("res://shaders/shop_ambient_light.gdshader")
	_shop_background.material = lighting
	add_child(_shop_background)
	move_child(_shop_background, _card.get_parent().get_index())
	_shop_background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shop_background.hide()
	_shop_panel_style = SHOP_THEME.get_stylebox("panel", "ShopPanel").duplicate() as StyleBoxFlat
	_inventory_content = _columns.get_parent() as VBoxContainer
	_columns_index = _columns.get_index()
	_shop_title = Label.new()
	_shop_title.text = "Лавка подземных редкостей"
	_shop_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_shop_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_shop_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_shop_title.add_theme_color_override("font_color", Color(0.9, 0.78, 0.55))
	_shop_title.add_theme_font_size_override("font_size", 22)
	_shop_title.add_theme_font_override("font", SHOP_TITLE_FONT)
	_shop_title.add_theme_color_override("font_shadow_color", Color(0.08, 0.05, 0.025, 0.85))
	_shop_title.add_theme_constant_override("shadow_offset_y", 2)
	var title_style := StyleBoxFlat.new()
	title_style.bg_color = Color(0.11, 0.085, 0.055, 0.72)
	title_style.border_color = Color("a0804d")
	title_style.border_width_top = 1
	title_style.border_width_bottom = 1
	title_style.content_margin_left = 8.0
	title_style.content_margin_right = 8.0
	title_style.content_margin_top = 2.0
	title_style.content_margin_bottom = 2.0
	_shop_title.add_theme_stylebox_override("normal", title_style)
	var header := _gold_label.get_parent().get_parent()
	header.add_child(_shop_title)
	header.move_child(_shop_title, 0)
	_shop_title.hide()
	_shop_pages = HBoxContainer.new()
	_shop_pages.name = "ShopPages"
	var pages := ButtonGroup.new()
	for index in range(2):
		var button := Button.new()
		button.text = ["Рюкзак", "Торговец"][index]
		button.toggle_mode = true
		button.button_group = pages
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.y = 40
		button.theme = SHOP_THEME
		button.theme_type_variation = &"TradePage"
		button.pressed.connect(_select_shop_page.bind(index))
		button.set_drag_forwarding(Callable(), _can_drop_on_page.bind(index), _drop_on_page.bind(index))
		_shop_pages.add_child(button)
		if index == 0:
			_shop_owned_page = button
		else:
			_shop_vendor_page = button
	_inventory_content.add_child(_shop_pages)
	_inventory_content.move_child(_shop_pages, _columns_index + 1)
	_shop_pages.hide()
	_shop_body = %ShopTradingAreas
	_shop_owned_panel = _shop_body.get_node("%OwnedPanel")
	_shop_owned_title = _shop_body.get_node("%OwnedTitle")
	_shop_owned_filter = _shop_body.get_node("%OwnedFilter")
	_shop_services = _shop_body.get_node("%Services")
	_shop_owned_gold = _shop_body.get_node("%OwnedGoldBar")
	_shop_owned_gold_label = _shop_body.get_node("%OwnedGoldLabel")
	_shop_scroll = _shop_body.get_node("%ShopContentScroll")
	_shop_owned_upgrades = _shop_body.get_node("%OwnedUpgrades")
	_shop_vendor_panel = _shop_body.get_node("%VendorPanel")
	_shop_vendor_title = _shop_body.get_node("%VendorTitle")
	_shop_shelf = _shop_body.get_node("%ShopShelf")
	for panel in [_shop_owned_panel, _shop_vendor_panel]:
		panel.add_theme_stylebox_override("panel", _shop_panel_style)
		panel.draw.connect(_draw_shop_panel_frame.bind(panel))
		panel.resized.connect(panel.queue_redraw)
	_shop_owned_filter.item_selected.connect(_select_shop_filter)
	_shop_services.pressed.connect(_open_shop_services)
	_clear_owned_upgrades()
	_shop_owned_upgrades.hide()
	_shop_scroll.resized.connect(_resize_shop_scroll)
	_shop_scroll.get_v_scroll_bar().value_changed.connect(func(_value: float) -> void: _hide_item_tooltip())
	_shop_shelf.hide()
	_shop_shelf.offer_inspected.connect(_inspect_offer)
	_shop_shelf.sale_requested.connect(_sell_item)
	_shop_shelf.owned_sale_validator = func(id: String) -> bool: return _owned_sale_quote(id).get("available", false)
	_shop_shelf.filter_changed.connect(_hide_item_tooltip)
	_shop_shelf.section_changed.connect(_on_shop_section_changed)
	_shop_shelf.upgrade_inspected.connect(_inspect_upgrade)
	_shop_shelf._scroll.get_v_scroll_bar().value_changed.connect(func(_value: float) -> void: _hide_item_tooltip())
	_shop_shelf._scroll.resized.connect(_shop_vendor_panel.queue_redraw)
	for content in [_shop_shelf._grid, _shop_shelf._upgrade_list]:
		content.resized.connect(_shop_vendor_panel.queue_redraw)
		content.minimum_size_changed.connect(_shop_vendor_panel.queue_redraw)
		content.visibility_changed.connect(_shop_vendor_panel.queue_redraw)
	_shop_sale_confirmation = GameConfirmationDialog.new()
	_shop_sale_confirmation.title = "Продажа"
	_shop_sale_confirmation.exclusive = true
	_shop_sale_confirmation.ok_button_text = "Продать"
	_shop_sale_confirmation.cancel_button_text = "Отмена"
	_shop_sale_confirmation.confirmed.connect(_confirm_equipped_sale)
	_shop_sale_confirmation.canceled.connect(_cancel_equipped_sale)
	_shop_sale_confirmation.close_requested.connect(_cancel_equipped_sale)

	add_child(_shop_sale_confirmation)
	_shop_error = Label.new()
	_shop_error.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_shop_error.add_theme_color_override("font_color", Color(0.94, 0.53, 0.48))
	_inventory_content.add_child(_shop_error)
	_shop_error.hide()
	_shop_footer = HFlowContainer.new()
	_shop_footer.name = "ShopNavigation"
	_card.get_node("Margins/Content").add_child(_shop_footer)
	_shop_footer.alignment = FlowContainer.ALIGNMENT_CENTER
	_shop_exit = StoneMenuButton.adventure_action("Сохранить\nи выйти")
	_shop_exit.name = "ShopSaveExit"
	_shop_exit.pressed.connect(close_by_player)
	_shop_footer.add_child(_shop_exit)
	_shop_start = StoneMenuButton.adventure_action("Далее")
	_shop_start.name = "ShopContinue"
	_shop_start.pressed.connect(_confirm_shop_departure)
	_shop_footer.add_child(_shop_start)
	_shop_confirmation = GameConfirmationDialog.new()
	_shop_confirmation.title = "Подтверждение"
	_shop_confirmation.dialog_text = "Вы ничего не забыли?"
	_shop_confirmation.ok_button_text = "Да"
	_shop_confirmation.cancel_button_text = "Нет"
	_shop_confirmation.exclusive = true
	_shop_confirmation.confirmed.connect(func() -> void:
		if visible and _shop_mode and _session != null and _session.expedition != null and not _shop_start.disabled:
			shop_start_requested.emit())
	add_child(_shop_confirmation)
	_shop_footer.hide()
	for slot: EquipmentSlotControl in _mannequin.slots.values():
		slot.double_activated.connect(func(id: String) -> void:
			if _shop_mode:
				_sell_item("equipment", id)
			else:
				_select_equipped(id))


func _confirm_shop_departure() -> void:
	if visible and _shop_mode and _session != null and _session.expedition != null and not _shop_start.disabled and not _shop_confirmation.visible:
		_hide_item_tooltip()
		_shop_confirmation.present()


func _build_trade_tooltip() -> void:
	_inventory_tooltip_style = _item_tooltip.get_theme_stylebox("panel")
	_trade_actions_parent = _equip_button.get_parent() as Control
	_trade_action.pressed.connect(_execute_trade_action)
	_item_tooltip.draw.connect(_draw_trade_tooltip_frame)


func _configure_trade_tooltip(enabled: bool) -> void:
	if enabled:
		if _shop_tooltip_style == null:
			_shop_tooltip_style = _inventory_tooltip_style.duplicate() as StyleBoxFlat
			_shop_tooltip_style.bg_color = Color(0.075, 0.075, 0.065, 0.98)
			if _trade_tooltip_frame != null:
				_apply_trade_frame_margins(_shop_tooltip_style, 12.0)
		_item_tooltip.add_theme_stylebox_override("panel", _shop_tooltip_style)
		if _trade_actions_parent.get_parent() != _details:
			_trade_actions_parent.reparent(_details, false)
	else:
		_item_tooltip.add_theme_stylebox_override("panel", _inventory_tooltip_style)
		_trade_actions_parent.show()
		_use_feedback.show()
		if _trade_actions_parent.get_parent() == _details:
			_trade_actions_parent.reparent(_price_footer.get_parent(), false)
			_price_footer.get_parent().move_child(_trade_actions_parent, _price_footer.get_index())
	_item_tooltip.queue_redraw()


func _draw_trade_tooltip_frame() -> void:
	if _shop_mode and _trade_tooltip_frame != null:
		_item_tooltip.draw_style_box(_trade_tooltip_frame, Rect2(Vector2.ZERO, _item_tooltip.size))


func _set_trade_action(quote: Dictionary, action: String) -> void:
	_trade_action_quote = quote.duplicate(true)
	_trade_action.visible = not quote.is_empty()
	_trade_action.disabled = not quote.get("available", false)
	_trade_action.text = action
	_trade_action.tooltip_text = str(quote.get("reason", ""))
	if quote.has("price"):
		_show_trade_price(int(quote.price))
	else:
		_trade_price.text = "—"
		_price_footer.visible = not quote.is_empty()


func _execute_trade_action() -> void:
	if not _shop_mode or _session == null or not _item_tooltip.visible or _trade_action.disabled:
		return
	var quote := _trade_action_quote.duplicate(true)
	if quote.has("upgrade_id"):
		if _shop_shelf.section != "upgrades" or _shop_filter_member == null or quote.member_id != _shop_filter_member.instance_id:
			return
		_purchase_personal_upgrade(_shop_filter_member, quote.upgrade_id, quote)
	elif quote.has("section"):
		_buy_offer(quote.section, quote.offer_id, -1, quote)
	elif quote.get("kind") == "equipment":
		var instance_id := str(quote.get("instance", {}).get("instance_id", ""))
		if not instance_id.is_empty() and _owned_sale_quote(instance_id) == quote:
			_request_equipped_sale(instance_id, quote)
		else:
			_hide_item_tooltip()
			_refresh_contents()
	elif quote.get("kind") == "bag":
		_sell_item("bag", quote.slot, quote)


func _show_trade_price(price: int) -> void:
	_trade_price.text = str(price)
	_price_footer.show()
	_queue_tooltip_layout()


func show_shop_error(message: String) -> void:
	_shop_error.text = message
	_shop_error.visible = _shop_mode and not message.is_empty()


func _load_shop_artwork() -> void:
	if _shop_artwork_loaded:
		return
	_shop_artwork_loaded = true
	if ResourceLoader.exists(SHOP_BACKGROUND_PATH, "Texture2D"):
		_shop_background.texture = ResourceLoader.load(SHOP_BACKGROUND_PATH) as Texture2D
	if _shop_background.texture != null:
		_shop_card_style.bg_color = Color(0.065, 0.055, 0.042, 0.22)
		_shop_card_style.shadow_size = 0
	if ResourceLoader.exists(SHOP_MERCHANT_PATH, "Texture2D"):
		_shop_merchant = ResourceLoader.load(SHOP_MERCHANT_PATH) as Texture2D
		if _shop_merchant != null:
			var merchant_image := _shop_merchant.get_image()
			if merchant_image != null and not merchant_image.is_empty():
				_shop_merchant_region = Rect2(merchant_image.get_used_rect())
	if not ResourceLoader.exists(TRADE_FRAME_PATH, "Texture2D"):
		return
	var texture := ResourceLoader.load(TRADE_FRAME_PATH) as Texture2D
	if texture == null:
		return
	var image := texture.get_image()
	if image == null or image.is_empty():
		return
	var region := image.get_used_rect()
	if not region.has_area():
		return
	image = image.get_region(region)
	var scale_factor := minf(1.0, 144.0 / maxf(image.get_width(), image.get_height()))
	if scale_factor < 1.0:
		image.resize(maxi(1, roundi(image.get_width() * scale_factor)), maxi(1, roundi(image.get_height() * scale_factor)), Image.INTERPOLATE_LANCZOS)
	_trade_tooltip_frame = StyleBoxTexture.new()
	_trade_tooltip_frame.texture = ImageTexture.create_from_image(image)
	_trade_tooltip_frame.draw_center = false
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		var margin := (image.get_width() if side in [SIDE_LEFT, SIDE_RIGHT] else image.get_height()) * 0.125
		_trade_tooltip_frame.set_texture_margin(side, margin)
	_apply_trade_frame_margins(_shop_panel_style, 7.0)


func _apply_trade_frame_margins(style: StyleBoxFlat, minimum: float) -> void:
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		style.set_content_margin(side, maxf(minimum, _trade_tooltip_frame.get_texture_margin(side) + 2.0))
	style.set_border_width_all(0)


func _shop_merchant_rect() -> Rect2:
	if not _shop_mode or _shop_merchant == null or not _shop_merchant_region.has_area():
		return Rect2()
	var scroll := _shop_shelf._scroll
	var content: Control = _shop_shelf._upgrade_list if _shop_shelf.section == "upgrades" else _shop_shelf._grid
	var bounds := scroll.get_global_rect()
	bounds.position -= _shop_vendor_panel.global_position
	bounds.size.x -= scroll.get_v_scroll_bar().get_combined_minimum_size().x
	var occupied := maxf(content.size.y, content.get_combined_minimum_size().y) if content.visible else 0.0
	bounds.position.y += occupied
	bounds.size.y -= occupied
	bounds = bounds.grow(-8.0)
	if bounds.size.y < TradeItemCard.MIN_SIDE or bounds.size.x < TradeItemCard.MIN_SIDE:
		return Rect2()
	var available := Vector2(bounds.size.x * 0.72, bounds.size.y)
	var scale_factor := minf(available.x / _shop_merchant_region.size.x, available.y / _shop_merchant_region.size.y)
	var fitted := _shop_merchant_region.size * scale_factor
	return Rect2(bounds.end - fitted, fitted)


func _draw_shop_panel_frame(panel: PanelContainer) -> void:
	if not _shop_mode:
		return
	if panel == _shop_vendor_panel:
		var portrait_rect := _shop_merchant_rect()
		if portrait_rect.has_area():
			panel.draw_texture_rect_region(_shop_merchant, portrait_rect, _shop_merchant_region, Color(0.9, 0.87, 0.82, 0.85))
	if _trade_tooltip_frame != null:
		panel.draw_style_box(_trade_tooltip_frame, Rect2(Vector2.ZERO, panel.size))


func _set_shop_layout(enabled: bool) -> void:
	if enabled:
		_load_shop_artwork()
	_card.add_theme_stylebox_override("panel", _shop_card_style if enabled else _inventory_card_style)
	_shop_background.visible = enabled and _shop_background.texture != null
	_shop_owned_panel.queue_redraw()
	_shop_vendor_panel.queue_redraw()
	_configure_trade_tooltip(enabled)
	_shop_body.visible = enabled
	_shop_pages.visible = enabled and _shop_narrow
	if not enabled:
		_stop_shop_feedback()
	_shop_title.visible = enabled
	_gold_bar.visible = not enabled
	(_gold_label.get_parent() as Control).size_flags_horizontal = Control.SIZE_FILL if enabled else Control.SIZE_EXPAND_FILL
	if _shop_owned_gold != null:
		_shop_owned_gold.visible = enabled
	_columns.visible = not enabled
	_hero_selector.visible = not enabled
	if enabled:
		_bag_overflow.hide()
		if _bag_grid.get_parent() != _shop_scroll:
			_inventory_grid_spacing = Vector2i(_bag_grid.get_theme_constant("h_separation"), _bag_grid.get_theme_constant("v_separation"))
			_bag_grid.add_theme_constant_override("h_separation", int(TradeItemCard.GAP))
			_bag_grid.add_theme_constant_override("v_separation", int(TradeItemCard.GAP))
		if _bag_grid.get_parent() != _shop_scroll:
			_bag_grid.reparent(_shop_scroll, false)
		_bag_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_shop_scroll.scroll_vertical = 0
	else:
		_clear_shop_equipped()
		_clear_owned_upgrades()
		_shop_owned_upgrades.hide()
		_bag_grid.show()
		for slot in _bag_slots:
			slot.clear_trade()
			slot.show()
		if _bag_grid.get_parent() != _bag:
			_bag_grid.reparent(_bag, false)
			_bag_grid.add_theme_constant_override("h_separation", _inventory_grid_spacing.x)
			_bag_grid.add_theme_constant_override("v_separation", _inventory_grid_spacing.y)
		_bag_grid.position = Vector2.ZERO
		_shop_filter_member = null


func _resize_shop_scroll() -> void:
	if not _shop_mode:
		return
	var width := _shop_scroll.size.x
	if width <= 0.0:
		return
	var usable := maxf(1.0, width - _shop_scroll.get_v_scroll_bar().get_combined_minimum_size().x)
	var columns := TradeItemCard.columns_for(usable)
	_bag_grid.columns = columns
	_bag_cell_size = TradeItemCard.side_for(usable, columns)
	for slot in _bag_slots:
		slot.set_cell_size(_bag_cell_size)
	for tile: InventoryGridSlot in _shop_equipped_tiles.values():
		tile.set_cell_size(_bag_cell_size)
	_queue_tooltip_layout()


func _layout_shop_body(available: Vector2) -> void:
	var narrow := available.x < 560.0
	if _shop_narrow != narrow:
		_cancel_drag()
		_hide_item_tooltip()
	_shop_narrow = narrow
	_apply_shop_page()
	_resize_shop_scroll()


func _select_shop_page(index: int) -> void:
	if not _shop_mode or not _shop_narrow or index not in [0, 1] or index == _shop_page:
		return
	_cancel_drag()
	_hide_item_tooltip()
	_shop_page = index
	_apply_shop_page()
	_resize_shop_scroll.call_deferred()


func _apply_shop_page() -> void:
	_shop_pages.visible = _shop_mode and _shop_narrow
	_shop_owned_page.set_pressed_no_signal(_shop_page == 0)
	_shop_vendor_page.set_pressed_no_signal(_shop_page == 1)
	_shop_owned_panel.visible = not _shop_narrow or _shop_page == 0
	_shop_vendor_panel.visible = not _shop_narrow or _shop_page == 1


func _can_drop_on_page(_position: Vector2, data: Variant, index: int) -> bool:
	if not _shop_mode or _session == null or not _shop_narrow or index == _shop_page or not data is Dictionary or _shop_shelf.section == "upgrades" or _shop_sale_confirmation.visible:
		return false
	if index == 0 and data.get("kind") in ["stock", "buyback"]:
		return ShopTradeService.buy_quote(_session, data.kind, data.slot).get("available", false)
	if index == 1:
		return _shop_shelf._can_drop_data(Vector2.ZERO, data)
	return false


func _drop_on_page(position: Vector2, data: Variant, index: int) -> void:
	if not _can_drop_on_page(position, data, index):
		return
	if index == 0:
		_buy_offer(data.kind, str(data.slot))
	else:
		_sell_item(data.kind, data.slot)


func _stop_shop_feedback() -> void:
	if _shop_feedback != null and _shop_feedback.is_valid():
		_shop_feedback.kill()
	if _shop_owned_gold != null:
		_shop_owned_gold.modulate = Color.WHITE
	_gold_label.modulate = Color.WHITE
	_shop_owned_title.modulate = Color.WHITE
	_shop_vendor_title.modulate = Color.WHITE
	_shop_owned_page.modulate = Color.WHITE
	_shop_vendor_page.modulate = Color.WHITE


func _play_shop_feedback(owned: bool) -> void:
	_stop_shop_feedback()
	var title: Control = _shop_owned_title if owned else _shop_vendor_title
	if _shop_narrow:
		title = _shop_owned_page if owned else _shop_vendor_page
	if _shop_owned_gold != null:
		_shop_owned_gold.modulate = Color(1.5, 1.22, 0.73)
	_gold_label.modulate = Color(1.5, 1.22, 0.73)
	title.modulate = Color(1.5, 1.22, 0.73)
	_shop_feedback = create_tween().set_parallel(true)
	if _shop_owned_gold != null:
		_shop_feedback.tween_property(_shop_owned_gold, "modulate", Color.WHITE, 0.35)
	_shop_feedback.tween_property(_gold_label, "modulate", Color.WHITE, 0.35)
	_shop_feedback.tween_property(title, "modulate", Color.WHITE, 0.35)


func _build_shop_filters(preserve_selection: bool = false) -> void:
	var selected_id := _shop_filter_member.instance_id if preserve_selection and _shop_filter_member != null else ""
	var selected_category := _shop_category if preserve_selection else -1
	var upgrades := _shop_shelf.section == "upgrades"
	_shop_owned_filter.clear()
	_shop_owned_filter.add_item("Все герои" if upgrades else "Все")
	_shop_owned_filter.set_item_metadata(0, -1)
	if not upgrades:
		for category in [["Доспехи", ItemDefinition.TradeCategory.ARMOR], ["Аксессуары", ItemDefinition.TradeCategory.ACCESSORY], ["Зелья", ItemDefinition.TradeCategory.POTION]]:
			_shop_owned_filter.add_item(category[0])
			_shop_owned_filter.set_item_metadata(_shop_owned_filter.item_count - 1, category[1])
	var selected := 0
	if not upgrades and selected_id.is_empty():
		for index in range(_shop_owned_filter.item_count):
			if _shop_owned_filter.get_item_metadata(index) == selected_category:
				selected = index
	for member in _session.party:
		if member.health > 0:
			_shop_owned_filter.add_item(member.definition.display_name)
			_shop_owned_filter.set_item_metadata(_shop_owned_filter.item_count - 1, member.instance_id)
			if member.instance_id == selected_id:
				selected = _shop_owned_filter.item_count - 1
	_shop_owned_filter.select(selected)
	var value: Variant = _shop_owned_filter.get_item_metadata(selected)
	_shop_filter_member = ShopTradeService._rest_member(_session, str(value)) if value is String else null
	_shop_category = int(value) if value is int else -1
	_shop_services.disabled = _shop_filter_member == null


func _select_shop_filter(index: int) -> void:
	_cancel_personal_upgrade()
	_cancel_drag()
	_hide_item_tooltip()
	var value: Variant = _shop_owned_filter.get_item_metadata(index)
	_shop_filter_member = ShopTradeService._rest_member(_session, str(value)) if value is String else null
	_shop_category = int(value) if value is int else -1
	_selected_member = _shop_filter_member
	if _selected_armament:
		_reset_selection()
	elif not _selected_instance_id.is_empty() and not _selected_equipped_slot.is_empty():
		var context := _owned_equipment_context(_selected_instance_id)
		if context.is_empty() or (_shop_filter_member != null and context.member != _shop_filter_member) or not _matches_shop_category(ItemCatalog.get_item(_selected_item_id)):
			_reset_selection()
		else:
			_selected_member = context.member
	elif not _matches_shop_category(ItemCatalog.get_item(_selected_item_id)):
		_reset_selection()
	_session.inventory_member = _selected_member
	_shop_services.disabled = _shop_filter_member == null
	_refresh_contents()
	_shop_scroll.scroll_vertical = 0


func _on_shop_section_changed() -> void:
	_cancel_personal_upgrade()
	_cancel_equipped_sale()
	_cancel_drag()
	_hide_item_tooltip()
	_reset_selection()
	_build_shop_filters(true)
	_selected_member = _shop_filter_member
	_session.inventory_member = _selected_member
	_refresh_contents()
	_shop_scroll.scroll_vertical = 0
	_shop_shelf._scroll.scroll_vertical = 0


func _clear_owned_upgrades() -> void:
	for child in _shop_owned_upgrades.get_children():
		_shop_owned_upgrades.remove_child(child)
		child.queue_free()


func _refresh_upgrade_layout() -> void:
	var upgrades := _shop_shelf.section == "upgrades"
	_shop_owned_title.text = "Приобретённые улучшения" if upgrades else "Рюкзак отряда"
	_shop_vendor_title.text = "Модернизация" if upgrades else "Товары торговца"
	_shop_owned_page.text = "Улучшения" if upgrades else "Рюкзак"
	_shop_vendor_page.text = "Модернизация" if upgrades else "Торговец"
	_bag_grid.visible = not upgrades
	_shop_owned_upgrades.visible = upgrades
	_clear_owned_upgrades()
	if not upgrades:
		return
	for member in _session.party:
		if member.health <= 0 or member.personal_armament == null or (_shop_filter_member != null and member != _shop_filter_member):
			continue
		for upgrade in member.personal_armament.definition.allowed_upgrades:
			if upgrade == null or int(member.personal_armament.upgrade_levels.get(upgrade.upgrade_id, 0)) <= 0:
				continue
			var tile := preload("res://scenes/ui/inventory/components/shop_upgrade_tile.tscn").instantiate() as ShopUpgradeTile
			tile.configure(member, upgrade, {}, true, false)
			_shop_owned_upgrades.add_child(tile)
			tile.pressed.connect(_inspect_upgrade.bind(tile))


func _inspect_upgrade(tile: ShopUpgradeTile) -> void:
	if not _shop_mode or _shop_shelf.section != "upgrades" or not is_instance_valid(tile) or not _session.party.has(tile.member):
		return
	_reset_selection()
	_clear_item_info()
	_use_feedback.text = ""
	var member := tile.member
	var upgrade := tile.upgrade
	var state := member.personal_armament
	var level := int(state.upgrade_levels.get(upgrade.upgrade_id, 0))
	var next_level := level
	var quote: Dictionary = {}
	if not tile.owned:
		quote = PersonalArmamentUpgradeService.quote(_session, member.instance_id, upgrade.upgrade_id)
		if quote.is_empty() or upgrade.level_definition(int(quote.next_level)) == null:
			return
		next_level = int(quote.next_level)
	_item_icon.texture = state.definition.icon
	_item_name.text = upgrade.display_name
	var details := PackedStringArray([member.definition.display_name, state.definition.display_name, DescriptionTemplate.upgrade_stage(level, upgrade.level_limit(), next_level)])
	details.append_array(DescriptionTemplate.armament_upgrade_damage(member, upgrade, next_level))
	if tile.owned:
		if level == upgrade.level_limit():
			details.append("Максимальная ступень")
	else:
		if member != _shop_filter_member:
			quote.available = false
			quote.reason = "Герой не выбран"
		_set_trade_action(quote, "Улучшить")
		if not quote.available:
			details.append(str(quote.reason))
	_item_properties.text = "\n".join(details)
	_item_properties.show()
	_shop_offer_source = tile
	_detail_scroll.scroll_vertical = 0
	_show_item_tooltip()


func _open_shop_services() -> void:
	var index := _selector_members.find(_shop_filter_member)
	if index >= 0:
		_inspect_shop_hero(index)


func _clear_shop_equipped() -> void:
	for tile: InventoryGridSlot in _shop_equipped_tiles.values():
		_bag_grid.remove_child(tile)
		tile.queue_free()
	_shop_equipped_tiles.clear()


func _matches_shop_category(item: ItemDefinition) -> bool:
	return _shop_category < 0 or item == null or item.trade_category == _shop_category


func _refresh_shop_owned() -> void:
	_clear_shop_equipped()
	for slot in _bag_slots:
		var item := ItemCatalog.get_item(slot.item_id)
		slot.visible = _matches_shop_category(item) and (_session.inventory_anchor_at(slot.cell_index) in [-1, slot.cell_index])
		slot.configure_trade(item, _session.item_instance(_session.inventory_instance_id(slot.slot_index)), _session.inventory_slot_quantity(slot.slot_index), _shop_sale_quotes.get("bag:%d" % slot.slot_index, {}))
	for member in _session.party:
		if _shop_filter_member != null and member != _shop_filter_member:
			continue
		for slot_id in EquipmentSlotRules.SLOT_IDS:
			var id := _session.equipment_instance_id(slot_id, member)
			var instance := _session.item_instance(id)
			if instance == null:
				continue
			var item := ItemCatalog.get_item(instance.item_id)
			if item == null or (_shop_category >= 0 and item.trade_category != _shop_category):
				continue
			var tile := preload("res://scenes/ui/inventory/components/inventory_grid_slot.tscn").instantiate() as InventoryGridSlot
			_bag_grid.add_child(tile)
			tile.configure(-1, item, 1, id == _selected_instance_id, _bag_cell_size, _session, instance)
			tile.configure_trade(item, instance, 1, ShopTradeService.sell_quote(_session, "equipment", slot_id, member), member.definition.display_name)
			tile.activated.connect(func(_index: int) -> void: _inspect_owned_equipment(id))
			tile.double_activated.connect(func(_index: int) -> void: _inspect_owned_equipment(id))
			_shop_equipped_tiles[id] = tile
			_bag_grid.move_child(tile, _shop_equipped_tiles.size() - 1)
	_resize_shop_scroll()


func _owned_equipment_context(instance_id: String) -> Dictionary:
	if instance_id.is_empty() or _session == null:
		return {}
	for member in _session.party:
		for slot in EquipmentSlotRules.SLOT_IDS:
			if _session.equipment_instance_id(slot, member) == instance_id:
				return {"member": member, "slot": slot}
	return {}


func _inspect_owned_equipment(instance_id: String) -> void:
	var context := _owned_equipment_context(instance_id)
	if context.is_empty():
		return
	_shop_shelf.select_offer("")
	_selected_member = context.member
	_session.inventory_member = context.member
	_select_equipped(context.slot)
	for id in _shop_equipped_tiles:
		_shop_equipped_tiles[id].set_selected(id == instance_id)
	_refresh_sale_quotes()
	_shop_state_signature = _shop_signature()


func _owned_sale_quote(instance_id: String) -> Dictionary:
	var context := _owned_equipment_context(instance_id)
	if context.is_empty():
		return {}
	return ShopTradeService.sell_quote(_session, "equipment", context.slot, context.member)


func _request_equipped_sale(instance_id: String, displayed_quote: Dictionary = {}) -> void:
	if not _shop_mode or _session == null or _shop_shelf.section == "upgrades" or _shop_sale_confirmation.visible:
		return
	var quote := _owned_sale_quote(instance_id)
	if displayed_quote.is_empty():
		var tile := _shop_equipped_tiles.get(instance_id) as InventoryGridSlot
		if tile != null:
			displayed_quote = tile._trade_card._quote
	if quote != displayed_quote or not quote.get("available", false):
		_hide_item_tooltip()
		_refresh_contents()
		return
	_pending_equipped_sale = {"id": instance_id, "quote": quote.duplicate(true)}
	_hide_item_tooltip()
	var item_name := ItemMagicCatalog.display_name(ItemCatalog.get_item(quote.item_id), _session.item_instance(instance_id))
	var context := _owned_equipment_context(instance_id)
	_shop_sale_confirmation.dialog_text = "%s\n%s · Цена: %d\nИспользуется героем. Продать?" % [item_name, context.member.definition.display_name, int(quote.price)]
	var width := mini(420, maxi(1, int(get_viewport().get_visible_rect().size.x) - 24))
	_shop_sale_confirmation.present(Vector2i(width, 0))
	_shop_sale_confirmation.get_cancel_button().grab_focus()


func _cancel_equipped_sale() -> void:
	_pending_equipped_sale.clear()
	_shop_sale_confirmation.hide()


func _confirm_equipped_sale() -> void:
	var pending := _pending_equipped_sale.duplicate(true)
	_pending_equipped_sale.clear()
	if not _shop_mode or _session == null or not visible or pending.is_empty() or _shop_shelf.section == "upgrades":
		return
	var context := _owned_equipment_context(pending.id)
	if context.is_empty() or _owned_sale_quote(pending.id) != pending.quote:
		_refresh_contents()
		return
	if ShopTradeService.sell(_session, pending.quote, context.member):
		_selected_member = _shop_filter_member
		_session.inventory_member = _selected_member
		_reset_selection()
		_refresh_contents()
		_play_shop_feedback(false)
		equipment_changed.emit()
	else:
		_refresh_contents()


func _shop_signature() -> Array:
	var member := _session._inventory_equipment_member()
	var instances: Array[Dictionary] = []
	for instance: ItemInstance in _session._item_instances.values():
		instances.append(instance.to_dict())
	var recovery: Array = []
	for hero in _session.party:
		recovery.append([hero.instance_id, hero.health, hero.effective_max_health(), hero.energy, hero.effective_max_energy(), hero.personal_armament.upgrade_levels.duplicate(true) if hero.personal_armament != null else {}, hero.equipped_instance_ids.duplicate()])
	var profile := ShopTradeService.service_profile(_session)
	return [profile.rest_price, profile.repair_value_percent, profile.repair_minimum_price, recovery, _session.gold, ShopTradeService._revision(_session), ShopTradeService._shop(_session), _session.inventory_slot_ids(), _session._bag_quantities.duplicate(), _session._bag_instance_ids.duplicate(), member.instance_id, member.equipped_instance_ids.duplicate(), instances]


func _refresh_sale_quotes() -> void:
	_shop_sale_quotes.clear()
	for index in range(_entries.size()):
		if not _entries[index].is_empty():
			_shop_sale_quotes["bag:%d" % index] = ShopTradeService.sell_quote(_session, "bag", index)
	for slot in EquipmentSlotRules.SLOT_IDS:
		if not _session.equipment_item_id(slot).is_empty():
			_shop_sale_quotes["equipment:" + slot] = ShopTradeService.sell_quote(_session, "equipment", slot)


func _process(_delta: float) -> void:
	if not _shop_mode or _session == null or not visible:
		return
	if _shop_signature() != _shop_state_signature:
		var inspected := _shop_hero_context
		var inspected_armament := _selected_armament and _item_tooltip.visible
		var inspected_offer := _shop_offer_source as ShopOfferTile if is_instance_valid(_shop_offer_source) else null
		var offer_id := inspected_offer.offer_id if _item_tooltip.visible and is_instance_valid(inspected_offer) else ""
		var offer_section := inspected_offer.section if not offer_id.is_empty() else ""
		var inspected_item := _selected_instance_id if _item_tooltip.visible and inspected == null and offer_id.is_empty() else ""
		var inspected_stack := _selected_item_id if _item_tooltip.visible and inspected == null and offer_id.is_empty() and inspected_item.is_empty() else ""
		var inspected_slot := _selected_index
		_cancel_drag()
		_hide_item_tooltip()
		_refresh_contents()
		var index := _selector_members.find(inspected)
		if inspected != null and index >= 0:
			_inspect_shop_hero(index)
		elif inspected_armament and _selected_armament:
			_show_item_tooltip()
		elif not offer_id.is_empty() and _shop_shelf.section == offer_section and _shop_shelf._tiles.has(offer_id):
			_inspect_offer(offer_section, offer_id)
		elif not inspected_item.is_empty() and _selected_instance_id == inspected_item:
			_show_item_tooltip()
		elif not inspected_stack.is_empty() and _selected_item_id == inspected_stack and _selected_index == inspected_slot:
			_show_item_tooltip()
	if _rest_touch_index >= 0 and _rest_touch_started >= 0 and Time.get_ticks_msec() - _rest_touch_started >= 500:
		_show_rest_reason()
	if _touch_dragging or get_viewport().gui_is_dragging():
		var point := _touch_preview.global_position - Vector2(22, -58) if _touch_preview != null else _shop_scroll.get_global_mouse_position()
		for scroll in [_shop_scroll, _shop_shelf._scroll]:
			var bounds: Rect2 = scroll.get_global_rect()
			if scroll.is_visible_in_tree() and bounds.has_point(point):
				if point.y < bounds.position.y + 24.0:
					scroll.scroll_vertical -= maxi(1, roundi(_delta * 280.0))
				elif point.y > bounds.end.y - 24.0:
					scroll.scroll_vertical += maxi(1, roundi(_delta * 280.0))


func _can_transfer(from_kind: String, from_slot: Variant, to_kind: String, to_slot: Variant) -> bool:
	if _session == null or (_shop_mode and _shop_shelf.section == "upgrades"):
		return false
	if _shop_mode and from_kind in ["stock", "buyback"]:
		if to_kind != "bag" or typeof(to_slot) != TYPE_INT:
			return false
		var quote := ShopTradeService.buy_quote(_session, from_kind, str(from_slot))
		if not quote.get("available", false) or to_slot < 0 or to_slot >= _entries.size():
			return false
		var item := ItemCatalog.get_item(quote.item_id)
		return (_entries[to_slot].is_empty() and InventoryFootprint.fits(InventoryFootprint.occupancy(_entries), item, to_slot)) or (item.stackable and _entries[to_slot] == item.item_id and _session.inventory_slot_quantity(to_slot) < item.stack_limit())
	if _shop_mode and to_kind == "shop":
		return _owned_sale_quote(str(from_slot)).get("available", false) if from_kind == "owned_equipment" else ShopTradeService.sell_quote(_session, from_kind, from_slot).get("available", false)
	if from_kind == "owned_equipment":
		return false
	return _session.can_transfer_inventory_item(from_kind, from_slot, to_kind, to_slot)


func _inspect_shop_hero(index: int) -> void:
	var member := _selector_members[index]
	_reset_selection()
	_clear_item_info()
	_item_icon.texture = member.definition.portrait
	_item_name.text = member.definition.display_name
	_item_properties.text = "HP: %d / %d\nЭнергия: %d / %d" % [member.health, member.effective_max_health(), member.energy, member.effective_max_energy()]
	_item_properties.show()
	_shop_hero_context = member
	_shop_offer_source = _shop_services if _shop_mode else _hero_selector.get_child(index) as Control
	_use_feedback.text = ""
	_rest_quote = ShopTradeService.rest_quote(_session, member.instance_id)
	_rest_button.visible = not _rest_quote.is_empty()
	_rest_button.disabled = not _rest_quote.get("available", false)
	_rest_button.text = "Отдохнуть за %d монет" % int(_rest_quote.get("price", 0))
	_rest_button.tooltip_text = str(_rest_quote.get("reason", ""))
	_set_repair_quote(ShopTradeService.repair_all_quote(_session, member.instance_id))
	_show_item_tooltip()



func _show_personal_armament(member: HeroState) -> void:
	_clear_item_info()
	_use_feedback.text = ""
	var state: PersonalArmamentState = member.personal_armament
	if state == null or state.definition == null:
		return
	var armament: PersonalArmamentDefinition = state.definition
	_item_icon.texture = armament.icon
	_item_name.text = armament.display_name
	_item_properties.text = "\n".join(DescriptionTemplate.armament_damage_summary(state))
	_item_properties.show()
	_populate_personal_upgrades(member)
	_detail_scroll.scroll_vertical = 0


func _populate_personal_upgrades(member: HeroState) -> void:
	if member == null or member.personal_armament == null:
		return
	var state: PersonalArmamentState = member.personal_armament
	for upgrade: PersonalArmamentUpgradeDefinition in state.definition.allowed_upgrades:
		if upgrade == null:
			continue
		var level: int = int(state.upgrade_levels.get(upgrade.upgrade_id, 0))
		var row := preload("res://scenes/ui/inventory/components/personal_armament_upgrade_row.tscn").instantiate() as VBoxContainer
		_armament_upgrades.add_child(row)
		(row.get_node("%UpgradeName") as Label).text = upgrade.display_name
		(row.get_node("%UpgradeStage") as Label).text = DescriptionTemplate.upgrade_stage(level, upgrade.level_limit(), level)
		var damage := row.get_node("%UpgradeDamage") as Label
		damage.text = "\n".join(DescriptionTemplate.armament_upgrade_damage(member, upgrade, level))
		damage.visible = not damage.text.is_empty()
	_armament_upgrades.visible = _armament_upgrades.get_child_count() > 0


func _purchase_personal_upgrade(member: HeroState, upgrade_id: String, displayed_quote: Dictionary) -> void:
	if not _shop_mode or _session == null or _shop_shelf.section != "upgrades" or member != _shop_filter_member or not _session.party.has(member) or member.health <= 0 or _shop_upgrade_confirmation.visible:
		return
	var current_quote := PersonalArmamentUpgradeService.quote(_session, member.instance_id, upgrade_id)
	if current_quote != displayed_quote or not current_quote.get("available", false):
		_hide_item_tooltip()
		_refresh_contents()
		return
	var upgrade := member.personal_armament.definition.upgrade_by_id(upgrade_id)
	_pending_upgrade_quote = current_quote.duplicate(true)
	show_shop_error("")
	var lines := PackedStringArray([member.definition.display_name, upgrade.display_name, DescriptionTemplate.upgrade_stage(int(current_quote.level), upgrade.level_limit(), int(current_quote.next_level))])
	lines.append_array(DescriptionTemplate.armament_upgrade_damage(member, upgrade, int(current_quote.next_level)))
	lines.append("Цена: %d золота" % int(current_quote.price))
	_shop_upgrade_confirmation.dialog_text = "\n".join(lines)
	_hide_item_tooltip()
	_shop_upgrade_confirmation.present()


func _cancel_personal_upgrade() -> void:
	_pending_upgrade_quote.clear()
	_shop_upgrade_confirmation.hide()


func _confirm_personal_upgrade() -> void:
	var pending := _pending_upgrade_quote.duplicate(true)
	_pending_upgrade_quote.clear()
	if not _shop_mode or _session == null or not visible or pending.is_empty() or _shop_shelf.section != "upgrades" or _shop_filter_member == null or _shop_filter_member.instance_id != pending.member_id:
		return
	if PersonalArmamentUpgradeService.purchase(_session, pending):
		_refresh_contents()
		_play_shop_feedback(true)
		equipment_changed.emit()
	else:
		_refresh_contents()
		show_shop_error("Покупка недоступна")


func _rest_selected() -> void:
	if not _shop_mode or _session == null or _shop_hero_context == null or not _rest_button.visible or _rest_button.disabled:
		return
	var member := _shop_hero_context
	var quote := ShopTradeService.rest_quote(_session, member.instance_id)
	if quote == _rest_quote and quote.get("available", false) and ShopTradeService.rest(_session, quote):
		_play_shop_feedback(true)
	_refresh_contents()
	var index := _selector_members.find(member)
	if index >= 0:
		_inspect_shop_hero(index)


func _set_repair_quote(quote: Dictionary) -> void:
	_repair_quote = quote
	_repair_button.visible = _shop_mode and not quote.is_empty()
	_repair_button.disabled = not quote.get("available", false)
	var all_equipment: bool = quote.get("scope", "") == "equipment"
	_repair_button.text = "Отремонтировать всё надетое" if all_equipment else "Отремонтировать"
	var price := int(quote.get("price", 0))
	if price > 0:
		_repair_button.text += ("\nза %d монет" if all_equipment else " за %d монет") % price
	_repair_button.tooltip_text = str(quote.get("reason", ""))
	if quote.get("available", false) and not all_equipment:
		var plan: Dictionary = quote.entries[0].plan
		_repair_button.tooltip_text = "Прочность после ремонта: %d / %d" % [plan.target_maximum, plan.target_maximum]


func _repair_selected() -> void:
	if not _shop_mode or _session == null or not _item_tooltip.visible or not _repair_button.visible or _repair_button.disabled:
		return
	var inspected := _shop_hero_context
	var instance_id := _selected_instance_id
	var quote := ShopTradeService.repair_all_quote(_session, inspected.instance_id) if inspected != null else ShopTradeService.repair_quote(_session, instance_id)
	if quote == _repair_quote and quote.get("available", false) and ShopTradeService.repair(_session, quote):
		_play_shop_feedback(true)
	_hide_item_tooltip()
	_refresh_contents()
	var index := _selector_members.find(inspected)
	if inspected != null and index >= 0:
		_inspect_shop_hero(index)
	elif not instance_id.is_empty() and _selected_instance_id == instance_id:
		_show_item_tooltip()


func _rest_touch(event: InputEvent) -> bool:
	if event is InputEventScreenTouch and event.pressed and _item_tooltip.visible:
		for button in [_rest_button, _repair_button, _equip_button, _use_button, _trade_action]:
			if button.visible and button.disabled and button.get_global_rect().has_point(event.position):
				_service_touch_button = button
				_rest_touch_index = event.index
				_rest_touch_started = Time.get_ticks_msec()
				if button == _equip_button or button == _use_button or button == _trade_action:
					_show_rest_reason()
				get_viewport().set_input_as_handled()
				return true
		return false
	elif event is InputEventScreenTouch and event.index == _rest_touch_index:
		_rest_touch_index = -1
		_service_touch_button = null
	elif event is InputEventScreenDrag and event.index == _rest_touch_index:
		if not is_instance_valid(_service_touch_button) or not _service_touch_button.get_global_rect().has_point(event.position):
			_rest_touch_index = -1
			_service_touch_button = null
	else:
		return false
	get_viewport().set_input_as_handled()
	return true


func _show_rest_reason() -> void:
	_rest_touch_started = -1
	if _item_tooltip.visible and is_instance_valid(_service_touch_button) and _service_touch_button.visible and _service_touch_button.disabled:
		_use_feedback.text = _service_touch_button.tooltip_text
		_queue_tooltip_layout()


func _inspect_offer(section: String, offer_id: String) -> void:
	if not _shop_mode or _session == null or _shop_shelf.section != section or section == "upgrades":
		return
	_selected_member = _shop_filter_member
	_session.inventory_member = _selected_member
	_refresh_sale_quotes()
	_shop_state_signature = _shop_signature()
	var quote := ShopTradeService.buy_quote(_session, section, offer_id)
	if quote.is_empty():
		return
	var item := ItemCatalog.get_item(quote.item_id)
	if item == null:
		return
	_reset_selection()
	_clear_item_info()
	var instance := ItemInstance.from_dict(quote.instance) if not quote.instance.is_empty() else null
	_item_icon.texture = item.icon
	_item_name.text = ItemMagicCatalog.display_name(item, instance)
	_item_name.add_theme_color_override("font_color", ItemMagicCatalog.display_color(instance))
	_item_description.text = item.get_description(instance, true)
	_item_properties.text = "В наличии: %d" % quote.remaining
	var quality := TradeItemCard.quality_description(instance)
	if not quality.is_empty():
		_item_properties.text += "\n" + quality
	_set_trade_action(quote, "Выкупить" if section == "buyback" else "Купить")
	if not quote.available:
		_item_properties.text += "\n" + quote.reason
	_item_properties.show()
	if item.category == ItemDefinition.Category.EQUIPMENT and _selected_member != null:
		var slots := EquipmentSlotRules.matching_slots(item)
		if not slots.is_empty():
			var differences := DescriptionTemplate.comparison_details(CharacterStats.hero_values(_selected_member), CharacterStats.preview_equipment(_selected_member, slots[0], item, instance))
			if not differences.is_empty():
				_item_comparison.text = "После замены (%s):\n%s" % [EquipmentSlotRules.LABELS[slots[0]], "\n".join(differences)]
				_item_comparison.show()
				_comparison_separator.show()
	_shop_shelf.select_offer(offer_id)
	_shop_offer_source = _shop_shelf._tiles.get(offer_id) as Control
	for slot in _bag_slots:
		slot.set_selected(false)
	for tile: InventoryGridSlot in _shop_equipped_tiles.values():
		tile.set_selected(false)
	_detail_scroll.scroll_vertical = 0
	_show_item_tooltip()


func _buy_offer(section: String, offer_id: String, target_index: int = -1, displayed_quote: Dictionary = {}) -> void:
	if not _shop_mode or _session == null or _shop_shelf.section == "upgrades" or _shop_sale_confirmation.visible:
		return
	var quote := displayed_quote
	if quote.is_empty():
		var tile := _shop_shelf._tiles.get(offer_id) as ShopOfferTile
		if tile == null or tile.section != section:
			return
		quote = tile.quote
	if not quote.get("available", false):
		return
	if quote != ShopTradeService.buy_quote(_session, section, offer_id):
		_hide_item_tooltip()
		_refresh_contents()
		return
	if ShopTradeService.buy(_session, quote, target_index):
		_shop_shelf.select_offer("")
		_hide_item_tooltip()
		_reset_selection()
		_refresh_contents()
		_play_shop_feedback(true)


func _sell_item(kind: String, slot: Variant, displayed_quote: Dictionary = {}) -> void:
	if not _shop_mode or _session == null or _shop_shelf.section == "upgrades" or _shop_sale_confirmation.visible:
		return
	if kind == "owned_equipment" or kind == "equipment":
		_request_equipped_sale(str(slot) if kind == "owned_equipment" else _session.equipment_instance_id(str(slot)), displayed_quote)
		return
	var quote: Dictionary = displayed_quote if not displayed_quote.is_empty() else _shop_sale_quotes.get("%s:%s" % [kind, slot], {})
	if not quote.get("available", false):
		return
	if quote != ShopTradeService.sell_quote(_session, kind, slot):
		_hide_item_tooltip()
		_refresh_contents()
		return
	if ShopTradeService.sell(_session, quote):
		_hide_item_tooltip()
		_reset_selection()
		_refresh_contents()
		_play_shop_feedback(false)


func _shop_touch(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			if _touch_index >= 0 or _dismiss_tooltip_outside(event.position):
				return
			_touch_source = _source_at(event.position)
			if _touch_source.is_empty():
				return
			_touch_index = event.index
			_touch_origin = event.position
			_touch_started_at = Time.get_ticks_msec()
			_touch_dragging = false
			_shop_touch_scrolled = false
			_shop_touch_scroll = _shop_shelf._scroll if _touch_source.kind in ["stock", "buyback", "upgrade_offer"] else _shop_scroll
			_shop_drag_last_y = event.position.y
		elif event.index == _touch_index:
			if not event.canceled and not _shop_touch_scrolled:
				if _touch_dragging:
					var page := 1 - _shop_page
					var page_button := _shop_owned_page if page == 0 else _shop_vendor_page
					if _shop_narrow and page_button.get_global_rect().has_point(event.position):
						_drop_on_page(Vector2.ZERO, _touch_source, page)
					else:
						var target := _target_at(event.position)
						if not target.is_empty() and _can_transfer(_touch_source.kind, _touch_source.slot, target.kind, target.slot):
							_transfer_item(_touch_source.kind, _touch_source.slot, target.kind, target.slot)
				elif event.position.distance_to(_touch_origin) < 16.0:
					var source := _touch_source.duplicate()
					if source.kind in ["stock", "buyback"]:
						_inspect_offer(source.kind, source.slot)
					elif source.kind == "bag":
						_on_bag_slot_activated(source.slot)
					elif source.kind == "owned_equipment":
						_inspect_owned_equipment(source.slot)
					elif source.kind in ["upgrade_offer", "upgrade_owned"]:
						if is_instance_valid(source.slot):
							_inspect_upgrade(source.slot)
					else:
						_select_equipped(source.slot)
			_cancel_touch_drag()
		else:
			return
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag and event.index == _touch_index:
		var elapsed := Time.get_ticks_msec() - _touch_started_at
		if not _touch_dragging and event.position.distance_to(_touch_origin) > 16.0:
			var unavailable: bool = _touch_source.kind in ["stock", "buyback"] and not ShopTradeService.buy_quote(_session, _touch_source.kind, _touch_source.slot).get("available", false)
			if _shop_touch_scrolled or elapsed < 180 or unavailable or _touch_source.kind in ["upgrade_offer", "upgrade_owned"]:
				_shop_touch_scrolled = true
				var scroll_delta := roundi(_shop_drag_last_y - event.position.y)
				if _shop_touch_scroll != null:
					_shop_touch_scroll.scroll_vertical += scroll_delta
				_shop_drag_last_y = event.position.y
				get_viewport().set_input_as_handled()
				return
		if not _touch_dragging and not _shop_touch_scrolled and event.position.distance_to(_touch_origin) > 16.0 and elapsed >= 180:
			var item_id := ""
			if _touch_source.kind in ["stock", "buyback"]:
				var quote := ShopTradeService.buy_quote(_session, _touch_source.kind, _touch_source.slot)
				if not quote.get("available", false):
					return
				item_id = quote.item_id
			elif _touch_source.kind == "bag":
				item_id = _entries[int(_touch_source.slot)]
			elif _touch_source.kind == "owned_equipment":
				var instance := _session.item_instance(str(_touch_source.slot))
				if instance == null:
					return
				item_id = instance.item_id
			else:
				item_id = _session.equipment_item_id(_touch_source.slot)
			_touch_dragging = true
			_hide_item_tooltip()
			_touch_preview = TextureRect.new()
			_touch_preview.texture = ItemCatalog.get_item(item_id).icon
			_touch_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_touch_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			_touch_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			_touch_preview.size = Vector2(48, 48)
			add_child(_touch_preview)
		if _touch_dragging and _touch_preview != null:
			_touch_preview.global_position = event.position + Vector2(22, -58)
			_update_touch_target(_target_at(event.position))
		get_viewport().set_input_as_handled()
