class_name EquipmentMannequin
extends Control

signal slot_selected(slot_id: String)
signal personal_armament_selected
signal prepared_potion_selected(index: int)
signal prepared_potion_double_selected(index: int)
signal item_transferred(from_kind: String, from_slot: Variant, to_kind: String, to_slot: Variant)

const POSITIONS: Dictionary = {
	"head": Vector2(0.5, 0.24), "neck": Vector2(0.76, 0.31),
	"body": Vector2(0.5, 0.49),
	"ring_left": Vector2(0.20, 0.64),
	"ring_right": Vector2(0.80, 0.64), "belt": Vector2(0.5, 0.67),
	"gloves": Vector2(0.31, 0.84), "boots": Vector2(0.69, 0.84)
}

var slots: Dictionary = {}
var potion_slots: Array[InventoryGridSlot] = []
@export var prepared_potions_enabled := false
@onready var _prepared_potions: VBoxContainer = %PreparedPotions
@onready var _potion_slots: HFlowContainer = %PotionSlots
@onready var _prepared_potion_cell_size: float = (_potion_slots.get_child(0) as Control).custom_minimum_size.x
@onready var armament_control: PersonalArmamentControl = %PersonalArmament
var armament_interactive := true
@onready var _body: Control = %Body
@onready var _portrait: TextureRect = %Portrait
@onready var _magical_damage: HBoxContainer = %MagicalDamage
@onready var _magical_damage_value: Label = %MagicalDamageValue
@onready var _stat_values: Dictionary = {
	"strength": %StrengthValue,
	"agility": %AgilityValue,
	"energy": %EnergyValue,
	"damage": %DamageValue,
	"health": %HealthValue,
	"defense": %DefenseValue,
	"experience": %ExperienceValue
}
@onready var _capacity_values: Dictionary = {
	"vision_radius": %VisionValue,
	"action_slot_capacity": %ActionSlotsValue,
	"potion_slot_capacity": %PotionCapacityValue
}
var _selected_slot: String = ""


func _ready() -> void:
	_portrait.texture = null
	_update_stats(null)
	_prepared_potions.hide()
	for slot: InventoryGridSlot in _potion_slots.get_children():
		_register_potion_slot(slot)
	for slot_id in EquipmentSlotRules.SLOT_IDS:
		var slot := EquipmentSlotControl.new()
		_body.add_child(slot)
		slot.selected.connect(func(id: String) -> void: slot_selected.emit(id))
		slot.transferred.connect(func(kind: String, origin: Variant, dest_kind: String, dest: Variant) -> void: item_transferred.emit(kind, origin, dest_kind, dest))
		slots[slot_id] = slot
	armament_control.pressed.connect(func() -> void: personal_armament_selected.emit())
	_body.resized.connect(_layout_slots)
	_layout_slots()


func show_hero(session: GameSession) -> void:
	var member: HeroState = session._inventory_equipment_member() if session != null else null
	var portrait: Texture2D = member.definition.portrait if member != null else null
	if _portrait.texture != portrait:
		_portrait.texture = portrait
	_update_stats(member)
	_show_prepared_potions(session, member)
	for slot_id in slots:
		var slot: EquipmentSlotControl = slots[slot_id]
		slot.configure(str(slot_id), session)
	armament_control.configure(member.personal_armament if member != null else null)
	if not armament_interactive:
		armament_control.disabled = true
	armament_control.mouse_filter = Control.MOUSE_FILTER_STOP if armament_interactive else Control.MOUSE_FILTER_IGNORE


func clear_session() -> void:
	_show_prepared_potions(null, null)
	_portrait.texture = null
	_update_stats(null)
	for slot in slots.values():
		slot.session = null
	armament_control.configure(null)
	armament_control.set_selected(false)


func _register_potion_slot(slot: InventoryGridSlot) -> void:
	potion_slots.append(slot)
	slot.activated.connect(func(index: int) -> void: prepared_potion_selected.emit(index))
	slot.double_activated.connect(func(index: int) -> void: prepared_potion_double_selected.emit(index))
	slot.transferred.connect(func(kind: String, origin: Variant, dest_kind: String, dest: Variant) -> void: item_transferred.emit(kind, origin, dest_kind, dest))


