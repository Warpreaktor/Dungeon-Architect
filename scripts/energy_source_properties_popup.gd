class_name EnergySourcePropertiesPopup
extends MobileKeyboardPopup

signal configuration_changed(entity_id: String, settings: Dictionary)

var _entity_id: String
@onready var preferred_size: Vector2i = size
@onready var _profile: OptionButton = %Profile
@onready var _amount: SpinBox = %EnergyAmount
@onready var _uses: SpinBox = %Uses
@onready var _recipient: OptionButton = %Recipient
@onready var _depleted: CheckBox = %InitiallyDepleted
@onready var _scroll: ScrollContainer = %Scroll


func _ready() -> void:
	for id in EnergySourceCatalog.list_ids():
		var profile := EnergySourceCatalog.definition(id)
		if profile == null:
			continue
		_profile.add_item(profile.display_name)
		_profile.set_item_metadata(_profile.item_count - 1, id)
	for id in EnergySourceCatalog.RECIPIENTS:
		_recipient.add_item(EnergySourceCatalog.RECIPIENTS[id])
		_recipient.set_item_metadata(_recipient.item_count - 1, id)
	_amount.max_value = EnergySourceCatalog.MAX_VALUE
	_uses.max_value = EnergySourceCatalog.MAX_VALUE
	_profile.item_selected.connect(_on_profile_selected)
	%CancelButton.pressed.connect(hide)
	%SaveButton.pressed.connect(_save)


func configure(entity: Dictionary) -> void:
	_entity_id = str(entity["id"])
	var values := EnergySourceCatalog.settings(entity["properties"])
	_select_metadata(_profile, values["profile_id"])
	_show_values(values)
	_scroll.scroll_vertical = 0


func _select_metadata(option: OptionButton, value: String) -> void:
	for index in option.item_count:
		if option.get_item_metadata(index) == value:
			option.select(index)
			return


func _show_values(values: Dictionary) -> void:
	_amount.value = values["energy_amount"]
	_uses.value = values["uses"]
	_select_metadata(_recipient, values["recipient"])
	_depleted.button_pressed = values["initially_depleted"]


func _on_profile_selected(index: int) -> void:
	_show_values(EnergySourceCatalog.settings({"profile_id": _profile.get_item_metadata(index)}))


func _save() -> void:
	_amount.apply()
	_uses.apply()
	configuration_changed.emit(_entity_id, {
		"profile_id": _profile.get_selected_metadata(),
		"energy_amount": int(_amount.value),
		"uses": int(_uses.value),
		"recipient": _recipient.get_selected_metadata(),
		"initially_depleted": _depleted.button_pressed
	})
	if OS.has_feature("mobile"):
		close_soft_keyboard(_amount.get_line_edit())
		close_soft_keyboard(_uses.get_line_edit())
	hide()
