class_name ShopUpgradeTile
extends Button

var member: HeroState
var upgrade: PersonalArmamentUpgradeDefinition
var quote: Dictionary = {}
var owned := false
var selectable := false

@onready var _content: MarginContainer = $Margins
@onready var _minimum_card_size: Vector2 = custom_minimum_size
@onready var _icon: TextureRect = %ArmamentIcon
@onready var _name: Label = %UpgradeName
@onready var _hero: Label = %HeroName
@onready var _stage: Label = %UpgradeStage
@onready var _damage: Label = %DamagePreview
@onready var _price_row: HBoxContainer = %PriceRow
@onready var _price: Label = %UpgradePrice
@onready var _status: Label = %UpgradeStatus


func configure(hero: HeroState, definition: PersonalArmamentUpgradeDefinition, current_quote: Dictionary, acquired: bool, can_select: bool) -> void:
	member = hero
	upgrade = definition
	quote = current_quote.duplicate(true)
	owned = acquired
	selectable = can_select
	if is_node_ready():
		_refresh()


func _ready() -> void:
	_content.minimum_size_changed.connect(_fit_content)
	if member != null:
		_refresh()


func _refresh() -> void:
	var level := int(member.personal_armament.upgrade_levels.get(upgrade.upgrade_id, 0))
	var next_level := int(quote.get("next_level", level)) if not owned else level
	_icon.texture = member.personal_armament.definition.icon
	_name.text = upgrade.display_name
	_hero.text = member.definition.display_name
	_stage.text = DescriptionTemplate.upgrade_stage(level, upgrade.level_limit(), next_level)
	_damage.text = "\n".join(DescriptionTemplate.armament_upgrade_damage(member, upgrade, next_level))
	_damage.visible = not _damage.text.is_empty()
	_price_row.visible = not owned
	_price.text = str(int(quote.get("price", 0)))
	_status.text = ""
	if owned and level == upgrade.level_limit():
		_status.text = "Максимальная ступень"
	elif not owned:
		if not selectable:
			_status.text = "Герой не выбран"
		elif not quote.get("available", false):
			_status.text = str(quote.get("reason", ""))
	_status.visible = not _status.text.is_empty()
	tooltip_text = "\n".join(PackedStringArray([_name.text, _hero.text, _stage.text, _damage.text, _status.text]))
	accessibility_name = "%s · %s · %s" % [_name.text, _hero.text, _stage.text]
	_fit_content()


func _fit_content() -> void:
	custom_minimum_size = _minimum_card_size.max(_content.get_combined_minimum_size())
