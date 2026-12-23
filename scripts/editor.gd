extends Control

signal menu_requested
signal adventure_left(session: GameSession)
signal adventure_raid_finished(session: GameSession)
signal trap_draft_confirmed(source_state: Dictionary, parameters: DungeonTrapParameters, draft: Dictionary, replace_editor: bool)
signal reward_draft_confirmed(source_state: Dictionary, parameters: DungeonTreasureParameters, draft: Dictionary, replace_editor: bool)

signal population_draft_confirmed(source_state: Dictionary, parameters: DungeonPopulationParameters, draft: Dictionary, replace_editor: bool)

## Главное окно самостоятельного приложения-редактора.
## Вся сцена собирается обычными Control-узлами, чтобы её можно было расширять.

const PALETTE_WIDTH := 252.0
const COMPACT_LAYOUT_WIDTH := 1160.0
# Разделяем постоянные команды, настройки запуска и визуальные слои.
const FILE_HOME := 1
const FILE_NEW := 2
const FILE_LOAD := 3
const FILE_IMPORT := 4
const FILE_EXPORT := 5
const GENERATOR_LAYOUT := 6
const GENERATOR_POPULATE := 7
const GENERATOR_FILL := 8
const GENERATOR_TRAPS := 9
const VIEW_REACHABILITY := 1
const VIEW_GRID := 2
const HERO_HUD_SCENE: PackedScene = preload("res://scenes/ui/gameplay/hero_hud.tscn")
const GAME_NOTICE_SCENE: PackedScene = preload("res://scenes/ui/common/game_notice.tscn")
const DOOR_PROPERTIES_SCENE: PackedScene = preload("res://scenes/ui/editor/popups/door_properties_popup.tscn")
const TRAP_PROPERTIES_SCENE: PackedScene = preload("res://scenes/ui/editor/popups/trap_properties_popup.tscn")
const ENERGY_SOURCE_PROPERTIES_SCENE: PackedScene = preload("res://scenes/ui/editor/popups/energy_source_properties_popup.tscn")
const TRIGGER_PROPERTIES_SCENE: PackedScene = preload("res://scenes/ui/editor/popups/trigger_properties_popup.tscn")
const MESSAGE_EDITOR_SCENE: PackedScene = preload("res://scenes/ui/editor/popups/message_editor_popup.tscn")
const GAME_DIALOGUE_SCENE: PackedScene = preload("res://scenes/ui/common/game_dialogue_view.tscn")
const DOOR_CROSSBOW_SOUND: AudioStream = preload("res://assets/audio/traps/door_crossbow.wav")
const GAME_COMMAND_BAR_SCENE: PackedScene = preload("res://scenes/ui/gameplay/game_command_bar.tscn")
const MINI_MAP_SCENE: PackedScene = preload("res://scenes/ui/gameplay/mini_map.tscn")
const EDITOR_SETTINGS_PATH := "user://editor_state.cfg"
const SAVE_FEEDBACK_SECONDS := 1.25
const NAME_AUTOSAVE_DELAY := 0.4
const SAVE_CONFIRMATION_ICON: Texture2D = preload("res://assets/icons/commands/saved.svg")
const COMMAND_ICONS := {
	"new": preload("res://assets/icons/commands/new.png"),
	"save": preload("res://assets/icons/commands/save.png"),
	"load": preload("res://assets/icons/commands/load.png"),
	"export": preload("res://assets/icons/commands/export.png"),
	"import": preload("res://assets/icons/commands/import.png"),
	"center": preload("res://assets/icons/commands/center.png"),
	"test": preload("res://assets/icons/commands/test.png"),
	"editor": preload("res://assets/icons/commands/editor.png"),
	"undo": preload("res://assets/icons/commands/undo.png"),
	"redo": preload("res://assets/icons/commands/redo.png"),
	"file": preload("res://assets/icons/commands/file.png"),
	"layers": preload("res://assets/icons/commands/layers.png"),
	"settings": preload("res://assets/icons/commands/settings.png"),
	"inspector": preload("res://assets/icons/commands/inspector.png"),
	"random": preload("res://assets/icons/commands/random_action.png")
}
const TOOLS := [
	{"id": "hand", "label": "Рука", "hint": "Безопасно перемещать и масштабировать карту одним или двумя пальцами"},
	{"id": "floor", "label": "Пол"},
	{"id": "wall", "label": "Стена"},
	{"id": "door", "label": "Дверь", "hint": "Дверь на клетке пола"},
	{"id": "chest"},
	{"id": "merchant", "label": "Торговец"},
	{"id": "stairs_down", "label": "Спуск", "hint": "Выход из подземелья или переход на следующую карту"},
	{"id": "portal", "label": "Магический портал", "hint": "Переход на связанную карту"},
	{"id": "trigger", "label": "Триггер", "hint": "Невидимое в игре событие"},
	{"id": "message", "label": "Послание", "hint": "Авторский текст при входе в клетку или открытии двери"},
	{"id": "player_spawn", "label": "Старт героя", "hint": "Единственная стартовая позиция"},
	{"id": "erase", "label": "Ластик", "hint": "Удалить верхний объект или стену"}
]
const TOOL_ICONS := {
	"hand": preload("res://assets/icons/commands/hand.png"),
	"floor": preload("res://assets/icons/map_objects/floor.png"),
	"wall": preload("res://assets/icons/map_objects/wall.png"),
	"door": preload("res://assets/icons/map_objects/door.png"),
	"chest": DungeonCanvas.CHEST_TEXTURE,
	"merchant": DungeonCanvas.MERCHANT_TEXTURE,
	"stairs_down": preload("res://assets/icons/map_objects/stairs_down.png"),
	"trigger": preload("res://assets/icons/map_objects/trigger.png"),
	"message": preload("res://assets/icons/map_objects/message.png"),
	"player_spawn": preload("res://assets/icons/map_objects/player_spawn.png"),
	"erase": preload("res://assets/icons/commands/erase.png")
}

var map_data: DungeonMap
var standalone_game: bool = false
var _startup_game_map: DungeonMap
var _startup_party_ids: Array[String] = [HeroCatalog.DEFAULT_HERO_ID]
var _startup_game_session: GameSession
var _startup_campaign: CampaignDefinition
var _progress_save_store: ProgressSaveStore = ProgressSaveStore.new()
var _progress_maps_directory: String = SavedMapLibrary.DIRECTORY
var _editor_maps_directory: String = SavedMapLibrary.DIRECTORY
var _official_source_path: String = ""
var _campaign_library: CampaignLibrary = CampaignLibrary.new()
var _test_party_ids: Array[String] = [HeroCatalog.DEFAULT_HERO_ID]
var _developer_preview: GameSession
var _developer_inventory: DeveloperInventoryDialog
var _editor_header: PanelContainer
var _floating_console: FloatingDebugConsole
var _arsenal_view: BattleArsenalView
var _game_command_bar: GameCommandBar
var _game_system_menu: GameSystemMenu
var _map_screen: MapScreen
var _mini_map: PanelContainer
var _mini_overview: MapOverview
var _minimap_enabled: bool = true
var game_session: GameSession
var is_dirty: bool = false
var selected_tool: String = "hand"
var is_play_mode: bool = false
var _trap_playback_active: bool = false
var _editor_camera_offset := Vector2.ZERO
var _editor_camera_zoom: float = 1.0
const HISTORY_LIMIT := 40
var _undo_stack: Array[Dictionary] = []
var _redo_stack: Array[Dictionary] = []
var _undo_button: Button
var _save_button: Button
var _save_feedback_timer: Timer
var _name_autosave_timer: Timer
var _brand_label: Label
var _file_menu: MenuButton
var _generator_menu: MenuButton
var _toolbar_space: Control
var _settings_menu: Button
var _layers_menu: MenuButton
var _issues_toggle: Button
var _settings_dialog: AcceptDialog
var _settings_tabs: TabContainer
var _console_check: CheckBox
var _developer_check: CheckBox
var _party_rules_panel: EditorPartyRulesPanel
var _trap_settings_panel: EditorTrapPanel
var _treasure_settings_panel: EditorTreasurePanel
var _population_settings_panel: EditorPopulationPanel
var _population_settings_source: DungeonMap
var _map_properties_scroll: ScrollContainer
var _map_properties: VBoxContainer
var _test_hero_panel: EditorTestHeroPanel
var _issues_dialog: PopupPanel
var _palette_toggle: Button
var _palette_panel: PanelContainer
var _fit_button: Button
var _compact_layout: bool = false
var _show_palette: bool = true
var _reachability_enabled: bool = false
var _reachability_refresh_timer: Timer
var _issues_list: VBoxContainer
var _issues_container: VBoxContainer
var _current_issue_count: int = 0
var _redo_button: Button

var _canvas_host: Control
var _canvas: DungeonCanvas
var _battle_view: BattleView
var _victory_view: VictoryView
var _combat_active: bool = false
var _combat_camera_tween: Tween
var _pre_combat_zoom: float = 1.0
var _name_input: LineEdit
var _last_log_message: String = ""
var _stats_label: Label
var _palette_buttons: Dictionary = {}
var _sliding_plates_menu: PopupMenu
var _terrain_style_menus: Dictionary = {}
var _touch_info: TouchInfoOverlay
var _chest_popup: ChestContentsPopup
var _monster_loot_popup: ChestContentsPopup
var _door_popup: DoorPropertiesPopup
var _trap_popup: TrapPropertiesPopup
var _trigger_popup: TriggerPropertiesPopup
var _energy_source_popup: EnergySourcePropertiesPopup
var _message_popup: MessageEditorPopup
var _game_dialogue: GameDialogueView
var _pending_game_messages: Array[Dictionary] = []
var _active_game_message: Dictionary = {}
var _editor_controls: Array[Control] = []
var _play_button: Button
var _load_paths: Array[String] = []
var _load_list: ItemList
var _library_actions: HBoxContainer
var _campaign_link_actions: HBoxContainer
var _campaign_add_mode: bool = false
var _campaign_link_label: Label
var _stairs_reward_button: Button
var _unlink_stairs_button: Button
var _linking_exit_id: String = ""
var _campaign_creation_dialog: GameConfirmationDialog
var _campaign_name_input: LineEdit
var _campaign_tab: ScrollContainer
var _campaign_manager: VBoxContainer
var _campaign_empty: VBoxContainer
var _campaign_status: Label
var _campaign_assemble: Button
var _campaign_diagnostics_dialog: AcceptDialog
var _campaign_diagnostics_text: TextEdit
var _campaign_list: ItemList
var _campaign_title_input: LineEdit
var _campaign_start_choice: OptionButton
var _campaign_available_choice: OptionButton
var _campaign_current_id: String = ""
var _campaign_member_paths: Array[String] = []
var _campaign_available_ids: Array[String] = []
var _campaign_remove_confirm: GameConfirmationDialog
var _campaign_delete_confirm: GameConfirmationDialog
var _campaign_pending_remove: String = ""
var _legacy_campaign_dialog: GameConfirmationDialog
var _legacy_campaign_name: LineEdit
var _legacy_campaign_destination: OptionButton
var _legacy_campaign_members: ItemList
var _legacy_campaign_start: OptionButton
var _legacy_campaign_ids: Array[String] = []
var _legacy_campaign_existing_ids: Array[String] = []
var _pending_campaign_destination_path: String = ""
var _pending_next_map: DungeonMap

var _preview_textures: Array[Texture2D] = []
var _rename_dialog: GameConfirmationDialog
var _rename_input: LineEdit
var _delete_dialog: GameConfirmationDialog
var _delete_path: String = ""
var _unsaved_dialog: GameConfirmationDialog
var _pending_action: Callable
var _log_console: RichTextLabel
var _log_open: bool = false
var _logged_generation_floors: Dictionary = {}
const PREVIEW_WIDTH := 176
const PREVIEW_HEIGHT := 116
var _new_dialog: GameConfirmationDialog
var _generation_popup: DungeonGenerationPopup
var _trap_generation_popup: DungeonTrapPopup
var _trap_source_map: DungeonMap
var _trap_source_shifted := false
var _reward_popup: DungeonRewardPopup
var _reward_source_map: DungeonMap
var _reward_source_shifted := false
var _population_popup: DungeonPopulationPopup
var _population_source_map: DungeonMap
var _size_preset: OptionButton
var _width_input: SpinBox
var _height_input: SpinBox
var _dpad: Control
var _held_dpad_direction := Vector2i.ZERO
var _held_move_keys: Array[int] = []
var _blocked_hold_direction := Vector2i.ZERO
var _hero_hud: HeroHUD
var _inventory_view: InventoryView
var _ground_loot_view: GroundLootView
var _game_notice: GameNotice
var _load_dialog: GameConfirmationDialog
var _export_dialog: FileDialog
var _import_dialog: FileDialog


## Вызывается главным меню до добавления сцены в дерево.
func configure_for_game(data: DungeonMap, hero_ids: Array[String], campaign: CampaignDefinition = null) -> void:
	standalone_game = true
	_startup_game_map = data
	_startup_party_ids = hero_ids.duplicate()
	_startup_campaign = campaign


func configure_for_resume(session: GameSession) -> bool:
	if session == null or not session.can_open_game_screen() or is_node_ready() or _startup_game_session != null:
		return false
	standalone_game = true
	_startup_game_map = session.map_data
	_startup_game_session = session
	return true


func _log_editor_perf(stage: String, started: int) -> void:
	_log_editor_duration(stage, Time.get_ticks_usec() - started)


func _log_editor_duration(stage: String, elapsed_usec: int) -> void:
	if OS.is_debug_build():
		print("[EditorPerf] %s: %.2f ms" % [stage, float(elapsed_usec) / 1000.0])


func _editor_perf_checkpoint(stage: String, started: int) -> int:
	_log_editor_perf(stage, started)
	return Time.get_ticks_usec()


func _ready() -> void:
	var started := Time.get_ticks_usec()
	var phase := started
	_reachability_refresh_timer = Timer.new()
	_reachability_refresh_timer.one_shot = true
	_reachability_refresh_timer.wait_time = 0.15
	_reachability_refresh_timer.timeout.connect(_refresh_reachability)
	add_child(_reachability_refresh_timer)
	_load_test_party_selection()
	_touch_info = TouchInfoOverlay.new()
	add_child(_touch_info)
	_log_editor_perf("initial setup", phase)
	phase = Time.get_ticks_usec()
	_build_interface()
	_log_editor_perf("build interface", phase)
	phase = Time.get_ticks_usec()
	_create_dialogs()
	_log_editor_perf("create dialogs", phase)
	phase = Time.get_ticks_usec()
	get_viewport().size_changed.connect(_on_editor_viewport_resized)
	_on_editor_viewport_resized()
	if standalone_game:
		_set_map(_startup_game_map)
		_start_play_mode()
	elif not _restore_last_map():
		_set_map(DungeonMap.create_blank())
		_set_status("Создана новая карта.")
	_log_editor_perf("restore map and layout", phase)
	_log_editor_perf("editor ready total", started)


func _build_interface() -> void:
	var phase := Time.get_ticks_usec()
	var root_column := VBoxContainer.new()
	root_column.name = "EditorLayout"
	root_column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_column.add_theme_constant_override("separation", 0)
	add_child(root_column)

	var header := _panel(Color("#1c2935"))
	header.name = "EditorHeader"
	_editor_header = header
	root_column.add_child(header)
	var toolbar := HFlowContainer.new()
	toolbar.name = "EditorToolbar"
	toolbar.add_theme_constant_override("h_separation", 6)
	toolbar.add_theme_constant_override("v_separation", 4)
	header.add_child(toolbar)
	# У логотипа собственная минимальная ширина: обычный Label переносил даже "DA" по буквам.
	_brand_label = _label("DUNGEON /\nARCHITECT", 19, Color("#e8c58a"))
	_brand_label.name = "EditorBrand"
	_brand_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_brand_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_brand_label.custom_minimum_size = Vector2(174, 52)
	_brand_label.tooltip_text = "DUNGEON / ARCHITECT"
	toolbar.add_child(_brand_label)

	_file_menu = MenuButton.new()
	_file_menu.name = "FileMenu"
	_file_menu.text = "Файл"
	_file_menu.icon = COMMAND_ICONS["file"]
	_file_menu.custom_minimum_size.y = 44
	_file_menu.tooltip_text = "Карты и главное меню"
	var file_popup := _file_menu.get_popup()
	file_popup.add_icon_item(COMMAND_ICONS["new"], "Новая карта", FILE_NEW)
	file_popup.add_icon_item(COMMAND_ICONS["load"], "Загрузить из библиотеки", FILE_LOAD)
	file_popup.add_separator()
	file_popup.add_icon_item(COMMAND_ICONS["import"], "Импорт JSON", FILE_IMPORT)
	file_popup.add_icon_item(COMMAND_ICONS["export"], "Экспорт JSON", FILE_EXPORT)
	file_popup.add_separator()
	file_popup.add_item("В главное меню", FILE_HOME)
	file_popup.id_pressed.connect(_on_file_action_selected)
	toolbar.add_child(_file_menu)
	_register_editor_control(_file_menu)

	_settings_menu = Button.new()
	_settings_menu.name = "SettingsMenu"
	_settings_menu.text = "Настройки"
	_settings_menu.icon = COMMAND_ICONS["settings"]
	_settings_menu.custom_minimum_size.y = 44
	_settings_menu.tooltip_text = "Настройки редактора и текущей карты"
	_settings_menu.pressed.connect(_open_settings)
	toolbar.add_child(_settings_menu)
	_register_editor_control(_settings_menu)

	_generator_menu = MenuButton.new()
	_generator_menu.name = "GeneratorMenu"
	_generator_menu.text = "Генератор"
	_generator_menu.icon = COMMAND_ICONS["random"]
	_generator_menu.custom_minimum_size = Vector2(44, 44)
	_generator_menu.tooltip_text = "Генератор"
	var generator_popup := _generator_menu.get_popup()
	generator_popup.add_icon_item(COMMAND_ICONS["random"], "Создать случайный лабиринт", GENERATOR_LAYOUT)
	generator_popup.add_icon_item(COMMAND_ICONS["random"], "Заселить монстрами", GENERATOR_POPULATE)
	generator_popup.add_icon_item(COMMAND_ICONS["random"], "Наполнить объектами", GENERATOR_FILL)
	generator_popup.add_icon_item(COMMAND_ICONS["random"], "Расставить ловушки", GENERATOR_TRAPS)
	generator_popup.id_pressed.connect(_on_generator_action_selected)
	toolbar.add_child(_generator_menu)
	_register_editor_control(_generator_menu)

	_save_button = _button("Сохранить", "Сохранить карту (Ctrl+S)", _save_internal)
	_set_command_icon(_save_button, "save")
	_save_button.custom_minimum_size.y = 44
	toolbar.add_child(_save_button)
	_register_editor_control(_save_button)
	_save_feedback_timer = Timer.new()
	_save_feedback_timer.one_shot = true
	_save_feedback_timer.wait_time = SAVE_FEEDBACK_SECONDS
	_save_feedback_timer.timeout.connect(_clear_save_feedback)
	add_child(_save_feedback_timer)
	_name_autosave_timer = Timer.new()
	_name_autosave_timer.one_shot = true
	_name_autosave_timer.wait_time = NAME_AUTOSAVE_DELAY
	_name_autosave_timer.timeout.connect(_on_name_autosave_timeout)
	add_child(_name_autosave_timer)

	_undo_button = _button("", "Отменить (Ctrl+Z)", _undo_edit)
	_set_command_icon(_undo_button, "undo")
	_undo_button.custom_minimum_size = Vector2(44, 44)
	toolbar.add_child(_undo_button)
	_redo_button = _button("", "Повторить (Ctrl+Y / Ctrl+Shift+Z)", _redo_edit)
	_set_command_icon(_redo_button, "redo")
	_redo_button.custom_minimum_size = Vector2(44, 44)
	toolbar.add_child(_redo_button)

	_toolbar_space = Control.new()
	_toolbar_space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	toolbar.add_child(_toolbar_space)

	_palette_toggle = _button("Объекты", "Показать инструменты и объекты", _toggle_palette_panel)
	_palette_toggle.name = "PaletteToggle"
	_palette_toggle.toggle_mode = true
	_palette_toggle.icon = TOOL_ICONS["hand"]
	_palette_toggle.custom_minimum_size.y = 44
	toolbar.add_child(_palette_toggle)
	_register_editor_control(_palette_toggle)

	_layers_menu = MenuButton.new()
	_layers_menu.name = "LayersMenu"
	_layers_menu.text = "Слои"
	_layers_menu.icon = COMMAND_ICONS["layers"]
	_layers_menu.custom_minimum_size.y = 44
	_layers_menu.tooltip_text = "Визуальные слои карты"
	var layers_popup := _layers_menu.get_popup()
	layers_popup.add_icon_check_item(TOOL_ICONS["player_spawn"], "Достижимость", VIEW_REACHABILITY)
	layers_popup.add_icon_check_item(TOOL_ICONS["floor"], "Сетка", VIEW_GRID)
	layers_popup.set_item_checked(layers_popup.get_item_index(VIEW_GRID), true)
	layers_popup.id_pressed.connect(_on_view_option_selected)
	toolbar.add_child(_layers_menu)
	_register_editor_control(_layers_menu)

	_issues_toggle = _button("Замечания", "Показать диагностику подземелья", _open_issues_dialog)
	_issues_toggle.name = "IssuesToggle"
	_issues_toggle.icon = COMMAND_ICONS["inspector"]
	_issues_toggle.custom_minimum_size.y = 44
	_issues_toggle.visible = false
	toolbar.add_child(_issues_toggle)
	_register_editor_control(_issues_toggle)

	_play_button = _button("Тест", "Запустить карту", _toggle_play_mode)
	_set_command_icon(_play_button, "test")
	_play_button.custom_minimum_size.y = 44
	toolbar.add_child(_play_button)


	phase = _editor_perf_checkpoint("interface/toolbar", phase)
	var workspace := HBoxContainer.new()
	workspace.name = "EditorWorkspace"
	workspace.size_flags_vertical = Control.SIZE_EXPAND_FILL
	workspace.add_theme_constant_override("separation", 0)
	root_column.add_child(workspace)

	# Палитра располагается справа от карты и панели свойств.
	_palette_panel = _panel(Color("#202d39"))
	_palette_panel.name = "PalettePanel"
	_palette_panel.custom_minimum_size.x = PALETTE_WIDTH
	workspace.add_child(_palette_panel)
	var palette_layout := VBoxContainer.new()
	palette_layout.name = "PaletteLayout"
	palette_layout.add_theme_constant_override("separation", 10)
	_palette_panel.add_child(palette_layout)
	var control_tools := _tool_grid()
	control_tools.name = "ToolsGrid"
	palette_layout.add_child(control_tools)
	palette_layout.add_child(HSeparator.new())
	var palette_scroll := ScrollContainer.new()
	palette_scroll.name = "PaletteScroll"
	palette_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	palette_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	palette_scroll.scroll_deadzone = 12
	palette_layout.add_child(palette_scroll)
	var palette := VBoxContainer.new()
	palette.name = "PaletteContent"
	palette.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	palette.add_theme_constant_override("separation", 10)
	palette_scroll.add_child(palette)

	var canvas_host := Control.new()
	canvas_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	canvas_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_canvas_host = canvas_host
	canvas_host.name = "MapViewport"
	workspace.add_child(canvas_host)

	phase = _editor_perf_checkpoint("interface/workspace and palette shell", phase)
	_canvas = DungeonCanvas.new()
	_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas.map_edited.connect(_on_canvas_edited)
	_canvas.edit_action_committed.connect(_on_edit_action_committed)
	_canvas.move_selection_changed.connect(_on_move_selection_changed)
	_canvas.move_failed.connect(_on_move_failed)
	_canvas.placement_rejected.connect(_on_placement_rejected)
	_canvas.sliding_plates_scope_error = _sliding_plates_scope_error
	_canvas.configurable_entity_tapped.connect(_on_configurable_entity_tapped)
	_canvas.developer_interaction_enabled = DeveloperMode.is_enabled() and not standalone_game
	_canvas.message_cell_tapped.connect(_on_message_cell_tapped)
	_canvas.ground_loot_tapped.connect(_open_ground_loot)
	_canvas.energy_source_tapped.connect(_open_energy_source)
	canvas_host.add_child(_canvas)
	phase = _editor_perf_checkpoint("interface/canvas creation and ready", phase)
	# Накладная кнопка не участвует в расчёте ширины панели редактора.
	var viewport_actions := Control.new()
	viewport_actions.name = "ViewportActions"
	viewport_actions.anchor_left = 1.0
	viewport_actions.anchor_right = 1.0
	viewport_actions.offset_left = -143.0
	viewport_actions.offset_right = -12.0
	viewport_actions.offset_top = 12.0
	viewport_actions.offset_bottom = 58.0
	viewport_actions.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas_host.add_child(viewport_actions)
	_fit_button = _button("Центр", "Вписать карту в окно", _fit_map)
	_set_command_icon(_fit_button, "center")
	viewport_actions.add_child(_fit_button)
	_fit_button.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_register_editor_control(_fit_button)
	_build_dpad(canvas_host)

	phase = _editor_perf_checkpoint("interface/viewport controls and dpad", phase)
	# Интерфейс героя — самостоятельная сцена, не часть логики редактора.
	_hero_hud = HERO_HUD_SCENE.instantiate() as HeroHUD
	_hero_hud.status_info_requested.connect(_on_party_status_info_requested)
	_hero_hud.character_requested.connect(_open_character)
	_hero_hud.visible = false
	canvas_host.add_child(_hero_hud)
	phase = _editor_perf_checkpoint("interface/hero HUD", phase)
	# Экранные команды — отдельная сцена, не часть HUD персонажа.
	_game_command_bar = GAME_COMMAND_BAR_SCENE.instantiate() as GameCommandBar
	_game_command_bar.inventory_requested.connect(_toggle_inventory)
	_game_command_bar.menu_requested.connect(_open_game_system_menu)
	_game_command_bar.map_requested.connect(_toggle_map_screen)
	_game_command_bar.visible = false
	canvas_host.add_child(_game_command_bar)
	phase = _editor_perf_checkpoint("interface/game command bar", phase)
	_mini_map = MINI_MAP_SCENE.instantiate() as PanelContainer
	_mini_overview = _mini_map.get_node("Overview") as MapOverview
	_mini_map.visible = false
	canvas_host.add_child(_mini_map)
	phase = _editor_perf_checkpoint("interface/minimap", phase)
	_game_notice = GAME_NOTICE_SCENE.instantiate() as GameNotice
	_game_notice.visible = false
	canvas_host.add_child(_game_notice)

	phase = _editor_perf_checkpoint("interface/game notice", phase)
	_game_dialogue = GAME_DIALOGUE_SCENE.instantiate() as GameDialogueView
	_game_dialogue.closed.connect(_on_game_dialogue_closed)
	_game_dialogue.choice_selected.connect(_on_game_choice_selected)
	add_child(_game_dialogue)

	phase = _editor_perf_checkpoint("interface/game dialogue", phase)
	for tool in TOOLS:
		if str(tool["id"]) in ["hand", "erase"]:
			_add_tool_button(control_tools, tool)

	var map_section := _palette_section(palette, "MapObjects", "ОБЪЕКТЫ")
	var map_tools := _tool_grid()
	map_tools.name = "MapObjectsGrid"
	map_section.add_child(map_tools)
	for tool in TOOLS:
		var tool_id := str(tool["id"])
		if tool_id == "chest":
			for source in DungeonRewardSourceCatalog.container_sources():
				var source_tool_id := source.entity_type if source.source_id == source.entity_type else source.entity_type + ":" + source.source_id
				_add_tool_button(map_tools, {"id": source_tool_id, "label": source.display_name, "icon": source.icon})
		elif tool_id not in ["hand", "erase"]:
			_add_tool_button(map_tools, tool)

	phase = _editor_perf_checkpoint("interface/map object palette", phase)
	var fountain := EnergySourceCatalog.definition(EnergySourceCatalog.DEFAULT_PROFILE_ID)
	_add_tool_button(map_tools, {"id": EnergySourceCatalog.ENTITY_TYPE, "label": fountain.display_name, "icon": FramedIcon.compose(fountain.icon)})

	var portals_section := _palette_section(palette, "Portals", "ЦВЕТНЫЕ ПОРТАЛЫ")
	var portals_grid := _tool_grid()
	portals_grid.name = "PortalsGrid"
	portals_section.add_child(portals_grid)
	var portal_labels := {
		"blue": "Синий", "cyan": "Голубой", "green": "Зелёный", "orange": "Оранжевый",
		"pink": "Розовый", "purple": "Фиолетовый", "red": "Красный", "yellow": "Жёлтый"
	}
	for color_id in DungeonMap.PORTAL_COLORS:
		_add_tool_button(portals_grid, {
			"id": "portal_local:" + color_id,
			"label": "Портал: " + str(portal_labels[color_id]),
			"hint": "Перемещение между парными порталами этого цвета",
			"icon": ImageAsset.texture("res://assets/icons/portals/portal_%s.png" % color_id)
		})

	phase = _editor_perf_checkpoint("interface/energy and portals palette", phase)
	var monsters_section := _palette_section(palette, "Monsters", "МОНСТРЫ")
	var common_monsters := _palette_tool_group(monsters_section, "CommonMonsters", "ТИРОВЫЕ")
	var procedural_monsters := _palette_tool_group(monsters_section, "ProceduralMonsters", "ПРОЦЕДУРНЫЕ")
	var movement_tools := _palette_tool_group(monsters_section, "MonsterMovementTools", "ГРАНИЦЫ БЛУЖДАНИЯ")
	_add_tool_button(movement_tools, {"id": DungeonCanvas.MONSTER_NO_WANDER_TOOL, "label": "Запрет блуждания", "icon": preload("res://assets/icons/commands/monster_no_wander.svg")})
	_add_tool_button(movement_tools, {"id": DungeonCanvas.MONSTER_WANDER_ERASE_TOOL, "label": "Снять запрет блуждания", "icon": preload("res://assets/icons/commands/monster_wander_erase.svg")})
	var bosses_section := _palette_section(palette, "Bosses", "БОССЫ")
	var boss_monsters := _tool_grid()
	boss_monsters.name = "BossesGrid"
	bosses_section.add_child(boss_monsters)
	var monster_ids := MonsterCatalog.list_placeable_ids()
	phase = _editor_perf_checkpoint("interface/monster catalog and groups", phase)
	var icons_usec: int = 0
	var buttons_usec: int = 0
	for monster_id in monster_ids:
		var monster: MonsterDefinition = MonsterCatalog.get_monster(str(monster_id))
		var target_grid: GridContainer = common_monsters
		if monster.rank == MonsterDefinition.Rank.BOSS:
			target_grid = boss_monsters
		elif not monster.uses_tiered_loadout():
			target_grid = procedural_monsters
		var sample := Time.get_ticks_usec()
		var icon := MonsterTierIcon.compose(monster)
		icons_usec += Time.get_ticks_usec() - sample
		sample = Time.get_ticks_usec()
		_add_tool_button(target_grid, {
			"id": "monster:" + monster.monster_id,
			"label": monster.display_name,
			"monster": monster,
			"icon": icon
		})
		buttons_usec += Time.get_ticks_usec() - sample
	_palette_tool_group_visibility(monsters_section, common_monsters)
	_palette_tool_group_visibility(monsters_section, procedural_monsters)
	(bosses_section.get_parent() as Control).visible = boss_monsters.get_child_count() > 0

	phase = _editor_perf_checkpoint("interface/monster palette (%d monsters)" % monster_ids.size(), phase)
	_log_editor_duration("interface/monster palette/icons (included)", icons_usec)
	_log_editor_duration("interface/monster palette/buttons (included)", buttons_usec)
	phase = Time.get_ticks_usec()
	var traps_section := _palette_section(palette, "Traps", "ЛОВУШКИ")
	for placement in ["floor", "door"]:
		var trap_ids: Array[String] = TrapCatalog.list_ids(placement, false)
		if trap_ids.is_empty():
			continue
		var trap_tools := _palette_tool_group(traps_section, "FloorTraps" if placement == "floor" else "DoorTraps", "НАПОЛЬНЫЕ" if placement == "floor" else "ДВЕРНЫЕ")
		for trap_id in trap_ids:
			var trap: TrapDefinition = TrapCatalog.get_trap(str(trap_id))
			_add_tool_button(trap_tools, {
				"id": "trap:" + trap.trap_id,
				"label": trap.display_name,
				"hint": trap.get_description() if not trap.get_description().is_empty() else "Ловушка: %s" % trap.display_name,
				"icon": trap.icon
			})

	phase = _editor_perf_checkpoint("interface/trap palette", phase)
	var sliding_tools := _palette_tool_group(traps_section, "SlidingPlates", "СДВИГАЮЩИЕСЯ ПЛИТЫ")
	_add_tool_button(sliding_tools, {
		"id": SlidingPlates.TOOL,
		"label": "Сдвигающиеся плиты",
		"icon": FramedIcon.compose(SlidingPlates.ICON_ART)
	})
	_sliding_plates_menu = PopupMenu.new()
	_sliding_plates_menu.name = "SlidingPlatesMenu"
	_sliding_plates_menu.add_theme_constant_override("v_separation", 12)
	_sliding_plates_menu.add_theme_constant_override("icon_max_width", 48)
	_sliding_plates_menu.add_icon_item(FramedIcon.compose(SlidingPlates.TRIGGER_PLATE_ART), "Установочный триггер", 0)
	_sliding_plates_menu.add_icon_item(FramedIcon.compose(SlidingPlates.WALLS_TOOL_ART), "Сдвигающиеся стены", 1)
	_sliding_plates_menu.id_pressed.connect(_on_sliding_plates_tool_selected)
	add_child(_sliding_plates_menu)

	# Перестановка дочернего Control в HBoxContainer меняет порядок панелей
	# без переподключения сигналов и пересоздания палитры.
	workspace.move_child(_palette_panel, workspace.get_child_count() - 1)

	phase = _editor_perf_checkpoint("interface/sliding plates and workspace order", phase)
	_floating_console = FloatingDebugConsole.new()
	_floating_console.name = "FloatingConsole"
	add_child(_floating_console)
	_log_console = _floating_console.log_node()
	_floating_console.console_open_changed.connect(_on_console_visibility_changed)
	var config := ConfigFile.new()
	config.load(EDITOR_SETTINGS_PATH)
	_log_open = bool(config.get_value("interface", "show_console", false))
	_floating_console.set_open(_log_open)
	_floating_console.set_game_controls_visible(is_play_mode or standalone_game)

	_log_editor_perf("interface/floating console and settings", phase)

