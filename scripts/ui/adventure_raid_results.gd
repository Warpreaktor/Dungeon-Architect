class_name AdventureRaidResults
extends Control

signal continue_requested
signal leave_requested

@export var awards: AdventureRaidAwards
@onready var _heading: Label = %Heading
@onready var _map_name: Label = %MapName
@onready var _metrics: GridContainer = %Metrics
@onready var _awards_heading: Label = %AwardsHeading
@onready var _awards_grid: GridContainer = %Awards
@onready var _partial: Label = %Partial
@onready var _error: Label = %Error
@onready var _scroll: ScrollContainer = %Scroll
@onready var _footer: BoxContainer = %Footer
@onready var _continue: Button = %Continue
@onready var _leave: Button = %Leave

const GOLD := Color(0.96, 0.87, 0.68)
const MUTED := Color(0.76, 0.78, 0.80)


func _ready() -> void:
	_continue.pressed.connect(func() -> void: continue_requested.emit())
	_leave.pressed.connect(func() -> void: leave_requested.emit())
	resized.connect(_update_layout)
	_update_layout()
	hide()


func present(raid_number: int, summary: Dictionary, map_ref: DungeonMap) -> void:
	_clear(_metrics)
	_clear(_awards_grid)
	_heading.text = "Лабиринт пройден · Поход %d" % raid_number
	var valid := AdventureRaidStatistics.valid_summary(summary)
	_map_name.text = str(summary.get("map_name", map_ref.display_name if map_ref != null else ""))
	if valid:
		_metric("Размер лабиринта", "%d × %d" % [summary.width, summary.height])
		_metric("Исследовано клеток", str(int(summary.explored_cells)))
		_metric("Побеждено противников", str(int(summary.monsters_defeated)))
		_metric("Получено золота", str(int(summary.gold_found)))
		_metric("Обезврежено ловушек", str(int(summary.traps_disarmed)))
		_metric("Погибло героев", str(int(summary.heroes_lost)))
		if awards != null:
			for award in awards.evaluate(summary):
				_add_award(award)
	elif ProgressSnapshotCodec._is_integer(summary.get("width")) and ProgressSnapshotCodec._is_integer(summary.get("height")) and int(summary.width) > 0 and int(summary.height) > 0:
		_metric("Размер лабиринта", "%d × %d" % [summary.width, summary.height])
	elif map_ref != null:
		_metric("Размер лабиринта", "%d × %d" % [map_ref.width, map_ref.height])
	_partial.visible = not valid or bool(summary.get("partial", false))
	_partial.text = "Статистика похода неполная." if valid else "Статистика этого похода не сохранилась."
	_awards_heading.visible = _awards_grid.get_child_count() > 0
	show_error("")
	_continue.disabled = false
	show()
	_scroll.scroll_vertical = 0
	_update_layout()
	_continue.grab_focus()


func show_error(message: String) -> void:
	_error.text = message
	_error.visible = not message.is_empty()


func _update_layout() -> void:
	if not is_node_ready():
		return
	_metrics.columns = 3 if size.x >= 850 else (2 if size.x >= 480 else 1)
	_awards_grid.columns = 2 if size.x >= 850 else 1
	_footer.vertical = size.x < 560


func _clear(container: Container) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()


func _label(text_value: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text_value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _card(parent: Container) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.09, 0.13, 0.18, 0.94)
	style.border_color = Color(0.46, 0.36, 0.23)
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	panel.add_theme_stylebox_override("panel", style)
	parent.add_child(panel)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 4)
	panel.add_child(content)
	return content


func _metric(caption: String, value: String) -> void:
	var card := _card(_metrics)
	card.add_child(_label(value, 24, GOLD))
	card.add_child(_label(caption, 15, MUTED))


func _add_award(award: Dictionary) -> void:
	var card := _card(_awards_grid)
	card.add_child(_label(award.title, 20, GOLD))
	card.add_child(_label("%s: %d" % [award.description, award.value], 15, MUTED))
	for winner in award.winners:
		var definition := HeroCatalog.get_hero(winner.hero_id) if HeroCatalog.has(winner.hero_id) else null
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		card.add_child(row)
		if definition != null and definition.portrait != null:
			var portrait := TextureRect.new()
			portrait.texture = definition.portrait
			portrait.custom_minimum_size = Vector2(56, 64)
			portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
			if winner.fallen:
				portrait.modulate = Color(0.60, 0.60, 0.60)
			row.add_child(portrait)
		var name_text: String = definition.display_name if definition != null else winner.hero_id
		if winner.fallen:
			name_text += " (посмертно)"
		row.add_child(_label(name_text, 17, Color.WHITE))
