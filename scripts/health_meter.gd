class_name HealthMeter
extends HBoxContainer

## Общий индикатор здоровья для исследования и боя.
## Сцена управляет только отображением, значения хранит HeroState/CombatSession.

@onready var _bar: TextureProgressBar = %HealthBar
@onready var _value: Label = %HealthValue

var _value_tween: Tween
var _battle_bar: BattleResourceBar


func set_heart_visible(value: bool) -> void:
	$HeartIcon.visible = value


func set_battle_style(kind: BattleResourceBar.Kind) -> void:
	if _battle_bar == null:
		$HealthColumn/HealthCaption.hide()
		$HealthColumn.add_theme_constant_override("separation", 0)
		_bar.texture_under = null
		_bar.texture_progress = null
		_bar.texture_over = null
		_battle_bar = preload("res://scenes/ui/battle/components/battle_resource_bar.tscn").instantiate() as BattleResourceBar
		_bar.add_child(_battle_bar)
		_battle_bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_bar.value_changed.connect(func(value: float) -> void: _battle_bar.set_fraction(value / maxf(_bar.max_value, 1.0)))
	_battle_bar.configure(kind)
	_battle_bar.set_caption(_value.text)
	_battle_bar.set_fraction(_bar.value / maxf(_bar.max_value, 1.0))


func fit_battle_style(width: float, font_size: int, height_limit: float = BattleResourceBar.MAX_HEIGHT) -> void:
	if _battle_bar != null:
		_battle_bar.fit(width, font_size, height_limit)
		_bar.custom_minimum_size = _battle_bar.custom_minimum_size


func set_battle_energy(actor: BattleParticipant, amount: int) -> void:
	if _battle_bar != null:
		_battle_bar.update_energy(actor, amount)


func set_health(current: int, maximum: int, animated: bool = false) -> void:
	var max_hp: int = maxi(maximum, 1)
	var hp: int = clampi(current, 0, max_hp)
	if _value_tween != null and _value_tween.is_valid():
		_value_tween.kill()
	_bar.max_value = max_hp
	_value.text = "%d / %d" % [hp, max_hp]
	if _battle_bar != null:
		_battle_bar.set_caption(_value.text)
		_battle_bar.set_fraction(_bar.value / maxf(_bar.max_value, 1.0))
	if animated:
		_value_tween = create_tween()
		_value_tween.tween_property(_bar, "value", float(hp), 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	else:
		_bar.value = hp