func _palette_section(parent: VBoxContainer, section_id: String, title: String, expanded: bool = false) -> VBoxContainer:
	if parent.get_child_count() > 0:
		parent.add_child(HSeparator.new())
	var section := VBoxContainer.new()
	section.name = "%sSection" % section_id
	parent.add_child(section)
	var header := Button.new()
	header.name = "Header"
	header.flat = true
	header.alignment = HORIZONTAL_ALIGNMENT_LEFT
	header.custom_minimum_size.y = 34
	header.focus_mode = Control.FOCUS_NONE
	header.add_theme_font_size_override("font_size", 14)
	header.add_theme_color_override("font_color", Color("#e8c58a"))
	header.set_meta("section_title", title)
	section.add_child(header)
	var content := VBoxContainer.new()
	content.name = "Content"
	content.visible = expanded
	content.add_theme_constant_override("separation", 8)
	section.add_child(content)
	header.pressed.connect(_toggle_palette_section.bind(header, content))
	_refresh_palette_section_header(header, content)
	return content


func _palette_tool_group(parent: VBoxContainer, group_id: String, title: String) -> GridContainer:
	var wrapper := VBoxContainer.new()
	wrapper.name = "%sGroup" % group_id
	wrapper.add_theme_constant_override("separation", 6)
	parent.add_child(wrapper)
	var label := _label(title, 12, Color("#b9c9d8"))
	label.name = "Label"
	wrapper.add_child(label)
	var grid := _tool_grid()
	grid.name = "Grid"
	wrapper.add_child(grid)
	return grid


func _palette_tool_group_visibility(parent: VBoxContainer, grid: GridContainer) -> void:
	if grid == null:
		return
	var group: Control = grid.get_parent() as Control
	if group != null and group.get_parent() == parent:
		group.visible = grid.get_child_count() > 0


func _toggle_palette_section(header: Button, content: Control) -> void:
	content.visible = not content.visible
	_refresh_palette_section_header(header, content)


func _refresh_palette_section_header(header: Button, content: Control) -> void:
	var title: String = str(header.get_meta("section_title", ""))
	header.text = ("▼ " if content.visible else "▶ ") + title


func _tool_grid() -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	return grid


func _add_tool_button(grid: GridContainer, tool: Dictionary) -> void:
	var key: String = str(tool["id"])
	var monster := tool.get("monster") as MonsterDefinition
	var button: Button
	if monster != null:
		var monster_button := MonsterPaletteButton.new()
		monster_button.definition = monster
		button = monster_button
	else:
		button = Button.new()
	var icon: Texture2D = tool.get("icon", TOOL_ICONS.get(key)) as Texture2D
	if key == "portal" and icon == null:
		icon = ImageAsset.texture("res://assets/icons/portals/portal_gateway.png")
	button.icon = icon
	button.expand_icon = true
	button.custom_minimum_size = Vector2(66, 66)
	button.tooltip_text = str(tool["label"])
	if not str(tool.get("hint", "")).is_empty():
		button.tooltip_text += "\n" + str(tool["hint"])
	button.pressed.connect(_on_tool_button_pressed.bind(button, key))
	grid.add_child(button)
	_touch_info.attach_long_press(button, func() -> String: return button.get_tooltip(Vector2.ZERO))
	_palette_buttons[key] = button
	if TerrainStyleCatalog.DEFAULT_IDS.has(key):
		_refresh_terrain_brush_button(key)
	_register_editor_control(button)


func _ensure_terrain_style_menu(kind: String) -> PopupMenu:
	var existing := _terrain_style_menus.get(kind) as PopupMenu
	if is_instance_valid(existing):
		return existing
	var started := Time.get_ticks_usec()
	var menu := PopupMenu.new()
	menu.name = "FloorStylesMenu" if kind == "floor" else "WallStylesMenu"
	menu.add_theme_constant_override("v_separation", 12)
	menu.add_theme_constant_override("icon_max_width", 48)
	for style in TerrainStyleCatalog.definitions(kind):
		menu.add_icon_radio_check_item(TerrainStyleCatalog.icon(style.style_id), style.display_name)
		menu.set_item_metadata(menu.item_count - 1, style.style_id)
	menu.id_pressed.connect(_on_terrain_style_selected.bind(kind))
	add_child(menu)
	_terrain_style_menus[kind] = menu
	_log_editor_perf("create terrain style menu (%s, %d styles)" % [kind, menu.item_count], started)
	return menu


func _refresh_terrain_brush_button(kind: String) -> void:
	var button: Button = _palette_buttons[kind]
	var style := TerrainStyleCatalog.definition(_canvas.terrain_brush_style(kind))
	if style != null:
		button.icon = TerrainStyleCatalog.icon(style.style_id)
		button.tooltip_text = style.display_name


func _on_terrain_style_selected(id: int, kind: String) -> void:
	if is_play_mode:
		return
	var menu: PopupMenu = _terrain_style_menus[kind]
	var index := menu.get_item_index(id)
	if index < 0:
		return
	_canvas.set_terrain_brush(kind, str(menu.get_item_metadata(index)))
	_refresh_terrain_brush_button(kind)
	_set_tool(kind)


func _ensure_map_screen() -> void:
	if is_instance_valid(_map_screen):
		return
	var started := Time.get_ticks_usec()
	_map_screen = (load("res://scenes/ui/gameplay/map_screen.tscn") as PackedScene).instantiate() as MapScreen
	_map_screen.closed.connect(_on_map_closed)
	_map_screen.minimap_changed.connect(_set_minimap_enabled)
	add_child(_map_screen)
	_log_editor_perf("create map_screen", started)


func _ensure_game_system_menu() -> void:
	if is_instance_valid(_game_system_menu):
		return
	var started := Time.get_ticks_usec()
	_game_system_menu = (load("res://scenes/ui/gameplay/game_system_menu.tscn") as PackedScene).instantiate() as GameSystemMenu
	_game_system_menu.continue_requested.connect(_close_game_system_menu)
	_game_system_menu.leave_requested.connect(_leave_from_game_system_menu)
	_game_system_menu.test_open_map_changed.connect(_set_test_open_map)
	_game_system_menu.console_changed.connect(_set_console_from_game_menu)
	add_child(_game_system_menu)
	_log_editor_perf("create game_system_menu", started)


func _ensure_arsenal_view() -> void:
	if is_instance_valid(_arsenal_view):
		return
	var started := Time.get_ticks_usec()
	_arsenal_view = preload("res://scenes/ui/battle/components/battle_arsenal_view.tscn").instantiate() as BattleArsenalView
	_arsenal_view.closed.connect(_on_arsenal_closed)
	add_child(_arsenal_view)
	_log_editor_perf("create arsenal_view", started)


func _ensure_inventory_view() -> void:
	if is_instance_valid(_inventory_view):
		return
	var started := Time.get_ticks_usec()
	_inventory_view = (load("res://scenes/ui/inventory/inventory_view.tscn") as PackedScene).instantiate() as InventoryView
	_inventory_view.closed.connect(_on_inventory_closed)
	_inventory_view.item_use_requested.connect(_on_inventory_use_requested)
	_inventory_view.equipment_changed.connect(_refresh_stats)
	add_child(_inventory_view)
	_log_editor_perf("create inventory_view", started)


func _ensure_ground_loot_view() -> void:
	if is_instance_valid(_ground_loot_view):
		return
	var started := Time.get_ticks_usec()
	_ground_loot_view = GroundLootView.new()
	_ground_loot_view.closed.connect(_on_ground_loot_closed)
	_ground_loot_view.loot_changed.connect(_on_ground_loot_changed)
	add_child(_ground_loot_view)
	_log_editor_perf("create ground_loot_view", started)


func _ensure_chest_popup() -> void:
	if is_instance_valid(_chest_popup):
		return
	var started := Time.get_ticks_usec()
	_chest_popup = (load("res://scenes/ui/editor/popups/chest_contents_popup.tscn") as PackedScene).instantiate() as ChestContentsPopup
	_chest_popup.contents_changed.connect(_on_chest_contents_changed)
	add_child(_chest_popup)
	_log_editor_perf("create chest_popup", started)


func _ensure_monster_loot_popup() -> void:
	if is_instance_valid(_monster_loot_popup):
		return
	var started := Time.get_ticks_usec()
	_monster_loot_popup = (load("res://scenes/ui/editor/popups/chest_contents_popup.tscn") as PackedScene).instantiate() as ChestContentsPopup
	_monster_loot_popup.monster_configuration_changed.connect(_on_monster_configuration_changed)
	add_child(_monster_loot_popup)
	_log_editor_perf("create monster_loot_popup", started)


func _ensure_developer_inventory() -> void:
	if is_instance_valid(_developer_inventory):
		return
	var started := Time.get_ticks_usec()
	_developer_inventory = DeveloperInventoryDialog.new()
	_developer_inventory.name = "DeveloperInventory"
	add_child(_developer_inventory)
	_developer_inventory.loadout_changed.connect(_on_developer_loadout_changed)
	_log_editor_perf("create developer_inventory", started)