func _show_prepared_potions(session: GameSession, member: HeroState) -> void:
	var capacity := member.potion_slot_capacity() if member != null and prepared_potions_enabled else 0
	var count := maxi(capacity, member.prepared_potions.size()) if member != null and prepared_potions_enabled else 0
	_prepared_potions.visible = count > 0
	while potion_slots.size() < count:
		var slot := preload("res://scenes/ui/inventory/components/inventory_grid_slot.tscn").instantiate() as InventoryGridSlot
		_potion_slots.add_child(slot)
		_register_potion_slot(slot)
	for index in range(potion_slots.size()):
		var slot := potion_slots[index]
		slot.visible = index < count
		if index < count:
			slot.configure_prepared(index, ItemCatalog.get_item(member.prepared_potion_id(index)), index >= capacity, false, _prepared_potion_cell_size, session)
		else:
			slot.session = null
			slot.cancel_gesture()


func set_selected_potion(index: int) -> void:
	for slot in potion_slots:
		slot.set_selected(slot.visible and slot.slot_index == index)


func set_selected_slot(slot_id: String) -> void:
	if _selected_slot == slot_id:
		return
	if slots.has(_selected_slot):
		slots[_selected_slot].set_selected(false)
	_selected_slot = slot_id
	if slots.has(_selected_slot):
		slots[_selected_slot].set_selected(true)


func _layout_slots() -> void:
	if _body == null or armament_control == null:
		return
	var body_size := _body.size
	var side := minf(58.0, minf(body_size.x / 4.9, body_size.y / 5.8))
	var armament_position := Vector2(armament_control.anchor_left, armament_control.anchor_top)
	var centers := POSITIONS.values() + [armament_position]
	for first in range(centers.size()):
		for second in range(first + 1, centers.size()):
			var distance: Vector2 = (centers[first] - centers[second]) * body_size
			side = minf(side, maxf(absf(distance.x), absf(distance.y)) - 2.0)
	side = maxf(1.0, floorf(side))
	for slot_id in slots:
		var slot: EquipmentSlotControl = slots[slot_id]
		var center: Vector2 = POSITIONS.get(slot_id, Vector2(0.5, 0.5))
		slot.set_slot_size(side)
		var local_center := Vector2(center.x * body_size.x, center.y * body_size.y)
		slot.position = Vector2(local_center.x - side * 0.5, local_center.y - side * 0.5)
	armament_control.set_control_size(side)
	armament_control.position = armament_position * body_size - Vector2.ONE * side * 0.5


func _update_stats(member: HeroState) -> void:
	if _stat_values.is_empty():
		return
	if member == null:
		_magical_damage.hide()
		for label in _stat_values.values():
			(label as Label).text = "-"
		_update_capacity_values({})
		return
	var values: Dictionary = CharacterStats.hero_values(member)
	_update_capacity_values(values)
	var damage := CharacterStats.attack_range(values)
	var magical := CharacterStats.attack_range(values, "magical_attack")
	_magical_damage.visible = magical.maximum > 0 or (member.personal_armament != null and member.personal_armament.has_magical_upgrades())
	_magical_damage_value.text = "Маг. " + DescriptionTemplate.damage_range(magical)
	(_stat_values["strength"] as Label).text = str(int(values.get("strength", 0)))
	(_stat_values["agility"] as Label).text = str(int(values.get("agility", 0)))
	(_stat_values["energy"] as Label).text = DescriptionTemplate.resource_amount(member.energy, int(values["max_energy"]))
	(_stat_values["damage"] as Label).text = DescriptionTemplate.damage_range(damage)
	(_stat_values["health"] as Label).text = "%d/%d" % [member.health, member.effective_max_health()]
	(_stat_values["defense"] as Label).text = str(int(values.get("defense", 0)))
	(_stat_values["experience"] as Label).text = str(member.experience)
	var damage_lines := PackedStringArray()
	for key in CharacterStats.DAMAGE_FIELDS:
		damage_lines.append("%s: %s" % [CharacterStats.COMPARISON_LABELS[key], DescriptionTemplate.damage_range(CharacterStats.attack_range(values, key))])
	var damage_hint := "\n".join(damage_lines)
	(_stat_values["damage"] as Label).tooltip_text = damage_hint
	_magical_damage_value.tooltip_text = damage_hint


func _update_capacity_values(values: Dictionary) -> void:
	for key in _capacity_values:
		var label: Label = _capacity_values[key]
		label.text = "%s: %s" % [CharacterStats.COMPARISON_LABELS[key], DescriptionTemplate.number(values[key]) if values.has(key) else "-"]
