class_name AdventureRecordBoard
extends Control

signal closed

const PAGE_SIZE := 30

@onready var _filter: OptionButton = %Difficulty
@onready var _rows: VBoxContainer = %Rows
@onready var _scroll: ScrollContainer = %Scroll
@onready var _previous: Button = %Previous
@onready var _next: Button = %Next
@onready var _page_label: Label = %Page
@onready var _back: Button = %Back
@onready var _details: AdventureRaidResults = %Details
@onready var _layout: MarginContainer = %Padding

var _store: ProgressSaveStore
var _records: Array[Dictionary] = []
var _ranked: Array[Dictionary] = []
var _page := 0


func _ready() -> void:
	_filter.item_selected.connect(_select_category)
	_previous.pressed.connect(func() -> void: _page -= 1; _render_page())
	_next.pressed.connect(func() -> void: _page += 1; _render_page())
	_back.pressed.connect(_close)
	_details.leave_requested.connect(_close_details)
	hide()


func present(store: ProgressSaveStore) -> void:
	_store = store
	_records = store.list_adventure_results()
	_filter.clear()
	var profile := AdventureProfile.default_profile()
	if profile != null:
		for difficulty in profile.difficulty_settings.profiles:
			_filter.add_item(difficulty.display_name)
			_filter.set_item_metadata(_filter.item_count - 1, difficulty.difficulty_id)
	if _records.any(func(row: Dictionary) -> bool: return row.difficulty_id.is_empty()):
		_filter.add_item("Архив без определённой сложности")
		_filter.set_item_metadata(_filter.item_count - 1, "")
	_details.hide()
	_layout.show()
	show()
	if _filter.item_count > 0:
		_filter.select(0)
		_select_category(0)
	_filter.grab_focus()


func _select_category(index: int) -> void:
	_ranked = AdventureRecordRanking.category(_records, str(_filter.get_item_metadata(index)))
	_page = 0
	_render_page()


func _render_page() -> void:
	for child in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	var page_count := maxi(1, ceili(float(_ranked.size()) / PAGE_SIZE))
	_page = clampi(_page, 0, page_count - 1)
	for index in range(_page * PAGE_SIZE, mini((_page + 1) * PAGE_SIZE, _ranked.size())):
		var record := _ranked[index]
		var button := Button.new()
		button.custom_minimum_size.y = 56
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var date := Time.get_date_string_from_unix_time(record.ended_at) if record.ended_at > 0 else "Дата неизвестна"
		var place := "%d. " % record.place if record.place > 0 else ""
		button.text = "%s%s\n%s · Лабиринтов: %d" % [place, record.expedition_name, date, int(record.completed_count)]
		button.pressed.connect(_open_record.bind(str(record.expedition_id)))
		_rows.add_child(button)
	if _ranked.is_empty():
		var empty := Label.new()
		empty.text = "Нет завершённых экспедиций"
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_rows.add_child(empty)
	_previous.disabled = _page == 0
	_next.disabled = _page + 1 >= page_count
	_page_label.text = "%d / %d" % [_page + 1, page_count]
	_scroll.scroll_vertical = 0


func _open_record(id: String) -> void:
	var record := _store.load_adventure_result(id)
	if record.is_empty():
		return
	_layout.hide()
	_details.present_expedition(record, "К рекордам")


func _close_details() -> void:
	_details.hide()
	_layout.show()
	_filter.grab_focus()


func _close() -> void:
	_details.hide()
	hide()
	closed.emit()