func _create_dialogs() -> void:
	var phase := Time.get_ticks_usec()
	_door_popup = DOOR_PROPERTIES_SCENE.instantiate() as DoorPropertiesPopup
	_door_popup.configuration_changed.connect(_on_door_configuration_changed)
	add_child(_door_popup)
	phase = _editor_perf_checkpoint("dialogs/door properties", phase)
	_trap_popup = TRAP_PROPERTIES_SCENE.instantiate() as TrapPropertiesPopup
	_trap_popup.configuration_changed.connect(_on_trap_configuration_changed)
	add_child(_trap_popup)
	phase = _editor_perf_checkpoint("dialogs/trap properties", phase)
	_trigger_popup = TRIGGER_PROPERTIES_SCENE.instantiate() as TriggerPropertiesPopup
	_trigger_popup.event_id_changed.connect(_on_trigger_event_id_changed)
	add_child(_trigger_popup)
	phase = _editor_perf_checkpoint("dialogs/trigger properties", phase)
	_energy_source_popup = ENERGY_SOURCE_PROPERTIES_SCENE.instantiate() as EnergySourcePropertiesPopup
	_energy_source_popup.configuration_changed.connect(_on_energy_source_configuration_changed)
	add_child(_energy_source_popup)
	phase = _editor_perf_checkpoint("dialogs/energy source properties", phase)
	_message_popup = MESSAGE_EDITOR_SCENE.instantiate() as MessageEditorPopup
	_message_popup.saved.connect(_on_message_saved)
	_message_popup.removed.connect(_on_message_removed)
	add_child(_message_popup)

	phase = _editor_perf_checkpoint("dialogs/message editor", phase)
	# Настройки не занимают постоянную колонку редактора.
	_settings_dialog = AcceptDialog.new()
	_settings_dialog.name = "MapSettingsDialog"
	_settings_dialog.title = "Настройки"
	_settings_dialog.ok_button_text = "Закрыть"
	add_child(_settings_dialog)
	var settings_tabs := TabContainer.new()
	settings_tabs.name = "SettingsTabs"
	settings_tabs.custom_minimum_size = Vector2(0, 188)
	_settings_dialog.add_child(settings_tabs)
	_settings_tabs = settings_tabs
	var map_tab := MarginContainer.new()
	map_tab.name = "Свойства карты"
	for margin_side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		map_tab.add_theme_constant_override(margin_side, 12)
	settings_tabs.add_child(map_tab)
	# Вертикальная форма не сжимает подписи в узкую колонку.
	var map_properties := VBoxContainer.new()
	_map_properties = map_properties
	map_properties.name = "MapProperties"
	map_properties.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	map_properties.add_theme_constant_override("separation", 12)
	_map_properties_scroll = ScrollContainer.new()
	_map_properties_scroll.name = "MapPropertiesScroll"
	_map_properties_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_map_properties_scroll.follow_focus = true
	_map_properties_scroll.scroll_deadzone = 12
	map_tab.add_child(_map_properties_scroll)
	map_properties.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_map_properties_scroll.add_child(map_properties)
	var name_caption := _label("Название карты", 15, Color("#d5e0e7"))
	name_caption.autowrap_mode = TextServer.AUTOWRAP_OFF
	map_properties.add_child(name_caption)
	var name_row := HBoxContainer.new()
	name_row.name = "MapNameRow"
	name_row.add_theme_constant_override("separation", 8)
	map_properties.add_child(name_row)
	_name_input = LineEdit.new()
	_name_input.name = "MapName"
	_name_input.placeholder_text = "Название карты"
	_name_input.tooltip_text = "Название сохраняется вместе с картой"
	_name_input.custom_minimum_size = Vector2(0, 44)
	_name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_input.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_name_input.keep_editing_on_text_submit = false
	_name_input.text_changed.connect(_on_name_changed)
	_name_input.focus_exited.connect(_flush_name_autosave)
	name_row.add_child(_name_input)
	_register_editor_control(_name_input)
	var random_name_button := Button.new()
	random_name_button.name = "RandomMapName"
	random_name_button.icon = COMMAND_ICONS["random"]
	random_name_button.expand_icon = true
	random_name_button.custom_minimum_size = Vector2(44, 44)
	random_name_button.tooltip_text = "Придумать другое название карты"
	random_name_button.pressed.connect(_generate_map_name)
	name_row.add_child(random_name_button)
	_register_editor_control(random_name_button)
	var size_caption := _label("Размер карты", 15, Color("#d5e0e7"))
	size_caption.autowrap_mode = TextServer.AUTOWRAP_OFF
	map_properties.add_child(size_caption)
	_stats_label = _label("", 15, Color("#9ab0bf"))
	_stats_label.name = "MapSize"
	_stats_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_stats_label.tooltip_text = "Размер задаётся при создании карты и здесь не меняется"
	map_properties.add_child(_stats_label)
	phase = _editor_perf_checkpoint("dialogs/map settings shell and basic properties", phase)

	_test_hero_panel = EditorTestHeroPanel.new()
	_test_hero_panel.name = "Тестирование"
	_settings_tabs.add_child(_test_hero_panel)
	_test_hero_panel.select_party(_test_party_ids)
	_test_hero_panel.party_selected.connect(_on_test_party_selected)

	phase = _editor_perf_checkpoint("dialogs/test hero settings", phase)
	# Диагностика остаётся доступной по запросу, но не забирает ширину у карты.
	_issues_dialog = PopupPanel.new()
	_issues_dialog.name = "IssuesDialog"
	add_child(_issues_dialog)
	var issues_margin := MarginContainer.new()
	for margin_side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		issues_margin.add_theme_constant_override(margin_side, 12)
	_issues_dialog.add_child(issues_margin)
	_issues_container = VBoxContainer.new()
	_issues_container.visible = false
	_issues_container.custom_minimum_size = Vector2(400, 260)
	_issues_container.add_theme_constant_override("separation", 12)
	issues_margin.add_child(_issues_container)
	_issues_container.add_child(_label("ПРОВЕРКА ПОДЗЕМЕЛЬЯ", 15, Color("#e8c58a")))
	var issues_scroll := ScrollContainer.new()
	issues_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	issues_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	issues_scroll.scroll_deadzone = 12
	_issues_container.add_child(issues_scroll)
	_issues_list = VBoxContainer.new()
	_issues_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_issues_list.add_theme_constant_override("separation", 6)
	issues_scroll.add_child(_issues_list)

	phase = _editor_perf_checkpoint("dialogs/reachability issues", phase)
	_new_dialog = GameConfirmationDialog.new()
	_new_dialog.title = "Новая карта"
	_new_dialog.dialog_text = "Размер новой карты."
	_new_dialog.ok_button_text = "Создать"
	_new_dialog.confirmed.connect(_new_map)
	add_child(_new_dialog)

	var options := VBoxContainer.new()
	options.custom_minimum_size.x = 330
	_new_dialog.add_content(options)
	_size_preset = OptionButton.new()
	_size_preset.add_item("16 × 16 (по умолчанию)")
	_size_preset.add_item("32 × 32")
	_size_preset.add_item("48 × 48")
	_size_preset.add_item("64 × 64")
	_size_preset.add_item("Свой размер")
	_size_preset.item_selected.connect(_on_size_preset_selected)
	options.add_child(_size_preset)

	var size_row := HBoxContainer.new()
	options.add_child(size_row)
	size_row.add_child(_label("Ширина", 14, Color("#c8d5dd")))
	_width_input = _dimension_input()
	size_row.add_child(_width_input)
	size_row.add_child(_label("Высота", 14, Color("#c8d5dd")))
	_height_input = _dimension_input()
	size_row.add_child(_height_input)
	_width_input.value_changed.connect(_on_custom_size_changed)
	_height_input.value_changed.connect(_on_custom_size_changed)

	phase = _editor_perf_checkpoint("dialogs/new map", phase)
	_load_dialog = GameConfirmationDialog.new()
	_load_dialog.title = "Библиотека карт"
	_load_dialog.ok_button_text = "Загрузить"
	_load_dialog.confirmed.connect(_load_selected)
	_load_dialog.canceled.connect(_cancel_exit_link_selection)
	add_child(_load_dialog)
	var library_layout := VBoxContainer.new()
	library_layout.custom_minimum_size = Vector2(620, 370)
	_load_dialog.add_content(library_layout)
	_load_list = ItemList.new()
	_load_list.custom_minimum_size = Vector2(620, 300)
	_load_list.mouse_filter = Control.MOUSE_FILTER_PASS
	_load_list.auto_height = true
	_load_list.icon_mode = ItemList.ICON_MODE_TOP
	_load_list.fixed_icon_size = Vector2i(PREVIEW_WIDTH, PREVIEW_HEIGHT)
	_load_list.max_columns = 3
	_load_list.same_column_width = true
	_load_list.item_activated.connect(_load_activated)
	var library_scroll := ScrollContainer.new()
	library_scroll.custom_minimum_size = Vector2(620, 300)
	library_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	library_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	library_scroll.scroll_deadzone = 12
	library_layout.add_child(library_scroll)
	library_scroll.add_child(_load_list)
	_library_actions = HBoxContainer.new()
	library_layout.add_child(_library_actions)
	_library_actions.add_child(_button("Переименовать", "Изменить название выбранной карты", _request_rename))
	_library_actions.add_child(_button("Копировать", "Создать отдельную копию карты", _duplicate_selected))
	_library_actions.add_child(_button("Удалить", "Удалить выбранную карту после подтверждения", _request_delete))
	_campaign_link_label = Label.new()
	_campaign_link_label.visible = false
	library_layout.add_child(_campaign_link_label)
	_campaign_link_actions = HBoxContainer.new()
	_campaign_link_actions.visible = false
	library_layout.add_child(_campaign_link_actions)
	_campaign_link_actions.add_child(_button("Карты кампании", "", _show_campaign_member_maps))
	_campaign_link_actions.add_child(_button("Добавить существующую карту", "", _show_campaign_add_map))
	_campaign_link_actions.add_child(_button("Создать карту", "", _create_campaign_link_map))
	_unlink_stairs_button = _button("Без перехода", "Оставить лестницу финальным выходом", _unlink_selected_exit)
	_unlink_stairs_button.visible = false
	library_layout.add_child(_unlink_stairs_button)
	_stairs_reward_button = _button("Награда", "Настроить награду за прохождение", _edit_stairs_reward)
	_stairs_reward_button.hide()
	library_layout.add_child(_stairs_reward_button)

	phase = _editor_perf_checkpoint("dialogs/map library", phase)
	_campaign_creation_dialog = GameConfirmationDialog.new()
	_campaign_creation_dialog.title = "Создание кампании"
	_campaign_creation_dialog.ok_button_text = "Создать"
	_campaign_creation_dialog.dialog_hide_on_ok = false
	_campaign_creation_dialog.confirmed.connect(_confirm_campaign_creation)
	_campaign_creation_dialog.canceled.connect(_cancel_campaign_creation)
	add_child(_campaign_creation_dialog)
	var campaign_form := VBoxContainer.new()
	campaign_form.custom_minimum_size.x = 380
	_campaign_creation_dialog.add_content(campaign_form)
	campaign_form.add_child(_label("Название кампании", 15, Color("#d5e0e7")))
	_campaign_name_input = LineEdit.new()
	_campaign_name_input.placeholder_text = "Название"
	_campaign_name_input.custom_minimum_size.y = 44
	campaign_form.add_child(_campaign_name_input)

	phase = _editor_perf_checkpoint("dialogs/campaign creation", phase)
	_campaign_tab = ScrollContainer.new()
	_campaign_tab.name = "Кампания"
	_campaign_tab.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_campaign_tab.follow_focus = true
	_settings_tabs.add_child(_campaign_tab)
	var campaign_content := VBoxContainer.new()
	campaign_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	campaign_content.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	campaign_content.add_theme_constant_override("separation", 12)
	_campaign_tab.add_child(campaign_content)
	campaign_content.add_child(_label("Состав отряда на текущей карте", 15, Color("#d5e0e7")))
	_party_rules_panel = EditorPartyRulesPanel.new()
	_party_rules_panel.name = "PartyRules"
	campaign_content.add_child(_party_rules_panel)
	_party_rules_panel.rules_applied.connect(_on_party_rules_applied)
	campaign_content.add_child(HSeparator.new())
	campaign_content.add_child(_label("Управление кампанией", 15, Color("#d5e0e7")))
	_campaign_empty = VBoxContainer.new()
	campaign_content.add_child(_campaign_empty)
	_campaign_status = _label("", 15, Color("#d5e0e7"))
	_campaign_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_campaign_empty.add_child(_campaign_status)
	_campaign_assemble = _button("Создать или присоединить кампанию", "", _assemble_current_campaign)
	_campaign_empty.add_child(_campaign_assemble)
	_campaign_empty.add_child(_button("Диагностика связей", "", _show_campaign_diagnostics))
	var manager := VBoxContainer.new()
	_campaign_manager = manager
	manager.size_flags_vertical = Control.SIZE_EXPAND_FILL
	campaign_content.add_child(manager)
	manager.add_child(_label("Название кампании", 15, Color("#d5e0e7")))
	var campaign_name_row := HBoxContainer.new()
	manager.add_child(campaign_name_row)
	_campaign_title_input = LineEdit.new()
	_campaign_title_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	campaign_name_row.add_child(_campaign_title_input)
	campaign_name_row.add_child(_button("Переименовать", "", _rename_campaign))
	manager.add_child(_label("Стартовая карта", 15, Color("#d5e0e7")))
	var start_row := HBoxContainer.new()
	manager.add_child(start_row)
	_campaign_start_choice = OptionButton.new()
	_campaign_start_choice.fit_to_longest_item = false
	_campaign_start_choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	start_row.add_child(_campaign_start_choice)
	start_row.add_child(_button("Назначить", "", _set_campaign_start))
	manager.add_child(_label("Карты кампании", 15, Color("#d5e0e7")))
	_campaign_list = ItemList.new()
	_campaign_list.custom_minimum_size.y = 140
	_campaign_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	manager.add_child(_campaign_list)
	var member_actions := HFlowContainer.new()
	manager.add_child(member_actions)
	member_actions.add_child(_button("Открыть карту", "", _open_campaign_selected_map))
	member_actions.add_child(_button("Исключить", "", _request_campaign_detach))
	manager.add_child(_label("Добавить свободную карту", 15, Color("#d5e0e7")))
	var add_row := HBoxContainer.new()
	manager.add_child(add_row)
	_campaign_available_choice = OptionButton.new()
	_campaign_available_choice.fit_to_longest_item = false
	_campaign_available_choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_row.add_child(_campaign_available_choice)
	add_row.add_child(_button("Добавить", "", _attach_campaign_map))
	var campaign_footer := HFlowContainer.new()
	manager.add_child(campaign_footer)
	campaign_footer.add_child(_button("Диагностика связей", "", _show_campaign_diagnostics))
	campaign_footer.add_child(_button("Удалить кампанию", "", _request_campaign_delete))
	phase = _editor_perf_checkpoint("dialogs/campaign tab and party rules", phase)
	var cheats := MarginContainer.new()
	cheats.name = "Читы"
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		cheats.add_theme_constant_override(side, 12)
	_settings_tabs.add_child(cheats)
	var cheat_options := VBoxContainer.new()
	cheat_options.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	cheats.add_child(cheat_options)
	_console_check = CheckBox.new()
	_console_check.name = "ShowConsole"
	_console_check.text = "Показать консоль"
	_console_check.set_pressed_no_signal(_log_open)
	_console_check.toggled.connect(_set_console_from_game_menu)
	cheat_options.add_child(_console_check)
	if DeveloperMode.is_available() and not standalone_game:
		_developer_check = CheckBox.new()
		_developer_check.name = "DeveloperMode"
		_developer_check.text = "Режим разработчика"
		_developer_check.set_pressed_no_signal(DeveloperMode.is_enabled())
		_developer_check.toggled.connect(_set_developer_mode)
		cheat_options.add_child(_developer_check)
	_settings_tabs.tab_changed.connect(_on_settings_tab_changed)
	phase = _editor_perf_checkpoint("dialogs/cheats", phase)
	_campaign_diagnostics_dialog = AcceptDialog.new()
	_campaign_diagnostics_dialog.title = "Диагностика кампаний"
	_campaign_diagnostics_dialog.ok_button_text = "Закрыть"
	_settings_dialog.add_child(_campaign_diagnostics_dialog)
	_campaign_diagnostics_text = TextEdit.new()
	_campaign_diagnostics_text.editable = false
	_campaign_diagnostics_text.custom_minimum_size = Vector2(590, 340)
	_campaign_diagnostics_dialog.add_child(_campaign_diagnostics_text)
	phase = _editor_perf_checkpoint("dialogs/campaign diagnostics", phase)
	_legacy_campaign_dialog = GameConfirmationDialog.new()
	_legacy_campaign_dialog.title = "Собрать карты в кампанию"
	_legacy_campaign_dialog.ok_button_text = "Подтвердить состав"
	_legacy_campaign_dialog.dialog_hide_on_ok = false
	_legacy_campaign_dialog.wrap_controls = false
	_legacy_campaign_dialog.confirmed.connect(_confirm_legacy_campaign)
	_settings_dialog.add_child(_legacy_campaign_dialog)
	var legacy_scroll := ScrollContainer.new()
	legacy_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	legacy_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	legacy_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	legacy_scroll.follow_focus = true
	_legacy_campaign_dialog.add_content(legacy_scroll)
	var legacy_form := VBoxContainer.new()
	legacy_form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	legacy_scroll.add_child(legacy_form)
	legacy_form.add_child(_label("Название новой кампании", 15, Color("#d5e0e7")))
	_legacy_campaign_name = LineEdit.new()
	legacy_form.add_child(_legacy_campaign_name)
	legacy_form.add_child(_label("Куда добавить карты", 15, Color("#d5e0e7")))
	_legacy_campaign_destination = OptionButton.new()
	_legacy_campaign_destination.fit_to_longest_item = false
	legacy_form.add_child(_legacy_campaign_destination)
	legacy_form.add_child(_label("Связанные карты (выберите участников)", 15, Color("#d5e0e7")))
	_legacy_campaign_members = ItemList.new()
	_legacy_campaign_members.select_mode = ItemList.SELECT_MULTI
	_legacy_campaign_members.custom_minimum_size.y = 130
	_legacy_campaign_members.size_flags_vertical = Control.SIZE_FILL
	_legacy_campaign_members.multi_selected.connect(_on_legacy_member_selected)
	legacy_form.add_child(_legacy_campaign_members)
	legacy_form.add_child(_label("Стартовая карта", 15, Color("#d5e0e7")))
	_legacy_campaign_start = OptionButton.new()
	_legacy_campaign_start.fit_to_longest_item = false
	legacy_form.add_child(_legacy_campaign_start)
	_legacy_campaign_destination.item_selected.connect(_on_legacy_destination_changed)
	_campaign_remove_confirm = GameConfirmationDialog.new()
	_campaign_remove_confirm.title = "Исключить карту"
	_campaign_remove_confirm.confirmed.connect(_confirm_campaign_detach)
	_settings_dialog.add_child(_campaign_remove_confirm)
	_campaign_delete_confirm = GameConfirmationDialog.new()
	_campaign_delete_confirm.title = "Удалить кампанию"
	_campaign_delete_confirm.confirmed.connect(_confirm_campaign_delete)
	_settings_dialog.add_child(_campaign_delete_confirm)

	phase = _editor_perf_checkpoint("dialogs/legacy campaign and confirmations", phase)
	_rename_dialog = GameConfirmationDialog.new()
	_rename_dialog.title = "Переименование карты"
	_rename_dialog.ok_button_text = "Переименовать"
	_rename_dialog.confirmed.connect(_rename_selected)
	add_child(_rename_dialog)
	_rename_input = LineEdit.new()
	_rename_input.custom_minimum_size.x = 350
	_rename_dialog.add_content(_rename_input)

	_delete_dialog = GameConfirmationDialog.new()
	_delete_dialog.title = "Удаление карты"
	_delete_dialog.ok_button_text = "Удалить"
	_delete_dialog.confirmed.connect(_delete_selected)
	add_child(_delete_dialog)

	_unsaved_dialog = GameConfirmationDialog.new()
	_unsaved_dialog.title = "Несохранённая карта"
	_unsaved_dialog.dialog_text = "Изменения карты не сохранены. Продолжить без сохранения?"
	_unsaved_dialog.ok_button_text = "Продолжить"
	_unsaved_dialog.confirmed.connect(_run_pending_action)
	add_child(_unsaved_dialog)

	phase = _editor_perf_checkpoint("dialogs/rename delete unsaved", phase)
	_export_dialog = FileDialog.new()
	_export_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_export_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	_export_dialog.add_filter("*.json", "Карты JSON", "application/json")
	_export_dialog.use_native_dialog = true
	_export_dialog.file_selected.connect(_export_to_path)
	add_child(_export_dialog)

	phase = _editor_perf_checkpoint("dialogs/export", phase)
	_import_dialog = FileDialog.new()
	_import_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_import_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_import_dialog.add_filter("*.json", "Карты JSON", "application/json")
	_import_dialog.use_native_dialog = true
	_import_dialog.file_selected.connect(_load_from_path)
	add_child(_import_dialog)

	_log_editor_perf("dialogs/import", phase)

func _dimension_input() -> SpinBox:
	var spin := SpinBox.new()
	spin.min_value = 1
	spin.max_value = DungeonMap.MAX_SIZE
	spin.step = 1
	spin.rounded = true
	spin.value = 16
	spin.custom_minimum_size.x = 90
	spin.get_line_edit().virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	spin.get_line_edit().keep_editing_on_text_submit = false
	return spin


func _on_size_preset_selected(index: int) -> void:
	if index >= 0 and index < 4:
		var dimension: int = [16, 32, 48, 64][index]
		_width_input.set_value_no_signal(dimension)
		_height_input.set_value_no_signal(dimension)


func _on_custom_size_changed(_value: float) -> void:
	_size_preset.select(4)


func _build_dpad(host: Control) -> void:
	_dpad = Control.new()
	_dpad.anchor_top = 1.0
	_dpad.anchor_bottom = 1.0
	_dpad.offset_left = 16.0
	_dpad.offset_top = -244.0
	_dpad.offset_right = 244.0
	_dpad.offset_bottom = -16.0
	_dpad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dpad.visible = false
	host.add_child(_dpad)

	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 5)
	grid.add_theme_constant_override("v_separation", 5)
	_dpad.add_child(grid)
	for i in range(9):
		if i in [1, 3, 5, 7]:
			var direction := Vector2i.ZERO
			var symbol := ""
			match i:
				1:
					direction = Vector2i.UP
					symbol = "▲"
				3:
					direction = Vector2i.LEFT
					symbol = "◀"
				5:
					direction = Vector2i.RIGHT
					symbol = "▶"
				7:
					direction = Vector2i.DOWN
					symbol = "▼"
			var button := Button.new()
			button.text = symbol
			button.focus_mode = Control.FOCUS_NONE
			button.custom_minimum_size = Vector2(68, 68)
			button.add_theme_font_size_override("font_size", 28)
			button.button_down.connect(_on_dpad_down.bind(direction))
			button.button_up.connect(_on_dpad_up.bind(direction))
			grid.add_child(button)
		else:
			var spacer := Control.new()
			spacer.custom_minimum_size = Vector2(68, 68)
			spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
			grid.add_child(spacer)


## Движение начинается на нажатии и повторяется после завершения анимации.
func _on_dpad_down(direction: Vector2i) -> void:
	if not _movement_input_allowed():
		return
	_held_dpad_direction = direction
	_blocked_hold_direction = Vector2i.ZERO
	_advance_held_move()


func _on_dpad_up(direction: Vector2i) -> void:
	if _held_dpad_direction == direction:
		_held_dpad_direction = Vector2i.ZERO
		_blocked_hold_direction = Vector2i.ZERO


func _direction_for_key(keycode: int) -> Vector2i:
	match keycode:
		KEY_UP, KEY_W:
			return Vector2i.UP
		KEY_DOWN, KEY_S:
			return Vector2i.DOWN
		KEY_LEFT, KEY_A:
			return Vector2i.LEFT
		KEY_RIGHT, KEY_D:
			return Vector2i.RIGHT
	return Vector2i.ZERO


func _held_move_direction() -> Vector2i:
	if _held_dpad_direction != Vector2i.ZERO:
		return _held_dpad_direction
	if not _held_move_keys.is_empty():
		return _direction_for_key(_held_move_keys.back())
	return Vector2i.ZERO


func _clear_held_movement() -> void:
	_held_dpad_direction = Vector2i.ZERO
	_held_move_keys.clear()
	_blocked_hold_direction = Vector2i.ZERO


func _movement_input_allowed() -> bool:
	return not _trap_playback_active and is_play_mode and game_session != null and not game_session.merchant_shop_open and not _combat_active and _victory_view == null and not _game_dialogue.visible and not (is_instance_valid(_inventory_view) and _inventory_view.visible) and not (is_instance_valid(_arsenal_view) and _arsenal_view.visible) and not (is_instance_valid(_ground_loot_view) and _ground_loot_view.visible) and not (is_instance_valid(_game_system_menu) and _game_system_menu.visible) and not (is_instance_valid(_map_screen) and _map_screen.visible)


func _advance_held_move() -> void:
	var direction := _held_move_direction()
	if direction == Vector2i.ZERO or direction == _blocked_hold_direction or not _movement_input_allowed() or _canvas.is_player_moving():
		return
	var previous_pos: Vector2i = game_session.player_pos
	_try_move_player(direction.x, direction.y)
	if _held_move_direction() == direction and (not is_play_mode or game_session == null or (game_session.player_pos == previous_pos and not game_session.has_pending_arrival())):
		# Упёрлись в стену/закрытую дверь: не спамим попытками каждый кадр.
		_blocked_hold_direction = direction


func _process(_delta: float) -> void:
	if game_session != null:
		game_session.poll_autosave()
	_advance_held_move()


func _physics_process(delta: float) -> void:
	if not _movement_input_allowed() or (is_instance_valid(_ground_loot_view) and _ground_loot_view.visible):
		return
	if game_session.advance_monsters(delta):
		_canvas.queue_redraw()
		_refresh_map_overlays()
	if game_session.has_pending_encounter():
		_clear_held_movement()
	if _canvas.sync_model_player_step():
		return
	if game_session.has_pending_encounter() and not _canvas.is_player_moving():
		_present_action_result(game_session, GameActionResolver.monster_encounter(game_session))


func _panel(bg: Color) -> PanelContainer:
	var node := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.content_margin_left = 14.0
	style.content_margin_top = 10.0
	style.content_margin_right = 14.0
	style.content_margin_bottom = 10.0
	node.add_theme_stylebox_override("panel", style)
	return node


func _label(content: String, font_size: int, color: Color) -> Label:
	var node := Label.new()
	node.text = content
	node.add_theme_font_size_override("font_size", font_size)
	node.add_theme_color_override("font_color", color)
	node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return node


func _set_command_icon(button: Button, icon_name: String) -> void:
	button.icon = COMMAND_ICONS[icon_name]
	button.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.expand_icon = false


func _button(content: String, hint: String, callback: Callable) -> Button:
	var node := Button.new()
	node.text = content
	node.tooltip_text = hint
	node.custom_minimum_size.y = 38
	node.pressed.connect(callback)
	return node


func _separator() -> VSeparator:
	var result := VSeparator.new()
	result.custom_minimum_size.x = 8
	return result


func _on_file_action_selected(id: int) -> void:
	if (standalone_game or is_play_mode) and id != FILE_HOME:
		return
	match id:
		FILE_HOME:
			_request_return_to_menu()
		FILE_NEW:
			_request_new()
		FILE_LOAD:
			_show_load()
		FILE_IMPORT:
			_show_import()
		FILE_EXPORT:
			_show_export()


func _on_generator_action_selected(id: int) -> void:
	if is_play_mode or standalone_game:
		return
	match id:
		GENERATOR_LAYOUT:
			_request_generation()
		GENERATOR_POPULATE:
			_request_population()
		GENERATOR_FILL:
			_request_rewards()
		GENERATOR_TRAPS:
			_request_traps()


func _on_view_option_selected(id: int) -> void:
	match id:
		VIEW_REACHABILITY:
			_toggle_reachability()
		VIEW_GRID:
			_toggle_grid(not _canvas.show_grid)


func _toggle_reachability() -> void:
	if is_play_mode or map_data == null:
		return
	_reachability_enabled = not _reachability_enabled
	var popup := _layers_menu.get_popup()
	popup.set_item_checked(popup.get_item_index(VIEW_REACHABILITY), _reachability_enabled)
	if _reachability_enabled:
		_canvas.finish_edit_stroke()
		_refresh_reachability()
	else:
		_clear_reachability()
	_issues_container.visible = _reachability_enabled
	_update_issues_caption()


func _toggle_palette_panel() -> void:
	_show_palette = not _show_palette
	_apply_editor_panels()


func _on_editor_viewport_resized() -> void:
	var compact := get_viewport_rect().size.x < COMPACT_LAYOUT_WIDTH
	if compact != _compact_layout:
		_compact_layout = compact
		_show_palette = true
	_apply_editor_panels()


func _update_brand_caption() -> void:
	if _brand_label == null:
		return
	var compact := get_viewport_rect().size.x < COMPACT_LAYOUT_WIDTH
	_brand_label.text = "DA" if compact else "DUNGEON /\nARCHITECT"
	_brand_label.custom_minimum_size.x = 44.0 if compact else 174.0


func _apply_editor_panels() -> void:
	if _palette_panel == null:
		return
	_update_brand_caption()
	var editing := not is_play_mode and not standalone_game
	_palette_panel.visible = editing and _show_palette
	_palette_toggle.visible = editing and _compact_layout
	var narrow := get_viewport_rect().size.x < 900
	_toolbar_space.visible = not narrow
	_generator_menu.text = "" if narrow else "Генератор"
	_palette_toggle.text = "" if narrow else "Объекты"
	_settings_menu.text = "" if _compact_layout else "Настройки"
	_layers_menu.text = "" if narrow else "Слои"
	_refresh_save_button_caption()
	_palette_toggle.set_pressed_no_signal(_show_palette)
	_fit_button.visible = editing
	_update_issues_caption()


func _open_settings() -> void:
	if is_play_mode or standalone_game or map_data == null:
		return
	_name_input.text = map_data.display_name
	_party_rules_panel.show_rules(map_data.metadata)
	_refresh_population_settings()
	_test_hero_panel.select_party(_test_party_ids)
	_console_check.set_pressed_no_signal(_log_open)
	if _developer_check != null:
		_developer_check.set_pressed_no_signal(DeveloperMode.is_enabled())
	_refresh_stats()
	_settings_tabs.current_tab = 0
	_show_settings_dialog()


func _ensure_generation_settings_panels() -> void:
	if not is_instance_valid(_population_settings_panel):
		var started := Time.get_ticks_usec()
		_population_settings_panel = EditorPopulationPanel.new()
		_population_settings_panel.name = "RandomPopulationSettings"
		_map_properties.add_child(_population_settings_panel)
		_population_settings_panel.configuration_applied.connect(_on_random_population_configuration_applied)
		_log_editor_perf("create population settings", started)
	if not is_instance_valid(_treasure_settings_panel):
		var started := Time.get_ticks_usec()
		_treasure_settings_panel = EditorTreasurePanel.new()
		_treasure_settings_panel.name = "RandomTreasureSettings"
		_map_properties.add_child(_treasure_settings_panel)
		_treasure_settings_panel.configuration_applied.connect(_on_random_treasure_configuration_applied)
		_log_editor_perf("create treasure settings", started)
	if not is_instance_valid(_trap_settings_panel):
		var started := Time.get_ticks_usec()
		_trap_settings_panel = EditorTrapPanel.new()
		_trap_settings_panel.name = "RandomTrapSettings"
		_map_properties.add_child(_trap_settings_panel)
		_trap_settings_panel.configuration_applied.connect(_on_random_trap_configuration_applied)
		_log_editor_perf("create trap settings", started)


func _refresh_population_settings() -> void:
	var started := Time.get_ticks_usec()
	_ensure_generation_settings_panels()
	_population_settings_source = map_data
	_population_settings_panel.show_configuration(map_data.random_population_configuration())
	_treasure_settings_panel.show_configuration(map_data.random_treasure_configuration())
	_trap_settings_panel.show_configuration(map_data.random_trap_configuration())
	_map_properties_scroll.scroll_vertical = 0
	_log_editor_perf("refresh generation settings total", started)


func _show_settings_dialog() -> void:
	var available := get_viewport_rect().size
	_settings_dialog.popup_centered_clamped(Vector2i(minf(900.0, available.x * 0.92), minf(650.0, available.y * 0.88)), 0.95)


func _on_settings_tab_changed(index: int) -> void:
	if _settings_tabs.get_tab_control(index) == _campaign_tab and map_data != null:
		_refresh_campaign_tab()


func _set_developer_mode(enabled: bool) -> void:
	if is_play_mode or standalone_game or not DeveloperMode.is_available():
		return
	if not enabled and not _official_source_path.is_empty():
		_flush_pending_map_edits()
		if is_dirty:
			_persist_current_map()
			if is_dirty:
				_developer_check.set_pressed_no_signal(DeveloperMode.is_enabled())
				return
	if not DeveloperMode.set_enabled(enabled):
		_developer_check.set_pressed_no_signal(DeveloperMode.is_enabled())
		_set_status("Не удалось сохранить режим разработчика")
		return
	_developer_check.set_pressed_no_signal(enabled)
	_canvas.developer_interaction_enabled = enabled
	if not enabled and not _official_source_path.is_empty():
		_set_map(DungeonMap.create_blank())
		_party_rules_panel.show_rules(map_data.metadata)
		_remember_last_map("")
	_close_developer_inventory()
	_developer_preview = null


func _on_test_party_selected(hero_ids: Array[String]) -> void:
	if hero_ids.is_empty() or hero_ids.size() > GameSession.MAX_PARTY_SIZE or PartyFormation.members(hero_ids).is_empty():
		return
	for hero_id in PartyFormation.members(hero_ids):
		if not HeroCatalog.has(hero_id):
			return
	var unique_ids: Dictionary = {}
	for hero_id in PartyFormation.members(hero_ids):
		if unique_ids.has(hero_id):
			return
		unique_ids[hero_id] = true
	_close_developer_inventory()
	_test_party_ids = hero_ids.duplicate()
	_developer_preview = null
	var config := ConfigFile.new()
	config.load(EDITOR_SETTINGS_PATH)
	config.set_value("editor", "test_party_ids", _test_party_ids)
	if config.save(EDITOR_SETTINGS_PATH) != OK:
		_set_status("Не удалось сохранить состав тестового отряда")


