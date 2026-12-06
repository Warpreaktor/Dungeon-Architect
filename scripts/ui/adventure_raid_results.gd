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
@onready var _history_heading: Label = %HistoryHeading
@onready var _history_text: RichTextLabel = %HistoryText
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
	_history_heading.hide()
	_history_text.hide()
	_awards_heading.text = "Герои похода"
	_continue.show()
	_leave.text = "Сохранить и выйти"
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


func present_expedition(record: Dictionary, exit_text: String = "В меню") -> void:
	_clear(_metrics)
	_clear(_awards_grid)
	_heading.text = "Экспедиция завершена · Отряд погиб"
	_map_name.text = str(record.get("expedition_name", ""))
	var statistics: Dictionary = record.get("statistics", {})
	var profile := AdventureProfile.default_profile()
	var difficulty := profile.difficulty_settings.profile(str(record.get("difficulty_id", ""))) if profile != null else null
	_metric("Сложность", difficulty.display_name if difficulty != null else "Не определена")
	for date_field in [["started_at", "Начало экспедиции"], ["ended_at", "Завершение экспедиции"]]:
		var stamp: Variant = record.get(date_field[0])
		if AdventureRaidStatistics._counter(stamp) and stamp > 0:
			_metric(date_field[1], Time.get_date_string_from_unix_time(int(stamp)))
	_metric("Пройдено лабиринтов", str(int(record.get("completed_count", 0))))
	_metric("Суммарная площадь пройденных лабиринтов", str(int(statistics.get("completed_area", 0))))
	var tier := str(statistics.get("highest_tier_id", ""))
	_metric("Достигнутый глобальный тир", _tier_name(tier, profile))
	var largest: Variant = statistics.get("largest_map", {})
	var largest_text := "Нет завершённых лабиринтов" if int(record.get("completed_count", 0)) == 0 else "Нет данных"
	if largest is Dictionary and largest.has("width") and largest.has("height"):
		largest_text = "%s · %d × %d" % [largest.get("name", largest.get("map_id", "")), int(largest.width), int(largest.height)]
	_metric("Крупнейший пройденный лабиринт", largest_text)
	for entry in [
		["monsters_defeated", "Побеждено противников"], ["bosses_defeated", "Побеждено боссов"],
		["explored_cells", "Исследовано клеток"], ["steps", "Ходов сделано"],
		["gold_found", "Добыто золота"], ["peak_gold", "Максимум золота в кошельке"],
		["gold_from_sales", "Золото от продаж"], ["repair_spent", "Потрачено на ремонт"],
		["unique_found", "Найдено уникальных предметов"], ["heroes_lost", "Погибло героев"],
		["traps_disarmed", "Обезврежено ловушек"], ["traps_triggered", "Сработало ловушек"],
		["fully_explored_maps", "Полностью исследовано лабиринтов"],
		["damage_dealt", "Нанесено урона"], ["damage_taken", "Получено урона"],
		["block_absorbed", "Поглощено блоком"], ["dodges", "Уклонений"],
		["misses", "Промахов"], ["potions_used", "Использовано зелий"]]:
		if AdventureRaidStatistics._counter(statistics.get(entry[0])):
			_metric(entry[1], str(int(statistics[entry[0]])))
	_partial.visible = bool(statistics.get("partial", true))
	_partial.text = "Статистика экспедиции неполная."
	_awards_heading.text = "Достижения экспедиции"
	_awards_heading.show()
	var earned: Variant = statistics.get("achievement_ids", [])
	var shown := {}
	if earned is Array:
		for id in earned:
			if not id is String or shown.has(id):
				continue
			shown[id] = true
			var definition := AdventureExpeditionStatistics.AWARDS.definition(id)
			var card := _card(_awards_grid)
			if definition != null and definition.icon != null:
				var icon := TextureRect.new()
				icon.texture = definition.icon
				icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				icon.custom_minimum_size = Vector2(48, 48)
				card.add_child(icon)
			card.add_child(_label(definition.title if definition != null else id, 20, GOLD))
			if definition != null:
				card.add_child(_label(definition.description(), 15, MUTED))
	if shown.is_empty():
		_awards_grid.add_child(_label("Нет полученных достижений", 17, MUTED))
	_history_heading.show()
	_history_text.show()
	var lines := PackedStringArray()
	for detail in ExpeditionState.history_details(record.get("history", [])):
		var fields := PackedStringArray(["%d. %s" % [int(detail.raid_number), detail.get("map_name", detail.map_id)]])
		if detail.has("area"):
			fields.append("%d × %d" % [detail.width, detail.height])
		if detail.has("architecture_id"):
			fields.append(AdventureOfferSelection._architecture_name(detail.architecture_id))
		if detail.has("theme_id"):
			fields.append(AdventureOfferSelection._theme_name(detail.theme_id))
		if detail.has("tier_id"):
			fields.append("Тир %s" % _tier_name(str(detail.tier_id), profile))
		lines.append(" · ".join(fields))
	_history_text.text = "\n".join(lines) if not lines.is_empty() else "Нет завершённых лабиринтов"
	_continue.hide()
	_leave.text = exit_text
	show_error("")
	show()
	_scroll.scroll_vertical = 0
	_update_layout()
	_leave.grab_focus()


static func _tier_name(id: String, profile: AdventureProfile) -> String:
	if id.is_empty():
		return "Неизвестен"
	if profile != null:
		for index in range(profile.progression_profile.tiers.size()):
			if profile.progression_profile.tiers[index].tier_id == id:
				return str(index + 1)
	return id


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