func _load_test_party_selection() -> void:
	if standalone_game:
		return
	var config := ConfigFile.new()
	if config.load(EDITOR_SETTINGS_PATH) != OK:
		return
	var saved_ids: Variant = ProgressSnapshotCodec.migrate_character_ids(config.get_value("editor", "test_party_ids", []), "hero_ids")
	var valid_ids: Array[String] = []
	if saved_ids is Array:
		for index in mini(saved_ids.size(), GameSession.MAX_PARTY_SIZE):
			var hero_id: String = str(saved_ids[index])
			valid_ids.append(hero_id if HeroCatalog.has(hero_id) and not valid_ids.has(hero_id) else "")
	if PartyFormation.members(valid_ids).is_empty():
		valid_ids.clear()
		var legacy_id: String = str(ProgressSnapshotCodec.migrate_character_ids(config.get_value("editor", "test_hero_id", HeroCatalog.DEFAULT_HERO_ID), "hero_id"))
		if HeroCatalog.has(legacy_id):
			valid_ids.append(legacy_id)
	if not valid_ids.is_empty():
		_test_party_ids = valid_ids


func _open_issues_dialog() -> void:
	if _reachability_enabled and not is_play_mode:
		_issues_dialog.popup_centered_clamped(Vector2i(470, 330))


func _update_issues_caption() -> void:
	if _issues_toggle == null:
		return
	_issues_toggle.visible = _reachability_enabled and not is_play_mode and not standalone_game
	var caption := "Замечания (%d)" % _current_issue_count
	_issues_toggle.text = "" if get_viewport_rect().size.x < 900 else caption
	_issues_toggle.tooltip_text = caption + ". Показать список диагностики"


func _focus_issue(cell: Vector2i, map_id: String = "") -> void:
	if map_data != null and not map_id.is_empty() and map_id != map_data.map_id:
		var path: String = OfficialCampaignLibrary.source_path(map_id) if not _official_source_path.is_empty() else _campaign_map_path(map_id)
		if not path.is_empty():
			_issues_dialog.hide()
			_confirm_if_dirty(func() -> void:
				_load_from_path_confirmed(path)
				if map_data.map_id == map_id:
					_canvas.center_on_cell(cell)
			)
		return
	if map_data != null and map_data.contains(cell.x, cell.y):
		_issues_dialog.hide()
		_canvas.center_on_cell(cell)


func _show_reachability_issues(result: Dictionary) -> void:
	var issues: Array[Dictionary] = DungeonDiagnostics.analyze(map_data, result)
	var scope: Dictionary = _sliding_plates_scope(map_data, _official_source_path)
	if scope["error"].is_empty():
		for issue in SlidingPlatesDiagnostics.scope_issues(map_data.map_id, scope["maps"], scope["campaigns"], map_data.map_id):
			if not issues.has(issue):
				issues.append(issue)
	elif map_data.has_sliding_plates_trigger():
		issues.append({"severity": "error", "message": scope["error"], "icon": "wall", "cell": map_data.find_entity_position(SlidingPlates.TRIGGER)})
	_current_issue_count = issues.size()
	_update_issues_caption()
	for child in _issues_list.get_children():
		_issues_list.remove_child(child)
		child.queue_free()
	if issues.is_empty():
		_issues_list.add_child(_label("✓ Проблем не обнаружено", 13, Color("#80ca9d")))
	for issue in issues:
		var severity: String = str(issue["severity"])
		var prefix := "✕ " if severity == "error" else ("⚠ " if severity == "warning" else "ⓘ ")
		var issue_map: String = str(issue.get("map_id", map_data.map_id))
		var message: String = str(issue["message"])
		if issue_map != map_data.map_id and scope["error"].is_empty():
			var other: DungeonMap = scope["maps"].get(issue_map) as DungeonMap
			if other != null:
				message = "%s (%s): %s" % [other.display_name, str(issue["cell"]), message]
		var item := _button(prefix + message, "Показать место на карте", func() -> void: _focus_issue(issue["cell"], issue_map))
		item.icon = TOOL_ICONS.get(str(issue["icon"]), TOOL_ICONS["hand"])
		item.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
		item.alignment = HORIZONTAL_ALIGNMENT_LEFT
		item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		item.add_theme_color_override("font_color", Color("#ff9e9e") if severity == "error" else (Color("#efcd8d") if severity == "warning" else Color("#b3ccdf")))
		_issues_list.add_child(item)


func _schedule_reachability_refresh() -> void:
	if _reachability_enabled and not is_play_mode and map_data != null:
		# Сгруппировать последовательные изменения при рисовании кистью.
		_reachability_refresh_timer.start()


func _refresh_reachability() -> void:
	if not _reachability_enabled or is_play_mode or map_data == null or _canvas == null:
		return
	var result: Dictionary = DungeonReachability.analyze(map_data)
	_issues_container.visible = true
	_canvas.reachability_result = result
	_canvas.queue_redraw()
	_show_reachability_issues(result)
	if not bool(result.get("has_spawn", false)):
		_set_status("Проверка пути: на карте нет точки старта.")
		return
	var certain: Dictionary = result["reachable"]
	var possible: Dictionary = result["possible"]
	var summary: String = "Проверка пути: %d доступно, ещё %d условно доступно (победы и скрытые сундуки)." % [certain.size(), maxi(possible.size() - certain.size(), 0)]
	if not bool(result["complete"]):
		summary += " Анализ ограничен по числу состояний: результат неполный."
	_set_status(summary)


func _clear_reachability() -> void:
	if _reachability_refresh_timer != null:
		_reachability_refresh_timer.stop()
	if _issues_container != null:
		_issues_container.visible = false
	if _issues_dialog != null:
		_issues_dialog.hide()
	_current_issue_count = 0
	_update_issues_caption()
	if _canvas != null:
		_canvas.reachability_result.clear()
		_canvas.queue_redraw()


func _register_editor_control(control: Control) -> void:
	_editor_controls.append(control)


func _set_map(new_map: DungeonMap, source_path: String = "") -> void:
	var started := Time.get_ticks_usec()
	_trap_source_map = null
	_reward_source_map = null
	_population_source_map = null
	_population_settings_source = null
	_official_source_path = source_path
	_name_autosave_timer.stop()
	_clear_save_feedback()
	_clear_reachability()
	_close_developer_inventory()
	_developer_preview = null
	map_data = new_map
	if _settings_dialog != null and _settings_dialog.visible:
		_refresh_population_settings()
	game_session = null
	is_play_mode = false
	_name_input.text = map_data.display_name
	_canvas.set_map(map_data)
	_schedule_reachability_refresh()
	_undo_stack.clear()
	_redo_stack.clear()
	_update_history_buttons()
	_set_tool(selected_tool)
	_refresh_stats()
	_update_mode_ui()
	is_dirty = false
	_log_editor_perf("set map %s (%d x %d)" % [map_data.map_id, map_data.width, map_data.height], started)


func _refresh_stats() -> void:
	_stats_label.text = "%d × %d клеток (только просмотр)" % [map_data.width, map_data.height]
	_update_hero_hud()


func _update_hero_hud() -> void:
	if _hero_hud != null:
		_hero_hud.set_session(game_session if is_play_mode else null)


func _on_party_status_info_requested(title: String, description: String) -> void:
	_touch_info.show_info(title, description)


func _flash_damage_events(events: Array[Dictionary]) -> void:
	for event in events:
		var member: HeroState = event.get("member") as HeroState
		var member_index: int = game_session.party_members().find(member)
		if member_index >= 0:
			_hero_hud.flash_hero(member_index)
		_canvas.flash_player_damage()


func _on_configurable_entity_tapped(kind: String, entity_id: String) -> void:
	match kind:
		"player_spawn":
			_open_developer_inventory()
		"door":
			_on_door_tapped(entity_id)
		"trap":
			_on_trap_tapped(entity_id)
		"stairs_down", "portal":
			_on_exit_tapped(entity_id)
		"chest":
			_on_chest_tapped(entity_id)
		"monster":
			_on_monster_tapped(entity_id)
		EnergySourceCatalog.ENTITY_TYPE:
			_on_energy_source_tapped(entity_id)
		"trigger":
			_on_trigger_tapped(entity_id)
		"message":
			for entity in map_data.entities:
				if str(entity.get("id", "")) == entity_id and str(entity.get("type", "")) == "message":
					_on_message_cell_tapped(Vector2i(int(entity["x"]), int(entity["y"])))
					return


func _on_message_cell_tapped(cell: Vector2i) -> void:
	if is_play_mode or map_data == null:
		return
	_canvas.finish_edit_stroke()
	var existing := map_data.message_at(cell.x, cell.y)
	var properties: Dictionary = existing.get("properties", {})
	var target_kind := ""
	for kind in ["monster", "door", "chest"]:
		for entity in map_data.entities_at(cell.x, cell.y):
			if str(entity.get("type", "")) == kind:
				target_kind = kind
				break
		if not target_kind.is_empty():
			break
	_message_popup.configure(cell, str(properties.get("text", "")), target_kind)
	_message_popup.popup_centered_clamped(Vector2i(540, 390), 0.9)


func _on_message_saved(cell: Vector2i, text: String) -> void:
	if is_play_mode:
		return
	var before := _canvas.capture_edit_state()
	if map_data.set_message_at(cell.x, cell.y, text):
		_on_canvas_edited()
		_on_edit_action_committed(before, _canvas.capture_edit_state())
		_canvas.queue_redraw()


func _on_message_removed(cell: Vector2i) -> void:
	_on_message_saved(cell, "")


func _on_energy_source_tapped(entity_id: String) -> void:
	if is_play_mode:
		return
	_canvas.finish_edit_stroke()
	for entity in map_data.entities:
		if entity["id"] == entity_id and entity["type"] == EnergySourceCatalog.ENTITY_TYPE:
			_energy_source_popup.configure(entity)
			_energy_source_popup.popup_centered_clamped(_energy_source_popup.preferred_size, 0.9)
			return


func _on_energy_source_configuration_changed(entity_id: String, settings: Dictionary) -> void:
	if is_play_mode:
		return
	var before := _canvas.capture_edit_state()
	if map_data.set_energy_source_configuration(entity_id, settings):
		_on_canvas_edited()
		_on_edit_action_committed(before, _canvas.capture_edit_state())
		_canvas.queue_redraw()


func _on_trigger_tapped(trigger_id: String) -> void:
	if is_play_mode:
		return
	_canvas.finish_edit_stroke()
	for entity in map_data.entities:
		if str(entity.get("id", "")) == trigger_id and str(entity.get("type", "")) == "trigger":
			var properties: Dictionary = entity.get("properties", {})
			_trigger_popup.configure(trigger_id, str(properties.get("event_id", "")))
			_trigger_popup.popup_centered_clamped(Vector2i(390, 220), 0.9)
			return


func _on_trigger_event_id_changed(trigger_id: String, event_id: String) -> void:
	if is_play_mode:
		return
	var before := _canvas.capture_edit_state()
	if map_data.set_trigger_event_id(trigger_id, event_id):
		_on_canvas_edited()
		_on_edit_action_committed(before, _canvas.capture_edit_state())
		_canvas.queue_redraw()


func _on_exit_tapped(entity_id: String) -> void:
	if is_play_mode:
		return
	_canvas.finish_edit_stroke()
	var selected_exit: Dictionary = {}
	for entity in map_data.entities:
		if str(entity.get("id", "")) == entity_id and DungeonMap.is_exit(entity):
			selected_exit = entity
			break
	if selected_exit.is_empty():
		return
	_linking_exit_id = entity_id
	_pending_campaign_destination_path = ""
	_campaign_add_mode = false
	_refresh_library()
	_load_dialog.title = "Переход на карту"
	_load_dialog.ok_button_text = "Связать"
	_library_actions.visible = false
	_campaign_link_actions.visible = _official_source_path.is_empty()
	_campaign_link_label.visible = true
	_refresh_campaign_link_library()
	_unlink_stairs_button.visible = true
	_stairs_reward_button.visible = str(selected_exit["type"]) == "stairs_down"
	var linked_id: String = DungeonMap.exit_target_id(selected_exit)
	var linked_map: DungeonMap = null
	for index in range(_load_paths.size()):
		var candidate: DungeonMap = _read_map(_load_paths[index])
		if candidate != null and candidate.map_id == linked_id:
			linked_map = candidate
			_load_list.select(index)
			break
	if not linked_id.is_empty():
		if linked_map == null:
			_set_status("Ошибка связи: карта %s отсутствует или не читается." % linked_id)
		elif not DungeonMap.valid_arrival_cell(linked_map, linked_map.find_entity_position("player_spawn")):
			_set_status("Ошибка связи: на карте «%s» недоступна точка появления героя." % linked_map.display_name)
	_load_dialog.present(Vector2i(720, 590), 0.9)


func _edit_stairs_reward() -> void:
	for entity in map_data.entities:
		if str(entity.get("id", "")) == _linking_exit_id and str(entity.get("type", "")) == "stairs_down":
			_load_dialog.hide()
			_ensure_chest_popup()
			_chest_popup.configure_exit(entity)
			_chest_popup.popup_centered_clamped(Vector2i(470, 530), 0.9)
			return


func _link_selected_exit() -> void:
	if _linking_exit_id.is_empty():
		return
	var path: String = _selected_library_path()
	if path.is_empty():
		return
	var destination: DungeonMap = _read_map(path)
	if not _valid_exit_destination(destination):
		return
	if not _official_source_path.is_empty():
		if OfficialCampaignLibrary.editable_source_id(path) != destination.map_id:
			return
		_apply_exit_link(destination)
		return
	if OfficialCampaignLibrary.is_packaged_path(path):
		return
	var maps: Dictionary = SavedMapLibrary.load_all(_maps_dir())
	var campaign: CampaignDefinition = _campaign_library.campaign_for_map(map_data.map_id, maps)
	if not _campaign_library.last_error.is_empty():
		_set_status(_campaign_library.last_error)
		return
	if campaign == null:
		_pending_campaign_destination_path = path
		_campaign_name_input.text = map_data.display_name
		_load_dialog.hide()
		_campaign_creation_dialog.present(Vector2i(490, 220), 0.9)
		_campaign_name_input.grab_focus()
		_campaign_name_input.select_all()
		return
	if not _campaign_library.attach_map(campaign.campaign_id, destination.map_id, maps):
		_set_status(_campaign_library.last_error)
		return
	_apply_exit_link(destination)


func _valid_exit_destination(destination: DungeonMap) -> bool:
	if destination == null or destination.map_id.is_empty():
		_set_status("Не удалось прочитать выбранное подземелье.")
		return false
	if not DungeonMap.valid_arrival_cell(destination, destination.find_entity_position("player_spawn")):
		_set_status("На целевой карте нужна свободная точка старта героя.")
		return false
	return true


func _confirm_campaign_creation() -> void:
	if map_data == null or _pending_campaign_destination_path.is_empty() or _linking_exit_id.is_empty() or is_play_mode:
		_cancel_campaign_creation()
		return
	var exit_exists: bool = false
	for entity in map_data.entities:
		if str(entity.get("id", "")) == _linking_exit_id and DungeonMap.is_exit(entity):
			exit_exists = true
			break
	if not exit_exists:
		_cancel_campaign_creation()
		return
	var name: String = _campaign_name_input.text.strip_edges()
	if name.is_empty():
		_set_status("Укажи название кампании.")
		return
	var destination: DungeonMap = _read_map(_pending_campaign_destination_path)
	if not _valid_exit_destination(destination):
		_cancel_campaign_creation()
		return
	_flush_pending_map_edits()
	_persist_current_map()
	var maps: Dictionary = SavedMapLibrary.load_all(_maps_dir())
	if is_dirty or not maps.has(map_data.map_id):
		_set_status("Сначала необходимо сохранить текущую карту.")
		return
	var campaign: CampaignDefinition = _campaign_library.campaign_for_map(map_data.map_id, maps)
	if not _campaign_library.last_error.is_empty():
		_set_status(_campaign_library.last_error)
		return
	if campaign == null:
		campaign = _campaign_library.create_campaign(name, map_data.map_id, maps)
		if campaign == null:
			_set_status(_campaign_library.last_error)
			return
	var selected_path: String = _pending_campaign_destination_path
	var exit_id: String = _linking_exit_id
	_pending_campaign_destination_path = ""
	_campaign_creation_dialog.hide()
	_on_exit_tapped(exit_id)
	_show_campaign_add_map()
	var index: int = _load_paths.find(selected_path)
	if index >= 0:
		_load_list.select(index)


func _cancel_campaign_creation() -> void:
	_pending_campaign_destination_path = ""
	_linking_exit_id = ""


func _cancel_exit_link_selection() -> void:
	_pending_campaign_destination_path = ""
	_linking_exit_id = ""
	_campaign_add_mode = false


func _apply_exit_link(destination: DungeonMap) -> void:
	var campaign: CampaignDefinition
	if not _official_source_path.is_empty():
		if DeveloperMode.is_enabled():
			campaign = OfficialCampaignLibrary.source_campaign(map_data.map_id)
	else:
		var maps: Dictionary = SavedMapLibrary.load_all(_maps_dir())
		campaign = _campaign_library.campaign_for_map(map_data.map_id, maps)
		if not _campaign_library.last_error.is_empty():
			campaign = null
	if campaign == null or not campaign.map_ids.has(destination.map_id):
		_set_status("Переход разрешён только между картами одной кампании.")
		return
	var proposed: DungeonMap = DungeonMap.from_dict(map_data.to_dict().duplicate(true))
	if proposed != null and proposed.set_exit_target(_linking_exit_id, destination.map_id):
		var duplicate: String = _sliding_plates_candidate_error(proposed, _official_source_path)
		if not duplicate.is_empty():
			_on_placement_rejected(duplicate)
			return
	var before: Dictionary = _canvas.capture_edit_state()
	if map_data.set_exit_target(_linking_exit_id, destination.map_id):
		_on_canvas_edited()
		_on_edit_action_committed(before, _canvas.capture_edit_state())
		_canvas.queue_redraw()
	_set_status("Переход ведёт в «%s»." % destination.display_name)
	_linking_exit_id = ""
	_load_dialog.hide()


func _unlink_selected_exit() -> void:
	if _linking_exit_id.is_empty():
		return
	var before: Dictionary = _canvas.capture_edit_state()
	if map_data.set_exit_target(_linking_exit_id, ""):
		_on_canvas_edited()
		_on_edit_action_committed(before, _canvas.capture_edit_state())
		_canvas.queue_redraw()
	_linking_exit_id = ""
	_load_dialog.hide()


func _find_linked_map(map_id: String) -> DungeonMap:
	if _is_adventure_game():
		return null
	if standalone_game:
		return SavedMapLibrary.load_for_game(_progress_maps_directory).get(map_id) as DungeonMap
	if not _official_source_path.is_empty():
		var campaign: CampaignDefinition = OfficialCampaignLibrary.source_campaign(map_data.map_id)
		if campaign != null and campaign.map_ids.has(map_id):
			return _read_map(OfficialCampaignLibrary.source_path(map_id))
		return null
	# Не полагаемся на имя файла: карта идентифицируется полем id внутри JSON.
	var folder := DirAccess.open(_maps_dir())
	if folder == null:
		return null
	for filename in folder.get_files():
		if not filename.ends_with(".json"):
			continue
		var candidate := _read_map(_maps_dir().path_join(filename))
		if candidate != null and candidate.map_id == map_id:
			return candidate
	return null


func _on_door_tapped(door_id: String) -> void:
	if is_play_mode:
		return
	_canvas.finish_edit_stroke()
	for entity in map_data.entities:
		if str(entity.get("id", "")) == door_id and str(entity.get("type", "")) == "door":
			var attachment: Variant = entity.get("properties", {}).get("trap", {})
			if not attachment is Dictionary:
				attachment = {}
			_door_popup.configure(door_id, LockCatalog.required_key(entity), DungeonMap.door_trap_id(entity), str(attachment.get("message", "")), TrapCatalog.settings(entity), DungeonMap.is_secret_door(entity), DungeonMap.secret_difficulty(entity), map_data.can_place_secret_door(Vector2i(entity["x"], entity["y"]), door_id))
			_door_popup.popup_centered_clamped(_door_popup.preferred_size, 0.9)
			return


func _on_door_configuration_changed(door_id: String, lock_id: String, trap_message: String, remove_trap: bool, settings: Dictionary = {}) -> void:
	if is_play_mode:
		return
	var before := _canvas.capture_edit_state()
	var changed: bool = false
	if settings.has("secret"):
		changed = map_data.set_door_secret(door_id, bool(settings["secret"]), int(settings.get("secret_difficulty", DungeonMap.DEFAULT_SECRET_DIFFICULTY)))
	changed = map_data.set_door_lock(door_id, lock_id) or changed
	if remove_trap:
		changed = map_data.remove_door_trap(door_id) or changed
	else:
		changed = map_data.set_door_trap_message(door_id, trap_message) or changed
		if not settings.is_empty():
			changed = map_data.set_trap_configuration(door_id, settings) or changed
	if changed:
		_on_canvas_edited()
		_on_edit_action_committed(before, _canvas.capture_edit_state())
		_canvas.queue_redraw()


func _on_trap_tapped(entity_id: String) -> void:
	if is_play_mode or map_data == null:
		return
	_canvas.finish_edit_stroke()
	for entity in map_data.entities:
		if str(entity.get("id", "")) == entity_id and str(entity.get("type", "")) == "trap" and TrapCatalog.from_entity(entity) != null:
			_trap_popup.configure(entity)
			_trap_popup.popup_centered_clamped(_trap_popup.preferred_size, 0.9)
			return


func _on_trap_configuration_changed(entity_id: String, settings: Dictionary) -> void:
	if is_play_mode or map_data == null:
		return
	var before: Dictionary = _canvas.capture_edit_state()
	if map_data.set_trap_configuration(entity_id, settings):
		_on_canvas_edited()
		_on_edit_action_committed(before, _canvas.capture_edit_state())
		_canvas.queue_redraw()


func _on_chest_tapped(chest_id: String) -> void:
	if is_play_mode:
		return
	_canvas.finish_edit_stroke()
	for entity in map_data.entities:
		if str(entity.get("id", "")) == chest_id and str(entity.get("type", "")) == "chest":
			_ensure_chest_popup()
			_chest_popup.configure(chest_id, DungeonMap.chest_contents(entity), DungeonMap.chest_gold_amount(entity), false, DungeonMap.chest_is_random(entity), bool(entity.get("properties", {}).get("hidden", false)), DungeonMap.chest_item_quantities(entity), [], entity)
			_chest_popup.popup_centered_clamped(Vector2i(470, 530), 0.9)
			return


func _on_chest_contents_changed(chest_id: String, contents: Array[String], gold_amount: int, random_mode: bool, hidden: bool, quantities: Dictionary, reward_level: int = 1) -> void:
	if is_play_mode:
		return
	var before := _canvas.capture_edit_state()
	var changed: bool = map_data.set_chest_contents(chest_id, contents, gold_amount, random_mode, hidden, quantities)
	changed = map_data.set_loot_level(chest_id, reward_level) or changed
	if changed:
		_on_canvas_edited()
		_on_edit_action_committed(before, _canvas.capture_edit_state())
		_canvas.queue_redraw()


func _on_monster_tapped(monster_entity_id: String) -> void:
	if is_play_mode:
		return
	_canvas.finish_edit_stroke()
	for entity in map_data.entities:
		if str(entity.get("id", "")) == monster_entity_id and str(entity.get("type", "")) == "monster":
			_ensure_monster_loot_popup()
			_monster_loot_popup.configure(monster_entity_id, DungeonMap.monster_loot_contents(entity), DungeonMap.monster_gold_amount(entity), true, DungeonMap.monster_loot_is_random(entity), bool(entity.get("properties", {}).get("hidden", false)), DungeonMap.monster_item_quantities(entity), DungeonMap.monster_party_slots(entity), entity)
			_monster_loot_popup.popup_centered_clamped(Vector2i(470, 630), 0.9)
			return


func _on_monster_configuration_changed(monster_entity_id: String, party: Array[String], contents: Array[String], gold_amount: int, random_mode: bool, hidden: bool, quantities: Dictionary, reward_level: int = 1) -> void:
	if is_play_mode or not DungeonMap.valid_monster_party(PartyFormation.members(party)):
		return
	var before := _canvas.capture_edit_state()
	var changed: bool = map_data.set_monster_party(monster_entity_id, party)
	changed = map_data.set_monster_loot(monster_entity_id, contents, gold_amount, random_mode, hidden, quantities) or changed
	changed = map_data.set_loot_level(monster_entity_id, reward_level) or changed
	if changed:
		_on_canvas_edited()
		_on_edit_action_committed(before, _canvas.capture_edit_state())
		_canvas.queue_redraw()


func _on_tool_button_pressed(button: Button, kind: String) -> void:
	if _touch_info.consume_long_press(button):
		return
	if TerrainStyleCatalog.DEFAULT_IDS.has(kind):
		if not is_play_mode:
			var menu := _ensure_terrain_style_menu(kind)
			for index in range(menu.item_count):
				menu.set_item_checked(index, menu.get_item_metadata(index) == _canvas.terrain_brush_style(kind))
			menu.reset_size()
			menu.position = Vector2i(button.get_screen_position() + Vector2(0, button.size.y))
			menu.popup()
		return
	if kind == SlidingPlates.TOOL:
		if not is_play_mode and _sliding_plates_menu != null:
			_sliding_plates_menu.reset_size()
			_sliding_plates_menu.position = Vector2i(button.get_screen_position() + Vector2(0, button.size.y))
			_sliding_plates_menu.popup()
		return
	_set_tool(kind)


func _on_sliding_plates_tool_selected(id: int) -> void:
	if is_play_mode:
		return
	if id == 0:
		_set_tool(SlidingPlates.TRIGGER)
	elif id == 1:
		_set_tool(SlidingPlates.WALLS_TOOL)


func _sliding_plates_scope(candidate: DungeonMap, source_path: String = "") -> Dictionary:
	var maps: Dictionary = {}
	var campaigns: Dictionary = {}
	if OfficialCampaignLibrary.is_packaged_path(source_path):
		var official: CampaignDefinition = OfficialCampaignLibrary.source_campaign(candidate.map_id)
		if official == null:
			return {"error": "Не удалось проверить состав официальной кампании."}
		for map_id in official.map_ids:
			if map_id == candidate.map_id:
				continue
			var other: DungeonMap = _read_map(OfficialCampaignLibrary.source_path(map_id))
			if other == null:
				return {"error": "Не удалось проверить этаж %s." % map_id}
			maps[map_id] = other
		campaigns[official.campaign_id] = official
	else:
		maps = SavedMapLibrary.load_all(_maps_dir())
		maps[candidate.map_id] = candidate
		campaigns = _campaign_library.load_all(maps)
		if not _campaign_library.last_error.is_empty():
			return {"error": _campaign_library.last_error, "maps": maps, "campaigns": {}}
	maps[candidate.map_id] = candidate
	return {"error": "", "maps": maps, "campaigns": campaigns}


func _sliding_plates_scope_error() -> String:
	if map_data == null:
		return SlidingPlates.CELL_ERROR
	var scope: Dictionary = _sliding_plates_scope(map_data, _official_source_path)
	if not scope["error"].is_empty():
		return scope["error"]
	var ids: Array[String] = SlidingPlatesDiagnostics.scope_ids(map_data.map_id, scope["maps"], scope["campaigns"])
	return SlidingPlates.DUPLICATE_ERROR if DungeonMap.other_floor_has_sliding_plates(map_data.map_id, scope["maps"], ids) else ""


func _sliding_plates_candidate_error(candidate: DungeonMap, source_path: String = "") -> String:
	var scope: Dictionary = _sliding_plates_scope(candidate, source_path)
	if not scope["error"].is_empty():
		if candidate.has_sliding_plates_trigger() or OfficialCampaignLibrary.is_packaged_path(source_path):
			return scope["error"]
		var known_maps: Dictionary = scope.get("maps", {})
		var known_ids: Array[String] = SlidingPlatesDiagnostics.scope_ids(candidate.map_id, known_maps, {})
		return scope["error"] if DungeonMap.other_floor_has_sliding_plates(candidate.map_id, known_maps, known_ids) else ""
	var ids: Array[String] = SlidingPlatesDiagnostics.scope_ids(candidate.map_id, scope["maps"], scope["campaigns"])
	return SlidingPlatesDiagnostics.duplicate_error(ids, scope["maps"])


func _sliding_plates_history_error(state: Dictionary) -> String:
	var raw: Dictionary = map_data.to_dict().duplicate(true)
	raw["terrain"] = state["terrain"]
	raw["entities"] = state["entities"]
	raw["monster_no_wander_cells"] = state.get("monster_no_wander_cells", [])
	raw["terrain_styles"] = state.get("terrain_styles", [])
	var candidate: DungeonMap = DungeonMap.from_dict(raw)
	return SlidingPlates.CELL_ERROR if candidate == null else _sliding_plates_candidate_error(candidate, _official_source_path)


func _set_tool(kind: String) -> void:
	selected_tool = kind
	_canvas.set_selected_tool(kind)
	for key in _palette_buttons.keys():
		var button: Button = _palette_buttons[key]
		var active: bool = key == kind or (key == SlidingPlates.TOOL and kind in [SlidingPlates.TRIGGER, SlidingPlates.WALLS_TOOL])
		if key == SlidingPlates.TOOL:
			var art: Texture2D = SlidingPlates.ICON_ART
			if kind == SlidingPlates.TRIGGER:
				art = SlidingPlates.TRIGGER_PLATE_ART
			elif kind == SlidingPlates.WALLS_TOOL:
				art = SlidingPlates.WALLS_TOOL_ART
			button.icon = FramedIcon.compose(art)
		var style := StyleBoxFlat.new()
		style.bg_color = Color("#476b74") if active else Color("#2a3a48")
		style.border_width_left = 3 if active else 1
		style.border_width_top = 1
		style.border_width_right = 1
		style.border_width_bottom = 1
		style.border_color = Color("#e8c58a") if active else Color("#44525d")
		style.corner_radius_top_left = 6
		style.corner_radius_bottom_left = 6
		style.corner_radius_top_right = 6
		style.corner_radius_bottom_right = 6
		style.content_margin_left = 6
		style.content_margin_top = 6
		style.content_margin_right = 6
		style.content_margin_bottom = 6
		button.add_theme_stylebox_override("normal", style)
		button.add_theme_stylebox_override("hover", style)
		button.add_theme_stylebox_override("pressed", style)
		button.modulate = Color(1, 1, 1, 1) if not is_play_mode else Color(1, 1, 1, 0.55)


func _on_move_selection_changed(description: String) -> void:
	if description.is_empty():
		_set_status("Захват отменён.")
	else:
		_set_status("Захвачено: %s. Тапни по новой клетке или по исходной для отмены." % description)


func _on_move_failed() -> void:
	_set_status("Перенос невозможен: целевая клетка занята или не подходит.")


func _on_placement_rejected(message: String) -> void:
	_set_status(message)
	_game_notice.show()
	_game_notice.show_message(message)


func _toggle_grid(value: bool) -> void:
	_canvas.show_grid = value
	var popup := _layers_menu.get_popup()
	popup.set_item_checked(popup.get_item_index(VIEW_GRID), value)
	_canvas.queue_redraw()


func _fit_map() -> void:
	_canvas.fit_to_view()


func _generate_map_name() -> void:
	if is_play_mode or map_data == null:
		return
	var new_name := DungeonMap.random_display_name(map_data.display_name)
	_name_input.text = new_name
	_on_name_changed(new_name)
	_flush_name_autosave()


func _on_random_population_configuration_applied(enabled: bool, parameters: DungeonPopulationParameters) -> void:
	if is_play_mode or standalone_game or map_data == null or map_data != _population_settings_source or not _settings_dialog.visible:
		return
	_canvas.finish_edit_stroke()
	if map_data.set_random_population_configuration(enabled, parameters):
		_autosave_map()


func _on_random_treasure_configuration_applied(enabled: bool, parameters: DungeonTreasureParameters, distribution_id: String, source_ids: Array[String]) -> void:
	if is_play_mode or standalone_game or map_data == null or map_data != _population_settings_source or not _settings_dialog.visible:
		return
	_canvas.finish_edit_stroke()
	if map_data.set_random_treasure_configuration(enabled, parameters, distribution_id, source_ids):
		_autosave_map()


func _on_random_trap_configuration_applied(enabled: bool, parameters: DungeonTrapParameters) -> void:
	if is_play_mode or standalone_game or map_data == null or map_data != _population_settings_source or not _settings_dialog.visible:
		return
	_canvas.finish_edit_stroke()
	if map_data.set_random_trap_configuration(enabled, parameters):
		_autosave_map()


func _on_party_rules_applied(metadata: Dictionary) -> void:
	if is_play_mode or standalone_game or map_data == null:
		return
	_canvas.finish_edit_stroke()
	if metadata.has(HeroPartyRules.METADATA_KEY):
		map_data.metadata[HeroPartyRules.METADATA_KEY] = metadata[HeroPartyRules.METADATA_KEY]
	else:
		map_data.metadata.erase(HeroPartyRules.METADATA_KEY)
	_autosave_map()


func _on_name_changed(value: String) -> void:
	if is_play_mode or standalone_game or map_data == null or map_data.display_name == value:
		return
	map_data.display_name = value
	_mark_dirty()
	_name_autosave_timer.start()


func _on_name_autosave_timeout() -> void:
	if _canvas.has_edit_stroke():
		_name_autosave_timer.start()
		return
	_autosave_map()


func _flush_name_autosave() -> void:
	if _name_autosave_timer != null and not _name_autosave_timer.is_stopped() and not _canvas.has_edit_stroke():
		_autosave_map()


func _flush_pending_map_edits() -> void:
	if is_play_mode or standalone_game or map_data == null:
		return
	_canvas.finish_edit_stroke()
	_flush_name_autosave()


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT] and is_node_ready():
		_clear_held_movement()
		save_before_exit()


func save_before_exit() -> bool:
	if not standalone_game:
		_flush_pending_map_edits()
		return true
	if not is_play_mode or game_session == null:
		return true
	if game_session.is_party_defeated() and not _is_adventure_game():
		return true
	if game_session.has_pending_encounter() and game_session.active_combat == null:
		var result := GameActionResolver.monster_encounter(game_session)
		_present_action_result(game_session, result)
	if game_session._autosave == null:
		if game_session.has_pending_arrival():
			game_session._checkpoint_after_arrival = true
		var maps := SavedMapLibrary.load_for_game(_progress_maps_directory)
		if not _progress_save_store.save_game(game_session, maps):
			_on_autosave_failed(_progress_save_store.last_error)
			_ensure_game_system_menu()
			_game_system_menu.show_save_error(_progress_save_store.last_error)
			return false
		game_session.enable_autosave(_progress_save_store, maps, true)
		game_session.autosave_failed.connect(_on_autosave_failed)
	if not game_session.flush_autosave():
		var message := game_session._autosave.last_error
		if message.is_empty():
			message = "Сохранение сейчас недоступно."
		_ensure_game_system_menu()
		_game_system_menu.show_save_error(message)
		if is_instance_valid(_victory_view):
			_victory_view.show_expedition_error(message)
		_game_notice.show_message(message)
		return false
	return true


func _on_edit_action_committed(before: Dictionary, after: Dictionary) -> void:
	if is_play_mode or before == after:
		return
	_undo_stack.append({"before": before, "after": after})
	if _undo_stack.size() > HISTORY_LIMIT:
		_undo_stack.pop_front()
	_redo_stack.clear()
	_update_history_buttons()
	_autosave_map()


func _undo_edit() -> void:
	if is_play_mode:
		return
	_canvas.finish_edit_stroke()
	if _undo_stack.is_empty():
		return
	var action: Dictionary = _undo_stack.back()
	var duplicate: String = _sliding_plates_history_error(action["before"])
	if not duplicate.is_empty():
		_on_placement_rejected(duplicate)
		return
	_undo_stack.pop_back()
	_canvas.restore_edit_state(action["before"])
	_redo_stack.append(action)
	_update_history_buttons()
	_on_canvas_edited()
	_set_status("Действие отменено")
	_autosave_map()


func _redo_edit() -> void:
	if is_play_mode:
		return
	_canvas.finish_edit_stroke()
	if _redo_stack.is_empty():
		return
	var action: Dictionary = _redo_stack.back()
	var duplicate: String = _sliding_plates_history_error(action["after"])
	if not duplicate.is_empty():
		_on_placement_rejected(duplicate)
		return
	_redo_stack.pop_back()
	_canvas.restore_edit_state(action["after"])
	_undo_stack.append(action)
	_update_history_buttons()
	_on_canvas_edited()
	_set_status("Действие повторено")
	_autosave_map()


func _update_history_buttons() -> void:
	_undo_button.disabled = is_play_mode or _undo_stack.is_empty()
	_redo_button.disabled = is_play_mode or _redo_stack.is_empty()


func _on_canvas_edited() -> void:
	_mark_dirty()
	_refresh_stats()


func _mark_dirty() -> void:
	if is_play_mode:
		return
	_clear_save_feedback()
	_schedule_reachability_refresh()
	is_dirty = true


func _set_status(message: String) -> void:
	if _last_log_message == message:
		return
	_last_log_message = message
	if _log_console != null:
		_log_console.append_text("[%s] %s\n" % [Time.get_time_string_from_system(), message])


## Боевые события не проходят через _set_status: одинаковые удары не
## должны исчезать из журнала из-за дедупликации строк состояния.
func _append_combat_log(message: String) -> void:
	if _log_console == null or message.is_empty():
		return
	_log_console.append_text("[%s] %s\n" % [Time.get_time_string_from_system(), message])


func _log_generation_report() -> void:
	if standalone_game or game_session == null or not game_session.is_editor_test or _log_console == null:
		return
	var floor_id := game_session.map_data.map_id
	if _logged_generation_floors.has(floor_id):
		return
	var report := game_session.generation_report(floor_id)
	if report.is_empty():
		return
	_logged_generation_floors[floor_id] = true
	var stages: Dictionary = report.stages
	report.erase("stages")
	_log_console.add_text("Генерация: %s, seed %s\n" % [floor_id, report.run_seed])
	var monsters: Dictionary = stages.monsters
	var rewards: Dictionary = stages.rewards
	var traps: Dictionary = stages.traps
	_log_console.add_text("Добавлено: встречи %d, награды %d, ловушки %d\n" % [monsters.placed_count, rewards.placed_count, traps.placed_count])
	if traps.status == "ok":
		var details: Dictionary = traps.details
		_log_console.add_text("Плотность %.1f%% (%d/%d клеток), нагрузка боя %.3f, ловушек %.3f, суммарная %.3f\n" % [
			details.density * 100.0, details.trapped_eligible_cells, details.eligible_cells,
			traps.budget.combat_cost, traps.budget.trap_cost, traps.combined_cost])
	_log_console.add_text(JSON.stringify(report, "", true, true) + "\n")
	for stage_id in ["monsters", "rewards", "traps"]:
		_log_console.add_text("%s: %s\n" % [stage_id, JSON.stringify(stages.get(stage_id, {}), "", true, true)])


func _on_console_visibility_changed(opened: bool) -> void:
	_log_open = opened
	var config := ConfigFile.new()
	config.load(EDITOR_SETTINGS_PATH)
	config.set_value("interface", "show_console", opened)
	config.save(EDITOR_SETTINGS_PATH)
	if _console_check != null:
		_console_check.set_pressed_no_signal(opened)
	if _game_system_menu != null:
		_game_system_menu.sync_console(opened)


func _set_console_from_game_menu(enabled: bool) -> void:
	_floating_console.set_open(enabled)


func _request_traps() -> void:
	if is_play_mode or standalone_game or map_data == null:
		return
	if _trap_generation_popup == null:
		_trap_generation_popup = DungeonTrapPopup.new()
		add_child(_trap_generation_popup)
		_trap_generation_popup.draft_confirmed.connect(_on_trap_draft_confirmed)
		_trap_generation_popup.popup_hide.connect(_on_trap_popup_hidden)
	if _trap_generation_popup.visible:
		return
	_flush_pending_map_edits()
	_trap_source_map = map_data
	_trap_source_shifted = map_data.sliding_plates_is_shifted()
	_trap_generation_popup.open(map_data, _trap_source_is_current)


func _on_trap_popup_hidden() -> void:
	_trap_source_map = null


func _trap_source_is_current(source_state: Dictionary) -> bool:
	return is_instance_valid(_trap_generation_popup) and _trap_generation_popup.visible and not is_play_mode and not standalone_game and map_data != null and map_data == _trap_source_map and map_data.sliding_plates_is_shifted() == _trap_source_shifted and not _canvas.has_edit_stroke() and map_data.to_dict() == source_state


func _on_trap_draft_confirmed(source_state: Dictionary, parameters: DungeonTrapParameters, draft: Dictionary, replace_editor: bool) -> void:
	var current := _trap_source_is_current(source_state)
	_trap_source_map = null
	if not current:
		return
	var validation := DungeonTrapGenerationService.validate_draft(map_data, parameters, draft, null, DungeonHeroForecast.PROFILE, [], [], null, replace_editor)
	if not validation.ok:
		_set_status("Не удалось применить расстановку: %s" % validation.error)
		return
	var result := DungeonTrapGenerationService.materialize_draft(map_data, draft)
	if result == null:
		_set_status("Не удалось применить расстановку")
		return
	var before := _canvas.capture_edit_state()
	var after := before.duplicate(true)
	after.entities = result.entities.duplicate(true)
	if before != after:
		_canvas.restore_edit_state(after)
		_on_canvas_edited()
		_on_edit_action_committed(before, after)
	trap_draft_confirmed.emit(source_state, parameters, draft, replace_editor)


func _request_rewards() -> void:
	if is_play_mode or standalone_game or map_data == null:
		return
	if _reward_popup == null:
		_reward_popup = DungeonRewardPopup.new()
		add_child(_reward_popup)
		_reward_popup.draft_confirmed.connect(_on_reward_draft_confirmed)
	if _reward_popup.visible:
		return
	_flush_pending_map_edits()
	_reward_source_map = map_data
	_reward_source_shifted = map_data.sliding_plates_is_shifted()
	_reward_popup.open(map_data, _reward_source_is_current)


func _reward_source_is_current(source_state: Dictionary) -> bool:
	return not is_play_mode and not standalone_game and map_data != null and map_data == _reward_source_map and map_data.sliding_plates_is_shifted() == _reward_source_shifted and not _canvas.has_edit_stroke() and map_data.to_dict() == source_state


func _on_reward_draft_confirmed(source_state: Dictionary, parameters: DungeonTreasureParameters, draft: Dictionary, replace_editor: bool) -> void:
	var current := _reward_source_is_current(source_state)
	_reward_source_map = null
	if not current:
		return
	var raw_sources: Variant = draft.get("source_ids")
	if not raw_sources is Array or raw_sources.any(func(id: Variant) -> bool: return not id is String):
		return
	var source_ids: Array[String] = []
	source_ids.assign(raw_sources)
	var validation := DungeonRewardService.validate_draft(map_data, parameters, draft, replace_editor, str(draft.get("population_profile_id", "")), str(draft.get("distribution_id", "")), null, DungeonHeroForecast.PROFILE, [], [], null, {}, source_ids)
	if not validation.ok:
		_set_status("Не удалось применить наполнение: %s" % validation.error)
		return
	var before := _canvas.capture_edit_state()
	var after := before.duplicate(true)
	var replaced := {}
	for id: String in draft.replace_ids:
		replaced[id] = true
	var entities: Array = after.entities.filter(func(entity: Dictionary) -> bool: return not (DungeonRewardSourceOrigin.is_replaceable(entity) and replaced.has(entity.id)))
	for placement: Dictionary in draft.placements:
		entities.append(DungeonRewardPayload.placement_entity(placement))
	after.entities = entities
	if before != after:
		_canvas.restore_edit_state(after)
		_on_canvas_edited()
		_on_edit_action_committed(before, after)
	reward_draft_confirmed.emit(source_state, parameters, draft, replace_editor)


func _request_population() -> void:
	if is_play_mode or standalone_game or map_data == null:
		return
	if _population_popup == null:
		_population_popup = DungeonPopulationPopup.new()
		add_child(_population_popup)
		_population_popup.draft_confirmed.connect(_on_population_draft_confirmed)
	if _population_popup.visible:
		return
	_flush_pending_map_edits()
	_population_source_map = map_data
	_population_popup.open(map_data, _population_source_is_current)


func _population_source_is_current(source_state: Dictionary) -> bool:
	return not is_play_mode and not standalone_game and map_data != null and map_data == _population_source_map and not _canvas.has_edit_stroke() and map_data.to_dict() == source_state


func _on_population_draft_confirmed(source_state: Dictionary, parameters: DungeonPopulationParameters, draft: Dictionary, replace_editor: bool) -> void:
	var current := _population_source_is_current(source_state)
	_population_source_map = null
	if not current:
		return
	var validation := DungeonPopulationService.validate_draft(map_data, parameters, draft, replace_editor)
	if not validation["ok"]:
		_set_status("Не удалось применить расстановку: %s" % validation["error"])
		return
	var before := _canvas.capture_edit_state()
	var after := before.duplicate(true)
	var replaced := {}
	for id: String in draft["replace_ids"]:
		replaced[id] = true
	var entities: Array = after["entities"].filter(func(entity: Dictionary) -> bool: return not (MonsterPopulationOrigin.is_replaceable(entity) and replaced.has(entity["id"])))
	for encounter: Dictionary in draft["encounters"]:
		var cell: Vector2i = encounter["cell"]
		var party: Array[String] = []
		party.assign(encounter["party"])
		entities.append({"id": encounter["id"], "type": "monster", "x": cell.x, "y": cell.y, "properties": DungeonMap.monster_spawn_properties(party, MonsterPopulationOrigin.EDITOR)})
	after["entities"] = entities
	if before != after:
		_canvas.restore_edit_state(after)
		_on_canvas_edited()
		_on_edit_action_committed(before, after)
	population_draft_confirmed.emit(source_state, parameters, draft, replace_editor)


func _request_generation() -> void:
	if is_play_mode or standalone_game:
		return
	if _generation_popup == null:
		_generation_popup = DungeonGenerationPopup.new()
		add_child(_generation_popup)
		_generation_popup.creation_requested.connect(_on_generated_map_requested)
		_generation_popup.discard_confirmed.connect(_create_generated_map)
	_generation_popup.open()


func _on_generated_map_requested(draft: DungeonGenerationDraft) -> void:
	if not _can_create_generated_map(draft):
		return
	_flush_pending_map_edits()
	if is_dirty:
		_generation_popup.confirm_discard(_unsaved_dialog)
	else:
		_create_generated_map(draft)


func _can_create_generated_map(draft: DungeonGenerationDraft) -> bool:
	return not is_play_mode and not standalone_game and map_data != null and is_instance_valid(_generation_popup) and _generation_popup.has_draft(draft)


func _create_generated_map(draft: DungeonGenerationDraft) -> void:
	if not _can_create_generated_map(draft):
		return
	var validation := DungeonGenerationValidator.validate(draft)
	if not validation["ok"]:
		_generation_popup.show_creation_error(validation["message"])
		return
	if OfficialCampaignLibrary.is_packaged_path(_maps_dir()) or not _ensure_maps_dir():
		_generation_popup.show_creation_error("Не удалось создать папку карт.")
		return
	var map_id := _allocate_generated_map_id()
	if map_id.is_empty():
		_generation_popup.show_creation_error("Не удалось выделить уникальный идентификатор карты.")
		return
	var raw := draft.map_data.to_dict().duplicate(true)
	raw["id"] = map_id
	raw["name"] = DungeonMap.random_display_name()
	raw["metadata"][DungeonGenerationParameters.METADATA_KEY] = draft.parameters.to_dict()
	var candidate := DungeonMap.from_dict(raw)
	if candidate == null:
		_generation_popup.show_creation_error("Не удалось подготовить новую карту.")
		return
	var path := _maps_dir().path_join(map_id + ".json")
	if not _write_map_data(candidate, path, true):
		_generation_popup.show_creation_error("Не удалось записать новую карту.")
		return
	_generation_popup.hide()
	_set_map(candidate)
	_remember_last_map(candidate.map_id)
	_set_status("Создан случайный лабиринт: " + candidate.display_name)


func _allocate_generated_map_id() -> String:
	var existing := SavedMapLibrary.load_all(_maps_dir())
	var crypto := Crypto.new()
	for attempt in range(8):
		var bytes := crypto.generate_random_bytes(16)
		if bytes.size() != 16:
			return ""
		var map_id := "map_" + bytes.hex_encode()
		if map_id != map_data.map_id and not existing.has(map_id) and OfficialCampaignLibrary.source_campaign(map_id) == null:
			var path := _maps_dir().path_join(map_id + ".json")
			if not _map_path_occupied(path) and not _map_path_occupied(path + ".tmp") and not _map_path_occupied(path + ".creating"):
				return map_id
	return ""


func _map_path_occupied(path: String) -> bool:
	var folder := DirAccess.open(path.get_base_dir())
	return FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path) or (folder != null and folder.is_link(path.get_file()))


func _request_new() -> void:
	if is_play_mode:
		return
	_size_preset.select(0)
	_width_input.set_value_no_signal(16)
	_height_input.set_value_no_signal(16)
	_new_dialog.present()


func _new_map() -> void:
	var width := int(_width_input.value)
	var height := int(_height_input.value)
	_confirm_if_dirty(_create_new_map.bind(width, height))


func _create_new_map(width: int, height: int) -> void:
	_set_map(DungeonMap.create_blank(width, height))
	_set_status("Создана пустая карта %d×%d." % [width, height])
	_autosave_map()


func _maps_dir() -> String:
	return _editor_maps_directory


## Настройки хранят ссылку на карту, а не её игровые данные.
func _remember_last_map(map_id: String, source_path: String = "") -> void:
	var config := ConfigFile.new()
	config.load(EDITOR_SETTINGS_PATH)
	if str(config.get_value("editor", "last_map_id", "")) == map_id and str(config.get_value("editor", "last_official_source", "")) == source_path:
		return
	config.set_value("editor", "last_map_id", map_id)
	config.set_value("editor", "last_official_source", source_path)
	if config.save(EDITOR_SETTINGS_PATH) != OK:
		_set_status("Не удалось запомнить последнюю карту")


func _restore_last_map() -> bool:
	var config := ConfigFile.new()
	if config.load(EDITOR_SETTINGS_PATH) != OK:
		return false
	var saved_id := str(config.get_value("editor", "last_map_id", ""))
	if saved_id.is_empty() or not saved_id.is_valid_filename():
		return false
	var source_path: String = str(config.get_value("editor", "last_official_source", ""))
	if not source_path.is_empty() and OfficialCampaignLibrary.editable_source_id(source_path) != saved_id:
		return false
	var path: String = source_path if not source_path.is_empty() else _maps_dir().path_join(saved_id + ".json")
	if not FileAccess.file_exists(path):
		return false
	var saved_map := _read_map(path, true)
	if saved_map == null or saved_map.map_id != saved_id:
		return false
	_set_map(saved_map, source_path)
	_set_status("Открыта последняя карта: " + saved_map.display_name)
	return true


func _forget_last_map_if_deleted(path: String) -> void:
	var config := ConfigFile.new()
	if config.load(EDITOR_SETTINGS_PATH) != OK:
		return
	if not str(config.get_value("editor", "last_official_source", "")).is_empty() or str(config.get_value("editor", "last_map_id", "")) != path.get_file().get_basename():
		return
	config.set_value("editor", "last_map_id", null)
	config.save(EDITOR_SETTINGS_PATH)


func _ensure_maps_dir() -> bool:
	return DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_maps_dir())) == OK


func _write_map(path: String) -> bool:
	return _write_map_data(map_data, path)


func _write_map_data(saved: DungeonMap, path: String, create_only: bool = false) -> bool:
	if standalone_game or is_play_mode or saved == null:
		return false
	if OfficialCampaignLibrary.is_official_id(saved.map_id) or (OfficialCampaignLibrary.is_packaged_path(path) and (saved.map_id.is_empty() or OfficialCampaignLibrary.editable_source_id(path) != saved.map_id)):
		_set_status("Официальные карты доступны только для прохождения.")
		return false
	if DirAccess.dir_exists_absolute(path):
		_set_status("Ошибка записи: путь занят папкой")
		return false
	var scope_path: String = _official_source_path if saved == map_data and not _official_source_path.is_empty() else path
	var duplicate: String = _sliding_plates_candidate_error(saved, scope_path)
	if not duplicate.is_empty():
		_on_placement_rejected(duplicate)
		return false
	var reservation := path + ".creating"
	if _map_path_occupied(reservation):
		_set_status("Ошибка записи: карта уже создаётся")
		return false
	var temp_path: String = path + ".tmp"
	if not create_only:
		return _write_map_file(saved, path, temp_path, false)
	if _map_path_occupied(path) or _map_path_occupied(temp_path) or SavedMapLibrary.load_all(path.get_base_dir()).has(saved.map_id):
		_set_status("Ошибка записи: карта с таким именем файла или ID уже существует")
		return false
	if DirAccess.make_dir_absolute(reservation) != OK:
		_set_status("Ошибка записи: не удалось зарезервировать новый файл")
		return false
	var success := _write_map_file(saved, path, reservation.path_join("map.tmp"), true)
	DirAccess.remove_absolute(reservation)
	return success


func _write_map_file(saved: DungeonMap, path: String, temp_path: String, create_only: bool) -> bool:
	if DirAccess.dir_exists_absolute(temp_path):
		_set_status("Ошибка записи: временный путь занят папкой")
		return false
	var file := FileAccess.open(temp_path, FileAccess.WRITE)
	if file == null:
		_set_status("Ошибка записи: " + str(FileAccess.get_open_error()))
		return false
	var precise := saved.metadata.has(DungeonGenerationParameters.METADATA_KEY) or saved.metadata.has(DungeonPopulationConfiguration.METADATA_KEY) or saved.metadata.has(DungeonTreasureConfiguration.METADATA_KEY)
	file.store_string(JSON.stringify(saved.to_dict(), "\t", true, precise))
	file.flush()
	var write_error: Error = file.get_error()
	file.close()
	if write_error == OK:
		if create_only and (_map_path_occupied(path + ".tmp") or _map_path_occupied(path)):
			write_error = ERR_ALREADY_EXISTS
		elif not create_only and _map_path_occupied(path + ".creating"):
			write_error = ERR_BUSY
		else:
			write_error = DirAccess.rename_absolute(temp_path, path)
	if write_error != OK:
		DirAccess.remove_absolute(temp_path)
		_set_status("Ошибка записи: " + error_string(write_error))
		return false
	return true


func _save_internal() -> void:
	if is_play_mode or standalone_game or map_data == null:
		return
	_flush_pending_map_edits()
	_persist_current_map(true)


func _autosave_map() -> void:
	if is_play_mode or standalone_game or map_data == null:
		return
	is_dirty = true
	_persist_current_map()


func _current_map_save_path() -> String:
	return _official_source_path if not _official_source_path.is_empty() else _maps_dir().path_join(map_data.map_id + ".json")


func _persist_current_map(manual: bool = false) -> void:
	if standalone_game or is_play_mode or map_data == null:
		return
	_name_autosave_timer.stop()
	_clear_save_feedback()
	if _official_source_path.is_empty() and not _ensure_maps_dir():
		_set_status("Не удалось создать папку карт")
		_show_save_error()
		return
	var path: String = _current_map_save_path()
	if _write_map(path):
		is_dirty = false
		_remember_last_map(map_data.map_id, _official_source_path)
		if manual:
			_set_status("Сохранено: " + path)
			_show_save_feedback()
	else:
		_show_save_error()


func _show_save_error() -> void:
	is_dirty = true
	_save_button.self_modulate = Color(1.0, 0.55, 0.55)
	_save_button.tooltip_text = "Не удалось сохранить карту. Повторить (Ctrl+S)"


func _refresh_save_button_caption() -> void:
	var confirmed: bool = _save_feedback_timer != null and not _save_feedback_timer.is_stopped()
	_save_button.text = "" if get_viewport_rect().size.x < 760 else ("Сохранено" if confirmed else "Сохранить")


func _show_save_feedback() -> void:
	_save_feedback_timer.start()
	_save_button.icon = SAVE_CONFIRMATION_ICON
	_save_button.self_modulate = Color(0.75, 1.0, 0.8)
	_save_button.tooltip_text = "Карта сохранена"
	_refresh_save_button_caption()


func _clear_save_feedback() -> void:
	if _save_button == null or _save_feedback_timer == null:
		return
	_save_feedback_timer.stop()
	_set_command_icon(_save_button, "save")
	_save_button.self_modulate = Color.WHITE
	_save_button.tooltip_text = "Сохранить карту (Ctrl+S)"
	_refresh_save_button_caption()


func _show_load() -> void:
	if is_play_mode:
		return
	_linking_exit_id = ""
	_pending_campaign_destination_path = ""
	_load_dialog.title = "Библиотека карт"
	_load_dialog.ok_button_text = "Загрузить"
	_library_actions.visible = true
	_campaign_link_actions.visible = false
	_campaign_link_label.visible = false
	_campaign_add_mode = false
	_unlink_stairs_button.visible = false
	_stairs_reward_button.hide()
	_refresh_library()
	if _load_paths.is_empty():
		_set_status("Библиотека пуста. Сначала сохрани карту.")
		return
	_load_dialog.present(Vector2i(720, 530))


func _refresh_library() -> void:
	var started := Time.get_ticks_usec()
	_load_paths.clear()
	_load_list.clear()
	_preview_textures.clear()
	var paths: Array[String] = []
	if _ensure_maps_dir():
		var folder := DirAccess.open(_maps_dir())
		if folder != null:
			var files := folder.get_files()
			files.sort()
			for filename in files:
				if filename.ends_with(".json"):
					paths.append(_maps_dir().path_join(filename))
	if _linking_exit_id.is_empty():
		paths.append_array(OfficialCampaignLibrary.editable_source_paths())
	elif not _official_source_path.is_empty():
		paths = OfficialCampaignLibrary.editable_source_paths()
	for path in paths:
		var data := _read_map(path)
		if data != null:
			_add_library_entry(path, data)
	if not _load_paths.is_empty():
		_load_list.select(0)
	_log_editor_perf("refresh map library (%d maps)" % _load_paths.size(), started)


func _add_library_entry(path: String, data: DungeonMap) -> void:
	var title := "%s\n%d × %d" % [data.display_name, data.width, data.height]
	if OfficialCampaignLibrary.is_packaged_path(path):
		title = "[Официальная] " + title
	var thumbnail := _make_preview(data)
	_preview_textures.append(thumbnail)
	_load_list.add_item(title, thumbnail)
	var idx := _load_list.item_count - 1
	_load_list.set_item_tooltip(idx, "%s\n%s" % [data.display_name, path])
	_load_paths.append(path)


func _refresh_campaign_link_library() -> void:
	if _linking_exit_id.is_empty():
		return
	if not _official_source_path.is_empty():
		var official: CampaignDefinition = OfficialCampaignLibrary.source_campaign(map_data.map_id)
		_load_paths.clear()
		_load_list.clear()
		_preview_textures.clear()
		if official != null and DeveloperMode.is_enabled():
			_campaign_link_label.text = "Карты кампании: %s" % official.display_name
			for id in official.map_ids:
				var path: String = OfficialCampaignLibrary.source_path(id)
				var data: DungeonMap = _read_map(path)
				if data != null:
					_add_library_entry(path, data)
			if not _load_paths.is_empty():
				_load_list.select(0)
		return
	var maps: Dictionary = SavedMapLibrary.load_all(_maps_dir())
	var campaigns: Dictionary = _campaign_library.load_all(maps)
	if not _campaign_library.last_error.is_empty():
		_set_status(_campaign_library.last_error)
		_load_paths.clear()
		_load_list.clear()
		return
	var campaign: CampaignDefinition = null
	var occupied: Dictionary = {}
	for entry in campaigns.values():
		for id in entry.map_ids:
			occupied[id] = entry.campaign_id
		if entry.map_ids.has(map_data.map_id):
			campaign = entry
	_campaign_link_label.text = "Карты кампании: %s" % campaign.display_name if campaign != null else "Сначала создайте кампанию при привязке карты"
	var paths: Array[String] = _load_paths.duplicate()
	_load_paths.clear()
	_load_list.clear()
	_preview_textures.clear()
	for path in paths:
		var data: DungeonMap = _read_map(path)
		if data == null:
			continue
		if campaign != null:
			if _campaign_add_mode and occupied.has(data.map_id):
				continue
			if not _campaign_add_mode and not campaign.map_ids.has(data.map_id):
				continue
		else:
			if occupied.has(data.map_id):
				continue
		var thumbnail: ImageTexture = _make_preview(data)
		_preview_textures.append(thumbnail)
		_load_list.add_item("%s\n%d × %d" % [data.display_name, data.width, data.height], thumbnail)
		_load_paths.append(path)
	if not _load_paths.is_empty():
		_load_list.select(0)
	_load_dialog.ok_button_text = "Добавить и связать" if _campaign_add_mode else "Связать"


func _show_campaign_member_maps() -> void:
	if _linking_exit_id.is_empty():
		return
	_campaign_add_mode = false
	_refresh_library()
	_refresh_campaign_link_library()


func _show_campaign_add_map() -> void:
	if _linking_exit_id.is_empty():
		return
	_campaign_add_mode = true
	_refresh_library()
	_refresh_campaign_link_library()
	_campaign_link_label.text = "Карты вне кампаний"


func _create_campaign_link_map() -> void:
	if _linking_exit_id.is_empty():
		return
	var maps: Dictionary = SavedMapLibrary.load_all(_maps_dir())
	var campaign: CampaignDefinition = _campaign_library.campaign_for_map(map_data.map_id, maps)
	if campaign == null or not _campaign_library.last_error.is_empty():
		_set_status("Сначала создайте кампанию, связав существующую карту.")
		return
	var created: DungeonMap = DungeonMap.create_blank(16, 16)
	if not created.place_entity("player_spawn", 1, 1):
		return
	if not _ensure_maps_dir():
		return
	var path: String = _maps_dir().path_join(created.map_id + ".json")
	if FileAccess.file_exists(path):
		_set_status("Карта с этим идентификатором уже существует.")
		return
	var writer: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if writer == null:
		_set_status("Не удалось создать файл карты.")
		return
	writer.store_string(JSON.stringify(created.to_dict(), "\t"))
	writer.flush()
	var write_error: int = writer.get_error()
	writer = null
	if write_error != OK or not _campaign_library.attach_map(campaign.campaign_id, created.map_id, SavedMapLibrary.load_all(_maps_dir())):
		DirAccess.remove_absolute(path)
		_set_status("Не удалось присоединить карту: %s" % _campaign_library.last_error)
		return
	_apply_exit_link(created)


func _make_preview(data: DungeonMap) -> ImageTexture:
	return MapPreview.make_preview(data)


func _read_map(path: String, profile_load: bool = false) -> DungeonMap:
	var started := Time.get_ticks_usec()
	var official_id: String = ""
	if OfficialCampaignLibrary.is_packaged_path(path):
		official_id = OfficialCampaignLibrary.editable_source_id(path)
		if official_id.is_empty():
			return null
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	var raw: Variant = JSON.parse_string(file.get_as_text())
	if profile_load:
		_log_editor_perf("read and parse JSON", started)
	started = Time.get_ticks_usec()
	var dungeon: DungeonMap = DungeonMap.from_dict(raw)
	if profile_load:
		_log_editor_perf("normalize map", started)
	if dungeon != null and (OfficialCampaignLibrary.is_official_id(dungeon.map_id) or (not official_id.is_empty() and dungeon.map_id != official_id)):
		return null
	return dungeon


func _selected_library_path() -> String:
	var selection := _load_list.get_selected_items()
	if selection.is_empty():
		return ""
	var idx: int = selection[0]
	if idx < 0 or idx >= _load_paths.size():
		return ""
	return _load_paths[idx]


func _load_activated(index: int) -> void:
	if index >= 0 and index < _load_paths.size():
		if not _linking_exit_id.is_empty():
			_load_list.select(index)
			_link_selected_exit()
		else:
			_load_dialog.hide()
			_load_from_path(_load_paths[index])


func _load_selected() -> void:
	if not _linking_exit_id.is_empty():
		_link_selected_exit()
		return
	var path := _selected_library_path()
	if not path.is_empty():
		_load_from_path(path)


func _confirm_if_dirty(action: Callable) -> void:
	_flush_pending_map_edits()
	if not is_dirty:
		action.call()
		return
	_pending_action = action
	_unsaved_dialog.present()


func _run_pending_action() -> void:
	if _pending_action.is_valid():
		_pending_action.call()
	_pending_action = Callable()


func _load_from_path(path: String) -> void:
	if is_play_mode:
		return
	_confirm_if_dirty(_load_from_path_confirmed.bind(path))


func _load_from_path_confirmed(path: String) -> void:
	var started := Time.get_ticks_usec()
	var loaded_map := _read_map(path, true)
	var phase := Time.get_ticks_usec()
	if loaded_map != null:
		var library_path: String = _campaign_map_path(loaded_map.map_id)
		_log_editor_perf("find map in library", phase)
		var is_library: bool = not library_path.is_empty() and ProjectSettings.globalize_path(path).simplify_path() == ProjectSettings.globalize_path(library_path).simplify_path()
		if not is_library and not OfficialCampaignLibrary.is_packaged_path(path):
			phase = Time.get_ticks_usec()
			var duplicate: String = _sliding_plates_candidate_error(loaded_map, path)
			_log_editor_perf("validate map import", phase)
			if not duplicate.is_empty():
				_on_placement_rejected(duplicate)
				return
	if loaded_map == null:
		_set_status("Официальные карты доступны только в режиме разработчика." if OfficialCampaignLibrary.is_packaged_path(path) and not DeveloperMode.is_enabled() else "Ошибка чтения карты: " + path)
		return
	var source_path: String = OfficialCampaignLibrary.source_path(loaded_map.map_id) if OfficialCampaignLibrary.is_packaged_path(path) else ""
	_set_map(loaded_map, source_path)
	if not source_path.is_empty() or path == _maps_dir().path_join(loaded_map.map_id + ".json"):
		_remember_last_map(loaded_map.map_id, source_path)
	_set_status("Загружено: " + path)
	_log_editor_perf("open map total", started)


func _refresh_campaign_tab() -> void:
	_campaign_current_id = ""
	_campaign_manager.hide()
	_campaign_empty.show()
	_campaign_assemble.disabled = true
	if not _official_source_path.is_empty():
		_campaign_status.text = "Состав официальной кампании задаётся в index.json."
		return
	var maps: Dictionary = SavedMapLibrary.load_all(_maps_dir())
	var campaign: CampaignDefinition = _campaign_library.campaign_for_map(map_data.map_id, maps)
	if not _campaign_library.last_error.is_empty():
		_campaign_status.text = _campaign_library.last_error
		return
	if campaign == null:
		_campaign_status.text = "Карта вне кампании" if maps.has(map_data.map_id) else "Карта не сохранена"
		_campaign_assemble.disabled = not maps.has(map_data.map_id)
		return
	_campaign_current_id = campaign.campaign_id
	_campaign_empty.hide()
	_campaign_manager.show()
	_refresh_campaign_manager()


func _assemble_current_campaign() -> void:
	if is_play_mode or map_data == null or not _official_source_path.is_empty():
		return
	_open_legacy_campaign_dialog(SavedMapLibrary.load_all(_maps_dir()))


func _open_legacy_campaign_dialog(maps: Dictionary) -> void:
	if map_data == null or not maps.has(map_data.map_id):
		_set_status("Сначала сохраните карту в библиотеке.")
		return
	var campaigns: Dictionary = _campaign_library.load_all(maps)
	if not _campaign_library.last_error.is_empty():
		_set_status(_campaign_library.last_error)
		return
	_legacy_campaign_ids = _campaign_library.legacy_linked_maps(map_data.map_id, maps)
	_legacy_campaign_existing_ids.clear()
	_legacy_campaign_destination.clear()
	_legacy_campaign_destination.add_item("Создать кампанию")
	var sorted_campaigns: Array = campaigns.keys()
	sorted_campaigns.sort()
	for campaign_id in sorted_campaigns:
		_legacy_campaign_existing_ids.append(campaign_id)
		_legacy_campaign_destination.add_item((campaigns[campaign_id] as CampaignDefinition).display_name)
	_legacy_campaign_name.text = map_data.display_name
	_legacy_campaign_members.clear()
	for map_id in _legacy_campaign_ids:
		var owner: CampaignDefinition = null
		for entry in campaigns.values():
			if entry.map_ids.has(map_id):
				owner = entry
				break
		var label: String = (maps[map_id] as DungeonMap).display_name
		if owner != null:
			label += " [%s]" % owner.display_name
		_legacy_campaign_members.add_item(label)
		if owner == null:
			_legacy_campaign_members.select(_legacy_campaign_members.item_count - 1, false)
	_on_legacy_destination_changed(0)
	var available: Vector2i = _settings_dialog.size
	var dialog_size := Vector2i(mini(520, int(available.x * 0.82)), mini(460, int(available.y * 0.85)))
	_legacy_campaign_dialog.present(dialog_size)


func _on_legacy_destination_changed(_index: int) -> void:
	_legacy_campaign_name.editable = _legacy_campaign_destination.selected == 0
	_refresh_legacy_start_choices()


func _on_legacy_member_selected(_index: int, _selected: bool) -> void:
	_refresh_legacy_start_choices()


func _refresh_legacy_start_choices() -> void:
	var previously_selected: String = ""
	if _legacy_campaign_start.selected >= 0:
		previously_selected = str(_legacy_campaign_start.get_item_metadata(_legacy_campaign_start.selected))
	_legacy_campaign_start.clear()
	var maps: Dictionary = SavedMapLibrary.load_all(_maps_dir())
	for index in _legacy_campaign_members.get_selected_items():
		if index >= _legacy_campaign_ids.size():
			continue
		var id: String = _legacy_campaign_ids[index]
		if not maps.has(id):
			continue
		_legacy_campaign_start.add_item((maps[id] as DungeonMap).display_name)
		_legacy_campaign_start.set_item_metadata(_legacy_campaign_start.item_count - 1, id)
	var preferred: String = previously_selected if not previously_selected.is_empty() else map_data.map_id
	for index in range(_legacy_campaign_start.item_count):
		if str(_legacy_campaign_start.get_item_metadata(index)) == preferred:
			_legacy_campaign_start.select(index)
			break


func _confirm_legacy_campaign() -> void:
	if map_data == null or _legacy_campaign_start.selected < 0:
		_set_status("Выберите участников и стартовую карту.")
		return
	var maps: Dictionary = SavedMapLibrary.load_all(_maps_dir())
	var selected_ids: Array[String] = []
	for index in _legacy_campaign_members.get_selected_items():
		if index < _legacy_campaign_ids.size():
			selected_ids.append(_legacy_campaign_ids[index])
	if not selected_ids.has(map_data.map_id):
		_set_status("Текущая карта должна входить в кампанию.")
		return
	var destination_index: int = _legacy_campaign_destination.selected
	var existing_id: String = ""
	var start_id: String = str(_legacy_campaign_start.get_item_metadata(_legacy_campaign_start.selected))
	if destination_index > 0:
		if destination_index - 1 >= _legacy_campaign_existing_ids.size():
			return
		existing_id = _legacy_campaign_existing_ids[destination_index - 1]
		var campaign: CampaignDefinition = _campaign_library.load_campaign(existing_id, maps)
		if campaign == null:
			_set_status(_campaign_library.last_error)
			return
		start_id = campaign.start_map_id
	var created: CampaignDefinition = _campaign_library.assemble_legacy_campaign(_legacy_campaign_name.text, start_id, selected_ids, maps, existing_id)
	if created == null:
		_set_status(_campaign_library.last_error)
		return
	_legacy_campaign_dialog.hide()
	_refresh_campaign_tab()
	_set_status("Карты присоединены к кампании «%s»." % created.display_name)


func _campaign_map_path(map_id: String) -> String:
	var folder: DirAccess = DirAccess.open(_maps_dir())
	if folder == null:
		return ""
	for filename in folder.get_files():
		if not filename.ends_with(".json"):
			continue
		var path: String = _maps_dir().path_join(filename)
		var candidate: DungeonMap = _read_map(path)
		if candidate != null and candidate.map_id == map_id:
			return path
	return ""


func _show_campaign_diagnostics() -> void:
	var maps: Dictionary = SavedMapLibrary.load_all(_maps_dir())
	var issues: Array[Dictionary] = _campaign_library.diagnose_graph(maps)
	var lines: Array[String] = []
	for issue in issues:
		if not _campaign_current_id.is_empty() and not str(issue["campaign_id"]).is_empty() and issue["campaign_id"] != _campaign_current_id:
			continue
		var severity: String = str(issue["severity"])
		var label_text: String = "Ошибка" if severity == "error" else ("Предупреждение" if severity == "warning" else "Сведения")
		var reference: String = str(issue["map_id"])
		if reference.is_empty():
			reference = str(issue["campaign_id"])
		lines.append("%s [%s]: %s" % [label_text, reference, issue["message"]])
	_campaign_diagnostics_text.text = "\n".join(lines) if not lines.is_empty() else "Ошибок и предупреждений не обнаружено."
	_campaign_diagnostics_dialog.popup_centered_clamped(Vector2i(660, 440), 0.9)


func _refresh_campaign_manager() -> void:
	var maps: Dictionary = SavedMapLibrary.load_all(_maps_dir())
	var campaign: CampaignDefinition = _campaign_library.load_campaign(_campaign_current_id, maps)
	if campaign == null:
		_set_status(_campaign_library.last_error)
		_campaign_manager.hide()
		_campaign_empty.show()
		_campaign_assemble.disabled = true
		_campaign_status.text = _campaign_library.last_error
		return
	_campaign_title_input.text = campaign.display_name
	_campaign_list.clear()
	_campaign_start_choice.clear()
	_campaign_available_choice.clear()
	_campaign_member_paths.clear()
	_campaign_available_ids.clear()
	for map_id in campaign.map_ids:
		var data: DungeonMap = maps[map_id]
		var title: String = data.display_name
		_campaign_list.add_item("%s%s" % [title, " (старт)" if map_id == campaign.start_map_id else ""])
		_campaign_member_paths.append(_campaign_map_path(map_id))
		_campaign_start_choice.add_item(title)
		if map_id == campaign.start_map_id:
			_campaign_start_choice.select(_campaign_start_choice.item_count - 1)
	if not _campaign_member_paths.is_empty():
		_campaign_list.select(0)
	var campaigns: Dictionary = _campaign_library.load_all(maps)
	if not _campaign_library.last_error.is_empty():
		_set_status(_campaign_library.last_error)
		return
	var occupied: Dictionary = {}
	for entry in campaigns.values():
		for id in entry.map_ids:
			occupied[id] = true
	var free_ids: Array = maps.keys()
	free_ids.sort()
	for map_id in free_ids:
		if occupied.has(map_id):
			continue
		_campaign_available_ids.append(map_id)
		_campaign_available_choice.add_item((maps[map_id] as DungeonMap).display_name)


func _rename_campaign() -> void:
	var maps: Dictionary = SavedMapLibrary.load_all(_maps_dir())
	var campaign: CampaignDefinition = _campaign_library.load_campaign(_campaign_current_id, maps)
	if campaign == null or not campaign.rename(_campaign_title_input.text):
		_set_status("Название кампании не может быть пустым.")
		return
	if not _campaign_library.save_campaign(campaign, maps):
		_set_status(_campaign_library.last_error)
		return
	_refresh_campaign_manager()


func _set_campaign_start() -> void:
	var index: int = _campaign_start_choice.selected
	if index < 0 or index >= _campaign_member_paths.size():
		return
	var maps: Dictionary = SavedMapLibrary.load_all(_maps_dir())
	var campaign: CampaignDefinition = _campaign_library.load_campaign(_campaign_current_id, maps)
	if campaign == null:
		_set_status(_campaign_library.last_error)
		return
	var selected: DungeonMap = _read_map(_campaign_member_paths[index])
	if selected == null:
		_set_status("Не удалось прочитать выбранную карту.")
		return
	if not campaign.set_start_map(selected.map_id) or not _campaign_library.save_campaign(campaign, maps):
		_set_status(_campaign_library.last_error)
		return
	_refresh_campaign_manager()


func _attach_campaign_map() -> void:
	var index: int = _campaign_available_choice.selected
	if index < 0 or index >= _campaign_available_ids.size():
		return
	var maps: Dictionary = SavedMapLibrary.load_all(_maps_dir())
	if not _campaign_library.attach_map(_campaign_current_id, _campaign_available_ids[index], maps):
		_set_status(_campaign_library.last_error)
		return
	_refresh_campaign_manager()


func _open_campaign_selected_map() -> void:
	var selected: PackedInt32Array = _campaign_list.get_selected_items()
	if selected.is_empty() or selected[0] >= _campaign_member_paths.size():
		return
	var path: String = _campaign_member_paths[selected[0]]
	if path.is_empty():
		_set_status("Не удалось найти файл карты.")
		return
	_settings_dialog.hide()
	_load_from_path(path)


func _request_campaign_detach() -> void:
	var selected: PackedInt32Array = _campaign_list.get_selected_items()
	if selected.is_empty() or selected[0] >= _campaign_member_paths.size():
		return
	var maps: Dictionary = SavedMapLibrary.load_all(_maps_dir())
	var candidate: DungeonMap = _read_map(_campaign_member_paths[selected[0]])
	var campaign: CampaignDefinition = _campaign_library.load_campaign(_campaign_current_id, maps)
	if candidate == null or campaign == null:
		_set_status("Не удалось прочитать выбранную карту или кампанию.")
		return
	if candidate.map_id == campaign.start_map_id:
		_set_status("Сначала назначьте другую стартовую карту.")
		return
	var sources: Array[String] = _campaign_library.incoming_links(candidate.map_id, maps, candidate.map_id)
	if not sources.is_empty():
		_set_status("Сначала уберите переход на карту из %s." % (maps[sources[0]] as DungeonMap).display_name)
		return
	_campaign_pending_remove = candidate.map_id
	_campaign_remove_confirm.dialog_text = "Исключить «%s» из кампании? Сама карта останется в библиотеке." % candidate.display_name
	_campaign_remove_confirm.present()


func _confirm_campaign_detach() -> void:
	if _campaign_pending_remove.is_empty():
		return
	var maps: Dictionary = SavedMapLibrary.load_all(_maps_dir())
	if not _campaign_library.detach_map(_campaign_current_id, _campaign_pending_remove, maps):
		_set_status(_campaign_library.last_error)
	_campaign_pending_remove = ""
	_refresh_campaign_manager()


func _request_campaign_delete() -> void:
	var maps: Dictionary = SavedMapLibrary.load_all(_maps_dir())
	var campaign: CampaignDefinition = _campaign_library.load_campaign(_campaign_current_id, maps)
	if campaign == null:
		return
	var count: int = 0
	for map_id in campaign.map_ids:
		count += _campaign_library.incoming_links(map_id, maps, map_id).size()
	_campaign_delete_confirm.dialog_text = "Удалить кампанию «%s»? Карты останутся в библиотеке, переходы между ними сохранятся. Входящих связей: %d." % [campaign.display_name, count]
	_campaign_delete_confirm.present()


func _confirm_campaign_delete() -> void:
	var maps: Dictionary = SavedMapLibrary.load_all(_maps_dir())
	if not _campaign_library.delete_campaign(_campaign_current_id, maps):
		_set_status(_campaign_library.last_error)
		return
	_refresh_campaign_tab()
	_set_status("Кампания удалена. Карты сохранены в библиотеке.")


func _request_rename() -> void:
	var path := _selected_library_path()
	if path.is_empty():
		return
	var saved := _read_map(path)
	if saved == null:
		_set_status("Не удалось прочитать выбранную карту")
		return
	_rename_input.text = saved.display_name
	_rename_dialog.present()


func _rename_selected() -> void:
	var path := _selected_library_path()
	var new_name := _rename_input.text.strip_edges()
	if path.is_empty() or new_name.is_empty():
		_set_status("Название карты не может быть пустым")
		return
	var saved := _read_map(path)
	if saved == null:
		return
	saved.display_name = new_name
	if _write_saved_map(saved, path):
		if saved.map_id == map_data.map_id and OfficialCampaignLibrary.is_packaged_path(path) == (not _official_source_path.is_empty()):
			map_data.display_name = new_name
			_name_input.text = new_name
		_set_status("Карта переименована: " + new_name)
		_refresh_library()


func _duplicate_selected() -> void:
	var path := _selected_library_path()
	if path.is_empty():
		return
	var original := _read_map(path)
	if original == null:
		return
	var copy := DungeonMap.from_dict(original.to_dict())
	copy.map_id = DungeonMap.create_blank().map_id
	copy.display_name = original.display_name + " (копия)"
	if _write_saved_map(copy, _maps_dir().path_join(copy.map_id + ".json")):
		_set_status("Создана копия: " + copy.display_name)
		_refresh_library()


func _request_delete() -> void:
	_delete_path = _selected_library_path()
	if _delete_path.is_empty():
		return
	if OfficialCampaignLibrary.is_packaged_path(_delete_path):
		_set_status("Официальную карту нельзя удалить из библиотеки.")
		_delete_path = ""
		return
	var candidate: DungeonMap = _read_map(_delete_path)
	if candidate == null:
		return
	var maps: Dictionary = SavedMapLibrary.load_all(_maps_dir())
	var owner: CampaignDefinition = _campaign_library.campaign_for_map(candidate.map_id, maps)
	if not _campaign_library.last_error.is_empty():
		_set_status(_campaign_library.last_error)
		return
	if owner != null:
		_set_status("Карта принадлежит кампании. Сначала исключите её из кампании.")
		return
	if not _campaign_library.incoming_links(candidate.map_id, maps, candidate.map_id).is_empty():
		_set_status("На карту ведут переходы. Сначала уберите входящие связи.")
		return
	_delete_dialog.dialog_text = "Удалить карту %s? Это действие нельзя отменить." % _load_list.get_item_text(_load_list.get_selected_items()[0]).replace("\n", " ")
	_delete_dialog.present()


func _delete_selected() -> void:
	if _delete_path.is_empty() or OfficialCampaignLibrary.is_packaged_path(_delete_path):
		return
	var candidate: DungeonMap = _read_map(_delete_path)
	var maps: Dictionary = SavedMapLibrary.load_all(_maps_dir())
	if candidate == null:
		return
	if _campaign_library.campaign_for_map(candidate.map_id, maps) != null or not _campaign_library.last_error.is_empty():
		_set_status("Нельзя удалить карту, принадлежащую кампании.")
		return
	if not _campaign_library.incoming_links(candidate.map_id, maps, candidate.map_id).is_empty():
		_set_status("На карту ведут переходы. Удаление отменено.")
		return
	var err := DirAccess.remove_absolute(ProjectSettings.globalize_path(_delete_path))
	if err == OK:
		_forget_last_map_if_deleted(_delete_path)
		_set_status("Карта удалена из библиотеки")
		_refresh_library()
		if _load_paths.is_empty():
			_load_dialog.hide()
	else:
		_set_status("Не удалось удалить файл: %s" % err)
	_delete_path = ""


func _write_saved_map(saved: DungeonMap, path: String) -> bool:
	return _write_map_data(saved, path)


func _show_export() -> void:
	if is_play_mode or standalone_game:
		return
	_export_dialog.current_file = map_data.map_id + ".json"
	_export_dialog.popup_centered_ratio(0.8)


func _export_to_path(path: String) -> void:
	if standalone_game or is_play_mode:
		return
	_flush_pending_map_edits()
	if _write_map(path):
		_set_status("Экспортировано: " + path)


func _show_import() -> void:
	if is_play_mode or standalone_game:
		return
	_import_dialog.popup_centered_ratio(0.8)


func _request_return_to_menu() -> void:
	if _trap_playback_active:
		return
	if standalone_game:
		_stop_play_mode()
	else:
		if is_play_mode:
			_stop_play_mode(false)
		_confirm_if_dirty(_emit_menu_requested)


func _emit_menu_requested() -> void:
	menu_requested.emit()


func _open_game_system_menu() -> void:
	if _trap_playback_active or _canvas.is_player_moving():
		return
	if not is_play_mode or game_session == null or _victory_view != null or _game_dialogue.visible or (is_instance_valid(_inventory_view) and _inventory_view.visible) or (is_instance_valid(_ground_loot_view) and _ground_loot_view.visible) or (is_instance_valid(_game_system_menu) and _game_system_menu.visible) or (is_instance_valid(_map_screen) and _map_screen.visible):
		return
	_game_command_bar.visible = false
	_dpad.visible = false
	_ensure_game_system_menu()
	_game_system_menu.open_for(standalone_game, game_session.debug_open_map, _floating_console.is_open())


func _close_game_system_menu() -> void:
	if is_instance_valid(_game_system_menu):
		_game_system_menu.dismiss()
	if is_play_mode and _combat_active and _battle_view != null:
		var menu_button: Button = _battle_view.get_node_or_null("BattleMenuButton") as Button
		if menu_button != null:
			menu_button.grab_focus()
	elif is_play_mode and _victory_view == null:
		_game_command_bar.visible = true
		_dpad.visible = true
		_canvas.grab_focus()


func _is_adventure_game() -> bool:
	return game_session != null and game_session.playthrough_category() == PlaythroughCategory.ADVENTURE


func _leave_from_game_system_menu() -> void:
	_stop_play_mode()


func _toggle_map_screen() -> void:
	if _trap_playback_active or _canvas.is_player_moving():
		return
	if (is_instance_valid(_map_screen) and _map_screen.visible):
		_map_screen.dismiss_by_player()
		return
	if not is_play_mode or game_session == null or _combat_active or _victory_view != null or (is_instance_valid(_inventory_view) and _inventory_view.visible) or (is_instance_valid(_ground_loot_view) and _ground_loot_view.visible) or (is_instance_valid(_game_system_menu) and _game_system_menu.visible) or _game_dialogue.visible:
		return
	_ensure_map_screen()
	_map_screen.open_for(game_session, _minimap_enabled)
	_game_command_bar.visible = false
	_dpad.visible = false


func _on_map_closed() -> void:
	if is_play_mode and not _combat_active and _victory_view == null:
		_game_command_bar.visible = true
		_dpad.visible = true
		_canvas.grab_focus()


func _set_minimap_enabled(enabled: bool) -> void:
	_minimap_enabled = enabled
	_mini_map.visible = is_play_mode and enabled and not _combat_active and _victory_view == null
	if _mini_map.visible:
		_mini_overview.refresh()


func _refresh_map_overlays() -> void:
	if _mini_map.visible:
		_mini_overview.refresh()


func _set_test_open_map(enabled: bool) -> void:
	if standalone_game or game_session == null or not is_play_mode:
		return
	game_session.set_debug_open_map(enabled)
	_canvas.queue_redraw()
	_refresh_map_overlays()
	if (is_instance_valid(_map_screen) and _map_screen.visible):
		_map_screen.open_for(game_session, _minimap_enabled)


func _toggle_play_mode() -> void:
	if _trap_playback_active:
		return
	if is_play_mode:
		_stop_play_mode()
	else:
		_start_play_mode()


func _developer_session() -> GameSession:
	if not DeveloperMode.is_enabled() or standalone_game or map_data == null:
		return null
	if _developer_preview != null:
		return _developer_preview
	var temporary_map: DungeonMap = DungeonMap.from_dict(map_data.to_dict().duplicate(true))
	if temporary_map == null:
		return null
	temporary_map.metadata.erase(DungeonPopulationConfiguration.METADATA_KEY)
	temporary_map.metadata.erase(DungeonTreasureConfiguration.METADATA_KEY)
	var session: GameSession = GameSession.start_for_party(temporary_map, _test_party_ids, false, null, true)
	if session == null:
		return null
	var saved: Dictionary = DeveloperMode.loadout(map_data.map_id, PartyFormation.members(_test_party_ids))
	if not saved.is_empty() and not session.restore_party_state(saved):
		_set_status("Инвентарь разработчика не удалось восстановить")
	_developer_preview = session
	return session


func _open_developer_inventory() -> void:
	if not DeveloperMode.is_enabled() or standalone_game or is_play_mode:
		return
	var session: GameSession = _developer_session()
	if session != null:
		_ensure_developer_inventory()
		_developer_inventory.open_for(session)


func _close_developer_inventory() -> void:
	if _developer_inventory != null:
		_developer_inventory.hide()


func _on_developer_loadout_changed(session: GameSession) -> void:
	if standalone_game or is_play_mode or _developer_preview == null or map_data == null or not DeveloperMode.is_enabled():
		return
	if session != _developer_preview:
		return
	if not DeveloperMode.save_loadout(map_data.map_id, PartyFormation.members(_test_party_ids), _developer_preview.party_state_snapshot()):
		_set_status("Не удалось сохранить инвентарь разработчика")


func _start_play_mode() -> void:
	var test_population_seed: Variant = null
	if not standalone_game:
		if not _test_hero_panel.population_seed_valid():
			_open_settings()
			_settings_tabs.current_tab = _settings_tabs.get_tab_idx_from_control(_test_hero_panel)
			_test_hero_panel.focus_population_seed()
			_set_status("Недопустимый seed генерации")
			return
		var seed_text := _test_hero_panel.population_seed_text()
		if not seed_text.is_empty():
			test_population_seed = int(seed_text)
	_flush_pending_map_edits()
	if not standalone_game:
		var scope: Dictionary = _sliding_plates_scope(map_data, _official_source_path)
		var error: String = _sliding_plates_candidate_error(map_data, _official_source_path) if not scope["error"].is_empty() else ""
		if scope["error"].is_empty():
			error = SlidingPlatesDiagnostics.launch_error(map_data.map_id, scope["maps"], scope["campaigns"])
		if not error.is_empty():
			if not _reachability_enabled:
				_toggle_reachability()
			else:
				_refresh_reachability()
			_on_placement_rejected(error)
			_open_issues_dialog()
			return
	_close_developer_inventory()
	_clear_held_movement()
	_settings_dialog.hide()
	_clear_reachability()
	_pending_next_map = null
	var session: GameSession
	if standalone_game:
		session = _startup_game_session if _startup_game_session != null else GameSession.start_for_party(map_data, _startup_party_ids, false)
	else:
		var test_loadout := {}
		if DeveloperMode.is_enabled():
			var preview: GameSession = _developer_session()
			if preview != null:
				test_loadout = DeveloperMode.loadout_snapshot(preview.party_state_snapshot(), PartyFormation.members(_test_party_ids))
				if test_loadout.is_empty():
					_set_status("Не удалось восстановить инвентарь разработчика")
					return
		var test_map: DungeonMap = DungeonMap.from_dict(map_data.to_dict().duplicate(true))
		session = GameSession.start_for_party(test_map, _test_party_ids, false, null, true, null, test_population_seed, test_loadout)
	if session == null:
		_set_status("Нельзя начать игру: на карте нет доступной точки старта героя." if standalone_game else "Нельзя начать тест: поставь на карте точку старта героя.")
		return
	if standalone_game and _startup_campaign != null and not session.set_campaign(_startup_campaign):
		_set_status("Невозможно начать игру: стартовая карта не входит в кампанию.")
		return
	_startup_game_session = null
	## Камера редактора не принадлежит временной тестовой сессии.
	_editor_camera_offset = _canvas.camera_offset
	_editor_camera_zoom = _canvas.zoom
	game_session = session
	if standalone_game and session.save_slot_id() > 0:
		if session._autosave == null:
			session.enable_autosave(_progress_save_store, {} if _is_adventure_game() else SavedMapLibrary.load_for_game(_progress_maps_directory), true)
		session.autosave_failed.connect(_on_autosave_failed)
	_logged_generation_floors.clear()
	session.defer_cell_arrival = true
	if is_instance_valid(_inventory_view):
		_inventory_view.dismiss()
	if is_instance_valid(_ground_loot_view):
		_ground_loot_view.dismiss()
	if is_instance_valid(_game_system_menu):
		_game_system_menu.dismiss()
	if is_instance_valid(_map_screen):
		_map_screen.dismiss()
	_pending_game_messages.clear()
	_active_game_message.clear()
	is_play_mode = true
	var audio := GameAudioManager.instance(get_tree())
	if audio != null:
		audio.play_dungeon_audio()
	_canvas.set_game_session(session)
	_canvas.zoom = DungeonCanvas.PLAY_START_ZOOM
	_canvas.center_on_cell(session.player_pos)
	_mini_overview.show_session(session)
	_canvas.grab_focus()
	_update_mode_ui()
	# При входе из главного меню ожидаем фактический размер игрового поля.
	if standalone_game:
		call_deferred("_center_game_camera_after_layout")
	_refresh_stats()
	if not standalone_game:
		_set_status("Тест карты запущен. Прогресс временный.")
		_log_generation_report()
	if not session.last_event_message.is_empty():
		_set_status(session.last_event_message)
	_log_trigger_events()
	_collect_game_messages()
	if session.pending_interaction != null and not _game_dialogue.visible:
		_pending_game_messages.append(session.pending_interaction.presentation.duplicate(true))
		_show_next_game_message()
	elif session.merchant_shop_open and not _game_dialogue.visible:
		_open_merchant_shop()
	elif session.has_pending_encounter() and session.active_combat != null and not _game_dialogue.visible:
		_start_combat()
	elif session.has_pending_arrival():
		call_deferred("_resume_pending_arrival", session)
	elif session.is_completed and not _game_dialogue.visible:
		_show_victory_view()


func _on_autosave_failed(message: String) -> void:
	_set_status(message)
	_game_notice.show_message(message)


func _resume_pending_arrival(session: GameSession) -> void:
	if is_play_mode and game_session == session and session.has_pending_arrival():
		_present_action_result(session, GameActionResolver.complete_arrival(session))


func _center_game_camera_after_layout() -> void:
	for frame in range(2):
		if not is_inside_tree():
			return
		await get_tree().process_frame
	if not is_inside_tree():
		return
	if is_play_mode and game_session != null:
		_canvas.center_on_cell(game_session.player_pos)


func _stop_play_mode(return_to_menu: bool = true, advance_raid: bool = false) -> void:
	if standalone_game and return_to_menu and not save_before_exit():
		return
	var adventure_session: GameSession = game_session if _is_adventure_game() else null
	_trap_playback_active = false
	_clear_held_movement()
	_pending_next_map = null
	_remove_victory_view()
	_abort_combat()
	var audio := GameAudioManager.instance(get_tree())
	if audio != null:
		audio.stop_music()
		audio.stop_ambience()
	_game_notice.clear()
	_game_dialogue.dismiss()
	if is_instance_valid(_inventory_view):
		_inventory_view.dismiss()
	if is_instance_valid(_ground_loot_view):
		_ground_loot_view.dismiss()
	if is_instance_valid(_game_system_menu):
		_game_system_menu.dismiss()
	if is_instance_valid(_map_screen):
		_map_screen.dismiss()
	_mini_map.visible = false
	_pending_game_messages.clear()
	_active_game_message.clear()
	if game_session != null and game_session.autosave_failed.is_connected(_on_autosave_failed):
		game_session.autosave_failed.disconnect(_on_autosave_failed)
	game_session = null
	is_play_mode = false
	_canvas.set_game_session(null)
	_canvas.map_data = map_data # Возвращаем исходную карту без отложенного fit_to_view().
	_canvas.zoom = _editor_camera_zoom
	_canvas.camera_offset = _editor_camera_offset
	_canvas.queue_redraw()
	_update_mode_ui()
	_refresh_stats()
	_schedule_reachability_refresh()
	if adventure_session != null:
		adventure_session.defer_cell_arrival = false
		if advance_raid:
			adventure_raid_finished.emit(adventure_session)
		else:
			adventure_left.emit(adventure_session)
	elif standalone_game and return_to_menu:
		menu_requested.emit()
	else:
		_set_status("Возврат в редактор. Карта не изменена.")


func _update_mode_ui() -> void:
	if is_play_mode or standalone_game:
		_clear_save_feedback()
		_generator_menu.get_popup().hide()
	_editor_header.visible = not (is_play_mode or standalone_game)
	_apply_editor_panels()
	for control in [_file_menu, _generator_menu, _settings_menu, _save_button, _undo_button, _redo_button, _layers_menu]:
		control.visible = not is_play_mode and not standalone_game
	_floating_console.set_game_controls_visible(is_play_mode or standalone_game)
	_play_button.text = "Редактор" if is_play_mode else "Тест"
	_set_command_icon(_play_button, "editor" if is_play_mode else "test")
	_play_button.tooltip_text = "Выйти из теста и вернуться к редактированию" if is_play_mode else "Проверить текущую карту без сохранения игрового прогресса"
	_dpad.visible = is_play_mode
	_hero_hud.visible = is_play_mode
	_game_command_bar.visible = is_play_mode and not _combat_active and _victory_view == null
	_mini_map.visible = is_play_mode and _minimap_enabled and not _combat_active and _victory_view == null
	_game_notice.visible = is_play_mode
	for control in _editor_controls:
		if control is BaseButton:
			(control as BaseButton).disabled = is_play_mode
		elif control is LineEdit:
			(control as LineEdit).editable = not is_play_mode
		control.modulate = Color(1, 1, 1, 0.60) if is_play_mode else Color(1, 1, 1, 1)
	_set_tool(selected_tool)
	_update_history_buttons()


func _open_character(member: HeroState) -> void:
	if _trap_playback_active:
		return
	if (is_instance_valid(_arsenal_view) and _arsenal_view.visible):
		return
	if not is_play_mode or game_session == null or _combat_active or _victory_view != null or _game_dialogue.visible or (is_instance_valid(_inventory_view) and _inventory_view.visible) or (is_instance_valid(_ground_loot_view) and _ground_loot_view.visible) or (is_instance_valid(_game_system_menu) and _game_system_menu.visible) or (is_instance_valid(_map_screen) and _map_screen.visible):
		return
	_ensure_arsenal_view()
	_arsenal_view.open_for(member, null, false, game_session)
	_game_command_bar.visible = false
	_dpad.visible = false


func _on_arsenal_closed() -> void:
	if is_play_mode and not _combat_active and _victory_view == null:
		_game_command_bar.visible = true
		_dpad.visible = true
		_canvas.grab_focus()


func _toggle_inventory() -> void:
	if _trap_playback_active or _canvas.is_player_moving():
		return
	if not is_play_mode or game_session == null or _combat_active or _victory_view != null or _game_dialogue.visible or (is_instance_valid(_game_system_menu) and _game_system_menu.visible) or (is_instance_valid(_map_screen) and _map_screen.visible):
		return
	if (is_instance_valid(_inventory_view) and _inventory_view.visible):
		_inventory_view.close_by_player()
	else:
		_ensure_inventory_view()
		_inventory_view.open_for(game_session)
		_game_command_bar.visible = false
		_dpad.visible = false


func _open_energy_source(id: String) -> void:
	if not _movement_input_allowed() or _canvas.is_player_moving():
		return
	var result := game_session.execute(GameAction.interact_energy_source(id))
	if result.accepted:
		_present_action_result(game_session, result)


func _open_ground_loot(container_id: String) -> void:
	if _trap_playback_active or _canvas.is_player_moving():
		return
	if not is_play_mode or game_session == null or _combat_active or _victory_view != null or _game_dialogue.visible or (is_instance_valid(_inventory_view) and _inventory_view.visible) or (is_instance_valid(_ground_loot_view) and _ground_loot_view.visible) or (is_instance_valid(_game_system_menu) and _game_system_menu.visible) or (is_instance_valid(_map_screen) and _map_screen.visible):
		return
	var container: Dictionary = game_session.ground_container_by_id(container_id)
	if container.is_empty():
		return
	var cell := Vector2i(int(container["x"]), int(container["y"]))
	if absi(cell.x - game_session.player_pos.x) + absi(cell.y - game_session.player_pos.y) > 1:
		return
	_ensure_ground_loot_view()
	_ground_loot_view.open_for(game_session, container_id)
	_game_command_bar.visible = false
	_dpad.visible = false


func _on_ground_loot_closed() -> void:
	if is_play_mode and not _combat_active and _victory_view == null:
		_game_command_bar.visible = true
		_dpad.visible = true
		_canvas.grab_focus()


func _on_ground_loot_changed() -> void:
	_canvas.queue_redraw()
	_refresh_stats()
	_refresh_map_overlays()


func _open_merchant_shop() -> void:
	if not is_play_mode or game_session == null or not game_session.merchant_shop_open or (is_instance_valid(_inventory_view) and _inventory_view.visible):
		return
	_clear_held_movement()
	_game_command_bar.hide()
	_dpad.hide()
	_ensure_inventory_view()
	_inventory_view.open_shop(game_session)


func _on_inventory_closed() -> void:
	if game_session != null and game_session.merchant_shop_open:
		game_session.close_merchant_shop()
		_refresh_stats()
		_refresh_map_overlays()
		_show_next_game_message()
	if is_play_mode and not _combat_active and _victory_view == null:
		_game_command_bar.visible = true
		_dpad.visible = true
		_canvas.grab_focus()


func _on_inventory_use_requested(item_id: String, bag_index: int) -> void:
	if not is_play_mode or game_session == null or not (is_instance_valid(_inventory_view) and _inventory_view.visible):
		return
	var previous_vision: int = game_session.hero.vision_bonus if game_session.hero != null and game_session.hero.has_vision_effect() else 0
	var result: Dictionary = game_session.execute(GameAction.use_item(item_id, game_session._inventory_equipment_member(), bag_index)).item_result
	_inventory_view.show_use_result(item_id, str(result.get("message", "")))
	if bool(result.get("used", false)):
		_refresh_stats()
		var current_vision: int = game_session.hero.vision_bonus if game_session.hero != null and game_session.hero.has_vision_effect() else 0
		if current_vision > 0 and _canvas.zoom != DungeonCanvas.PLAY_VISION_MIN_ZOOM:
			_canvas.zoom = DungeonCanvas.PLAY_VISION_MIN_ZOOM
			_canvas.center_on_cell(game_session.player_pos)
		if previous_vision != current_vision:
			_canvas.queue_redraw()
			_refresh_map_overlays()


func _show_game_event(message: String) -> void:
	# Очевидные действия попадают лишь в технический лог.
	_set_status(message)
	if message.begins_with("Дверь заперта"):
		_game_notice.show_message("Нужен ключ")


func _collect_game_messages() -> void:
	if game_session == null:
		return
	for event in game_session.take_message_events():
		_pending_game_messages.append(event)
	_show_next_game_message()


func _show_next_game_message() -> void:
	if _game_dialogue.visible or (is_instance_valid(_inventory_view) and _inventory_view.visible) or _pending_game_messages.is_empty():
		return
	var event: Dictionary = _pending_game_messages.pop_front()
	_active_game_message = event
	if str(event.get("activation", "")) in ["trap_choice", "trap_reaction", "door_trap", "trap_result", "portal_choice", "energy_source_choice", "merchant_choice"]:
		_clear_held_movement()
	_game_dialogue.show_event(event)


func _on_game_choice_selected(choice: String, actor_index: int) -> void:
	var interaction_id: int = int(_active_game_message.get("interaction_id", 0))
	_active_game_message = {}
	if not is_play_mode or game_session == null or interaction_id == 0:
		return
	_clear_held_movement()
	var result: GameActionResult = game_session.execute(GameAction.choose(interaction_id, choice, actor_index))
	_canvas.grab_focus()
	_present_action_result(game_session, result)


func _on_game_dialogue_closed() -> void:
	var closed_event: Dictionary = _active_game_message
	_active_game_message = {}
	if str(closed_event.get("activation", "")) == "door_trap" and is_play_mode and game_session != null:
		var result: GameActionResult = game_session.execute(GameAction.choose(int(closed_event.get("interaction_id", 0)), "continue"))
		if result.accepted:
			var shot := AudioStreamPlayer.new()
			shot.bus = &"SFX"
			shot.stream = DOOR_CROSSBOW_SOUND
			add_child(shot)
			shot.finished.connect(shot.queue_free)
			shot.play()
		_present_action_result(game_session, result)
		return
	if not _pending_game_messages.is_empty():
		_show_next_game_message()
	elif is_play_mode and game_session != null and game_session.merchant_shop_open:
		_open_merchant_shop()
	elif is_play_mode and game_session != null and game_session.has_pending_encounter():
		_start_combat()
	elif game_session != null and game_session.is_completed:
		_show_victory_view()
	elif is_play_mode:
		_canvas.grab_focus()

## Триггеры пока отправляют события только в консоль разработчика.
## Авторские сообщения выводятся отдельно, только по указанию автора.
func _log_trigger_events() -> void:
	if game_session == null:
		return
	_log_events(game_session.take_trigger_events())


func _log_events(events: Array[Dictionary]) -> void:
	for event in events:
		var cell: Vector2i = event["position"]
		var event_id := str(event["event_id"])
		if event_id.is_empty():
			_set_status("Сработал триггер на клетке (%d, %d)." % [cell.x, cell.y])
		else:
			_set_status("Сработал триггер «%s» на клетке (%d, %d)." % [event_id, cell.x, cell.y])


func _try_move_player(dx: int, dy: int) -> void:
	if not _movement_input_allowed() or (is_instance_valid(_ground_loot_view) and _ground_loot_view.visible) or _canvas.is_player_moving():
		return
	if game_session.has_pending_encounter():
		return
	var result: GameActionResult = game_session.execute(GameAction.move(Vector2i(dx, dy)))
	_present_action_result(game_session, result)


func _present_action_result(moving_session: GameSession, result: GameActionResult) -> void:
	if moving_session.has_pending_arrival():
		if not result.trap_visuals.is_empty() and _canvas.play_trap_visuals(result.trap_visuals, result.previous_position):
			_trap_playback_active = true
			_clear_held_movement()
			await _canvas.trap_playback_finished
			if not _trap_playback_active or not is_play_mode or game_session != moving_session:
				return
			_trap_playback_active = false
		if (moving_session.hero == null or not moving_session.hero.has_vision_effect()) and _canvas.zoom < DungeonCanvas.PLAY_MIN_ZOOM:
			_canvas.zoom = DungeonCanvas.PLAY_MIN_ZOOM
		_canvas.animate_player_step(result.previous_position, moving_session.pending_arrival_cell())
		await _canvas.player_step_finished
		if not is_play_mode or game_session != moving_session:
			return
		var arrival := GameActionResolver.monster_encounter(moving_session) if moving_session.has_pending_encounter() else GameActionResolver.complete_arrival(moving_session)
		arrival.messages = result.messages + arrival.messages
		arrival.triggers = result.triggers + arrival.triggers
		arrival.damage = result.damage + arrival.damage
		arrival.casualties = result.casualties + arrival.casualties
		arrival.opened_chest_ids = result.opened_chest_ids + arrival.opened_chest_ids
		result = arrival
	if not result.accepted and result.message.is_empty() and result.messages.is_empty():
		# Повторно показать ещё актуальное взаимодействие после отклонённого ответа.
		if moving_session.pending_interaction != null and not _game_dialogue.visible:
			var pending: PendingInteraction = moving_session.pending_interaction
			for message in _pending_game_messages:
				if int(message.get("interaction_id", 0)) == pending.id:
					_show_next_game_message()
					return
			_pending_game_messages.append(pending.presentation.duplicate(true))
			_show_next_game_message()
		return
	_pending_game_messages.append_array(result.messages)
	_canvas.set_deferred_chest_visuals(result.opened_chest_ids)
	if result.discovered_trap or result.stop_movement:
		_clear_held_movement()
	var played_effect: bool = not result.trap_visuals.is_empty() and _canvas.play_trap_visuals(result.trap_visuals, result.position)
	if played_effect:
		_trap_playback_active = true
		_clear_held_movement()
		await _canvas.trap_playback_finished
		if not _trap_playback_active or not is_play_mode or game_session != moving_session:
			return
		_trap_playback_active = false
	elif result.moved and result.previous_position != result.position:
		if (moving_session.hero == null or not moving_session.hero.has_vision_effect()) and _canvas.zoom < DungeonCanvas.PLAY_MIN_ZOOM:
			_canvas.zoom = DungeonCanvas.PLAY_MIN_ZOOM
		_canvas.animate_player_step(result.previous_position, result.position)
		await _canvas.player_step_finished
		if not is_play_mode or game_session != moving_session:
			return
	_canvas.set_deferred_chest_visuals([])
	_canvas.queue_redraw()
	_refresh_map_overlays()
	_refresh_stats()
	_flash_damage_events(result.damage)
	if not result.trap_result.is_empty():
		_game_notice.show_message(result.trap_result)
	_log_events(result.triggers)
	if not result.casualties.is_empty():
		_show_defeat_view(result.casualties)
		return
	_show_next_game_message()
	if _game_dialogue.visible:
		return
	if moving_session.merchant_shop_open:
		_open_merchant_shop()
		return
	if result.status == GameActionResult.Status.BATTLE_STARTED:
		_start_combat()
		return
	if result.status in [GameActionResult.Status.FLOOR_EXIT, GameActionResult.Status.SESSION_COMPLETED]:
		_show_victory_view()
		return
	var ground: Dictionary = moving_session.ground_container_at(moving_session.player_pos)
	if not ground.is_empty() and moving_session.pending_interaction == null:
		_open_ground_loot(str(ground["id"]))
		return
	if not result.message.is_empty():
		_show_game_event(result.message)

## При встрече камера приближается к противнику, затем открывается
## отдельная сцена боя поверх карты. Исследование остаётся в памяти.
func _start_combat() -> void:
	if _combat_active or game_session == null or not game_session.has_pending_encounter() or game_session.active_combat == null:
		return
	_clear_held_movement()
	_combat_active = true
	_game_command_bar.visible = false
	_dpad.visible = false
	_mini_map.visible = false
	_hero_hud.visible = false
	_game_notice.clear()
	_pre_combat_zoom = _canvas.zoom
	var original_offset: Vector2 = _canvas.camera_offset
	var focus_zoom: float = minf(_pre_combat_zoom * 1.25, DungeonCanvas.PLAY_MAX_ZOOM * 1.4)
	var target_center: Vector2 = (game_session.encounter_visual_cell + Vector2.ONE * 0.5) * DungeonCanvas.TILE_SIZE
	var target_offset: Vector2 = _canvas.size * 0.5 - target_center * focus_zoom
	_combat_camera_tween = create_tween()
	_combat_camera_tween.tween_method(
		_animate_combat_camera.bind(_pre_combat_zoom, focus_zoom, original_offset, target_offset),
		0.0, 1.0, 0.28
	).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_combat_camera_tween.finished.connect(_show_combat_view)


func _animate_combat_camera(progress: float, from_zoom: float, to_zoom: float, from_offset: Vector2, to_offset: Vector2) -> void:
	_canvas.zoom = lerpf(from_zoom, to_zoom, progress)
	_canvas.camera_offset = from_offset.lerp(to_offset, progress)
	_canvas.queue_redraw()


func _show_combat_view() -> void:
	if not _combat_active or game_session == null or game_session.active_combat == null:
		return
	_battle_view = (load("res://scenes/ui/battle/battle_view.tscn") as PackedScene).instantiate() as BattleView
	_canvas_host.add_child(_battle_view)
	if not standalone_game:
		_add_battle_menu_button()
	_battle_view.battle_won.connect(_finish_combat)
	_battle_view.battle_lost.connect(_lose_combat)
	_battle_view.combat_log_line.connect(_append_combat_log)
	_battle_view.item_use_requested.connect(_on_battle_item_requested)
	_battle_view.begin(game_session.active_combat, game_session.hero, game_session)
	_battle_view.bind_combat_items(game_session)



func _add_battle_menu_button() -> void:
	var button := Button.new()
	button.name = "BattleMenuButton"
	button.icon = preload("res://assets/hud/menu.png")
	button.expand_icon = true
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.tooltip_text = "Меню"
	button.custom_minimum_size = Vector2(44, 44)
	button.anchor_left = 1.0
	button.anchor_right = 1.0
	button.offset_left = -60.0
	button.offset_right = -16.0
	button.offset_top = 12.0
	button.offset_bottom = 56.0
	button.z_index = 10
	button.pressed.connect(_open_game_system_menu)
	_battle_view.add_child(button)


func _on_battle_item_requested(item_id: String) -> void:
	if game_session == null or _battle_view == null or not _combat_active:
		return
	var result: GameActionResult = game_session.execute(GameAction.battle_item(item_id))
	_battle_view.show_combat_item_result(result.item_result, game_session, result)
	if result.accepted:
		_refresh_stats()


func _finish_combat() -> void:
	if not _combat_active or game_session == null or _battle_view == null:
		return
	var battle: BattleState = _battle_view.current_battle_state()
	if battle == null or not battle.is_victory:
		return
	var result: GameActionResult = _battle_view.completion_result()
	if result == null or not result.accepted:
		return
	_battle_view.queue_free()
	_battle_view = null
	_combat_active = false
	_canvas.zoom = _pre_combat_zoom
	_canvas.center_on_cell(game_session.player_pos)
	_game_command_bar.visible = true
	_dpad.visible = true
	_mini_map.visible = _minimap_enabled
	_hero_hud.visible = true
	_canvas.grab_focus()
	_present_action_result(game_session, result)


func _lose_combat() -> void:
	if not _combat_active or game_session == null or _battle_view == null:
		return
	var result: GameActionResult = _battle_view.completion_result()
	if result == null or not result.accepted:
		return
	var audio := GameAudioManager.instance(get_tree())
	if audio != null:
		audio.stop_ambience()
	_battle_view.queue_free()
	_battle_view = null
	_combat_active = false
	_canvas.zoom = _pre_combat_zoom
	_canvas.center_on_cell(game_session.player_pos)
	_present_action_result(game_session, result)


func _show_defeat_view(casualties: Array[HeroState]) -> void:
	if not is_play_mode or game_session == null or casualties.is_empty() or _victory_view != null:
		return
	_clear_held_movement()
	_dpad.visible = false
	_game_command_bar.visible = false
	_mini_map.visible = false
	_hero_hud.visible = false
	_game_notice.clear()
	_pending_next_map = null
	_victory_view = (load("res://scenes/ui/gameplay/victory_view.tscn") as PackedScene).instantiate() as VictoryView
	add_child(_victory_view)
	_victory_view.editor_requested.connect(_stop_play_mode)
	if standalone_game:
		_victory_view.set_exit_text("В меню" if game_session.is_party_defeated() else "Сохранить и выйти")
	if game_session.is_party_defeated():
		if _is_adventure_game() and game_session.save_slot_id() > 0 and not game_session.flush_autosave():
			_game_notice.show_message(game_session._autosave.last_error)
		if _is_adventure_game():
			_victory_view.show_adventure_game_over(game_session)
		else:
			_victory_view.show_game_over(game_session.steps, casualties)
	else:
		_victory_view.retry_requested.connect(_continue_after_defeat)
		_victory_view.show_party_defeat(game_session.steps, casualties, game_session.hero)


func _continue_after_defeat() -> void:
	if game_session == null or game_session.is_party_defeated() or _victory_view == null or not _victory_view.is_party_defeat:
		return
	_remove_victory_view()
	_game_command_bar.visible = true
	_dpad.visible = true
	_mini_map.visible = _minimap_enabled
	_hero_hud.visible = true
	_refresh_stats()
	_refresh_map_overlays()
	_canvas.grab_focus()
	_log_trigger_events()
	_collect_game_messages()
	if _game_dialogue.visible:
		return
	if game_session.has_pending_encounter():
		_start_combat()
		return
	if game_session.is_completed:
		_show_victory_view()
		return
	var ground: Dictionary = game_session.ground_container_at(game_session.player_pos)
	if not ground.is_empty():
		_open_ground_loot(str(ground["id"]))
	if not game_session.last_event_message.is_empty():
		_show_game_event(game_session.last_event_message)


func _campaign_transition_allowed(map_id: String) -> bool:
	if game_session == null or not game_session.is_map_in_campaign(map_id):
		return false
	if not _official_source_path.is_empty() and not standalone_game:
		var source: CampaignDefinition = OfficialCampaignLibrary.source_campaign(map_data.map_id)
		return DeveloperMode.is_enabled() and source != null and source.map_ids.has(map_id)
	if game_session.campaign_id.is_empty():
		return true
	var maps: Dictionary = SavedMapLibrary.load_for_game(_progress_maps_directory)
	var campaigns: Dictionary = _campaign_library.load_for_game(maps)
	var campaign: CampaignDefinition = campaigns.get(game_session.campaign_id) as CampaignDefinition
	return campaign != null and campaign.map_ids.has(game_session.map_data.map_id) and campaign.map_ids.has(map_id)


func _show_victory_view() -> void:
	if not is_play_mode or game_session == null or _victory_view != null or _game_dialogue.visible:
		return
	if _is_adventure_game() and not game_session.can_confirm_adventure_exit() and game_session.expedition.stage != ExpeditionState.CREDIT:
		return
	_clear_held_movement()
	_pending_next_map = null
	var target_id: String = game_session.next_map_id()
	if not target_id.is_empty():
		if not _campaign_transition_allowed(target_id):
			game_session.execute(GameAction.cancel_exit())
			_game_notice.show_message("Переход за пределы кампании запрещён")
			_set_status("Целевая карта не принадлежит текущей кампании.")
			return
		var linked: DungeonMap = game_session.known_map(target_id)
		if linked == null:
			linked = _find_linked_map(target_id)
		if linked == null:
			game_session.execute(GameAction.cancel_exit())
			_game_notice.show_message("Подземелье для перехода не найдено")
			_set_status("Связанное подземелье не найдено. Проверь выбор карты у выхода.")
			return
		if not game_session.can_enter_next_map(linked):
			var is_return: bool = str(game_session.current_exit().get("type", "")) == "stairs_up"
			game_session.execute(GameAction.cancel_exit())
			_game_notice.show_message("Место подъёма недоступно" if is_return else "Точка появления героя недоступна")
			_set_status("Переход невозможен: проверь лестницу на предыдущем этаже." if is_return else "Переход невозможен: проверь точку старта на целевой карте.")
			return
		_pending_next_map = linked
	_dpad.visible = false
	_game_command_bar.visible = false
	_mini_map.visible = false
	_hero_hud.visible = false
	_game_notice.clear()
	_victory_view = (load("res://scenes/ui/gameplay/victory_view.tscn") as PackedScene).instantiate() as VictoryView
	add_child(_victory_view)
	if _is_adventure_game():
		_victory_view.retry_requested.connect(_finish_adventure_raid.bind(_victory_view, game_session))
		_victory_view.editor_requested.connect(_leave_adventure_exit_view.bind(_victory_view, game_session))
		if game_session.expedition.stage == ExpeditionState.CREDIT:
			_victory_view.show_adventure_credited(game_session.steps)
		else:
			_victory_view.show_adventure_exit_confirmation()
			_set_status("Выход найден.")
		return
	elif _pending_next_map != null:
		_victory_view.retry_requested.connect(_enter_next_floor)
	else:
		_victory_view.retry_requested.connect(_restart_test_after_victory)
	_victory_view.editor_requested.connect(_stop_play_mode)
	if standalone_game:
		_victory_view.set_exit_text("В меню" if game_session.is_party_defeated() else "Сохранить и выйти")
	if _pending_next_map != null:
		_victory_view.show_floor_transition(game_session.steps, _pending_next_map.display_name)
		_set_status("Следующий уровень: %s." % _pending_next_map.display_name)
	else:
		_victory_view.show_result(game_session.steps)
		_set_status("Приключение завершено: выход найден.")

func _enter_next_floor() -> void:
	if game_session == null or _pending_next_map == null:
		return
	var next_map: DungeonMap = _pending_next_map
	var result: GameActionResult = game_session.execute(GameAction.enter_floor(next_map)) if _campaign_transition_allowed(next_map.map_id) else GameActionResult.new()
	if not result.accepted:
		game_session.execute(GameAction.cancel_exit())
		_pending_next_map = null
		_remove_victory_view()
		_dpad.visible = true
		_hero_hud.visible = true
		_game_command_bar.visible = true
		_mini_map.visible = _minimap_enabled
		_canvas.grab_focus()
		_game_notice.show_message("Переход невозможен")
		_set_status("Переход не выполнен: карта или точка прибытия изменилась.")
		return
	_pending_next_map = null
	_remove_victory_view()
	_canvas.set_map(game_session.map_data)
	_canvas.set_game_session(game_session)
	_canvas.zoom = DungeonCanvas.PLAY_START_ZOOM
	_canvas.center_on_cell(game_session.player_pos)
	_mini_overview.show_session(game_session)
	_dpad.visible = true
	_hero_hud.visible = true
	_game_command_bar.visible = true
	_mini_map.visible = _minimap_enabled
	_canvas.grab_focus()
	_canvas.queue_redraw()
	_refresh_stats()
	_refresh_map_overlays()
	_pending_game_messages.append_array(result.messages)
	_log_events(result.triggers)
	_show_next_game_message()
	_set_status("Ты вошёл в «%s»." % game_session.map_data.display_name)
	_log_generation_report()


func _finish_adventure_raid(view: VictoryView, session: GameSession) -> void:
	if not is_play_mode or _victory_view != view or game_session != session or not _is_adventure_game():
		return
	if session.expedition.stage != ExpeditionState.CREDIT and not session.adventure_credit_exit(session.expedition.revision):
		return
	_canvas.set_game_session(null)
	_canvas.hide()
	view.show_adventure_credited(session.steps)
	_stop_play_mode(true, true)


func _leave_adventure_exit_view(view: VictoryView, session: GameSession) -> void:
	if not is_play_mode or _victory_view != view or game_session != session or not _is_adventure_game():
		return
	if session.expedition.stage == ExpeditionState.CREDIT:
		_stop_play_mode()
		return
	if not view.is_exit_confirmation or not session.execute(GameAction.cancel_exit()).accepted:
		return
	_clear_held_movement()
	_remove_victory_view()
	_update_mode_ui()
	_refresh_stats()
	_refresh_map_overlays()
	_canvas.grab_focus()
	var ground := session.ground_container_at(session.player_pos)
	if not ground.is_empty():
		_open_ground_loot(str(ground["id"]))


func _restart_test_after_victory() -> void:
	if _is_adventure_game():
		return
	if standalone_game:
		if not save_before_exit():
			return
		var store := game_session._autosave.store
		var maps := game_session._autosave.maps
		var start_map := maps.get(game_session._party_start_map_id) as DungeonMap
		var heroes: Array[String] = []
		for member in game_session.party + game_session.fallen_heroes:
			if not heroes.has(member.definition.hero_id):
				heroes.append(member.definition.hero_id)
		var next := GameSession.start_for_party(start_map, heroes) if start_map != null else null
		if next != null and not game_session.campaign_id.is_empty():
			var campaign := store.campaign_library.load_for_game(maps).get(game_session.campaign_id) as CampaignDefinition
			if not next.set_campaign(campaign):
				next = null
		if next == null or not store.save_game(next, maps):
			_on_autosave_failed(store.last_error if next != null else "Не удалось начать новое прохождение.")
			return
		next.enable_autosave(store, maps, true)
		_stop_play_mode(false)
		_set_map(start_map)
		_startup_game_session = next
		_startup_campaign = null
	else:
		_stop_play_mode(false)
	_start_play_mode()


func _remove_victory_view() -> void:
	if _victory_view != null:
		_victory_view.dismiss_exit_confirmation()
		_victory_view.queue_free()
		_victory_view = null


func _abort_combat() -> void:
	if _combat_camera_tween != null and _combat_camera_tween.is_running():
		_combat_camera_tween.kill()
	_combat_camera_tween = null
	if _battle_view != null:
		_battle_view.queue_free()
		_battle_view = null
	_combat_active = false


func _input(event: InputEvent) -> void:
	if (is_instance_valid(_generation_popup) and _generation_popup.visible) or (is_instance_valid(_population_popup) and _population_popup.visible) or (is_instance_valid(_reward_popup) and _reward_popup.visible) or (is_instance_valid(_trap_generation_popup) and _trap_generation_popup.visible):
		return
	if _trap_playback_active:
		var skip: bool = event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]
		skip = skip or (event is InputEventScreenTouch and event.pressed)
		skip = skip or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and event.device != InputEvent.DEVICE_ID_EMULATION)
		if skip:
			_canvas.skip_trap_playback()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and is_play_mode:
		var direction := _direction_for_key(event.keycode)
		if direction != Vector2i.ZERO:
			if not event.pressed:
				_held_move_keys.erase(event.keycode)
				_blocked_hold_direction = Vector2i.ZERO
				get_viewport().set_input_as_handled()
				return
			if event.echo:
				get_viewport().set_input_as_handled()
				return
	if not is_play_mode and not standalone_game and is_instance_valid(_canvas) and _canvas.is_visible_in_tree() and event is InputEventKey:
		var focused := get_viewport().gui_get_focus_owner()
		if not (focused is LineEdit or focused is TextEdit) and _canvas.handle_zoom_shortcut(event):
			get_viewport().set_input_as_handled()
			return
	if event is InputEventKey and event.pressed and not event.echo:
		if is_play_mode:
			if (is_instance_valid(_map_screen) and _map_screen.visible):
				if event.keycode in [KEY_ESCAPE, KEY_M]:
					_map_screen.dismiss_by_player()
				get_viewport().set_input_as_handled()
				return
			if event.keycode == KEY_M and not _combat_active and _victory_view == null:
				_toggle_map_screen()
				get_viewport().set_input_as_handled()
				return
			if (is_instance_valid(_game_system_menu) and _game_system_menu.visible):
				if event.keycode == KEY_ESCAPE:
					if _game_system_menu.settings_open():
						_game_system_menu.close_settings()
					else:
						_close_game_system_menu()
					get_viewport().set_input_as_handled()
				elif event.keycode in [KEY_I, KEY_W, KEY_A, KEY_S, KEY_D]:
					get_viewport().set_input_as_handled()
				return
			if (is_instance_valid(_inventory_view) and _inventory_view.visible):
				if event.keycode in [KEY_ESCAPE, KEY_I]:
					_inventory_view.close_by_player()
					get_viewport().set_input_as_handled()
				elif event.keycode in [KEY_W, KEY_A, KEY_S, KEY_D]:
					get_viewport().set_input_as_handled()
				return
			if event.keycode == KEY_I and not _combat_active and _victory_view == null and not _game_dialogue.visible:
				_toggle_inventory()
				get_viewport().set_input_as_handled()
				return
			if _game_dialogue.visible:
				if _game_dialogue.has_choices():
					if event.keycode == KEY_ESCAPE:
						_game_dialogue.dismiss_by_player()
					elif event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_TAB]:
						return
				elif event.keycode in [KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER]:
					_game_dialogue.dismiss_by_player()
				get_viewport().set_input_as_handled()
				return
			if _victory_view != null:
				if event.keycode == KEY_ESCAPE:
					if _victory_view.is_party_defeat:
						_continue_after_defeat()
					elif _victory_view.is_exit_confirmation:
						_leave_adventure_exit_view(_victory_view, game_session)
					else:
						_stop_play_mode()
					get_viewport().set_input_as_handled()
				elif event.keycode in [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_W, KEY_A, KEY_S, KEY_D]:
					get_viewport().set_input_as_handled()
				return
			if _combat_active:
				if event.keycode == KEY_ESCAPE:
					_open_game_system_menu()
					get_viewport().set_input_as_handled()
				elif event.keycode in [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_W, KEY_A, KEY_S, KEY_D]:
					get_viewport().set_input_as_handled()
				return
			match event.keycode:
				KEY_ESCAPE:
					_open_game_system_menu()
					get_viewport().set_input_as_handled()
				KEY_UP, KEY_W, KEY_DOWN, KEY_S, KEY_LEFT, KEY_A, KEY_RIGHT, KEY_D:
					if not _held_move_keys.has(event.keycode):
						_held_move_keys.append(event.keycode)
						_blocked_hold_direction = Vector2i.ZERO
						_advance_held_move()
					get_viewport().set_input_as_handled()
		else:
			var focused := get_viewport().gui_get_focus_owner()
			if (focused is LineEdit or focused is TextEdit) and (event.ctrl_pressed or event.meta_pressed) and event.keycode in [KEY_Z, KEY_Y]:
				return
			if (event.ctrl_pressed or event.meta_pressed) and event.keycode == KEY_Z:
				if event.shift_pressed:
					_redo_edit()
				else:
					_undo_edit()
				get_viewport().set_input_as_handled()
			elif (event.ctrl_pressed or event.meta_pressed) and event.keycode == KEY_Y:
				_redo_edit()
				get_viewport().set_input_as_handled()
			elif event.keycode == KEY_ESCAPE and _canvas.has_move_selection():
				_canvas.cancel_move_selection()
				get_viewport().set_input_as_handled()
			elif event.keycode == KEY_S and (event.ctrl_pressed or event.meta_pressed):
				_save_internal()
				get_viewport().set_input_as_handled()
