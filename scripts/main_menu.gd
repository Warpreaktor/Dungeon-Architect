class_name MainMenu
extends Control

signal transition_finished
signal exit_requested
signal editor_requested
signal content_workshop_requested
signal game_requested(data: DungeonMap, hero_ids: Array[String], campaign: CampaignDefinition)
signal continue_game_requested(session: GameSession)

@onready var _curtain: ColorRect = $TransitionCurtain
@onready var _artwork: Node2D = $Artwork
@onready var _background: Sprite2D = $Artwork/Background
@onready var _veil: ColorRect = $Artwork/Veil
@onready var _ambience: Node2D = $Artwork/Ambience
@onready var _tunnel_fog: ColorRect = $Artwork/Ambience/TunnelFog
@onready var _campaign_artwork: Node2D = $CampaignArtwork
@onready var _campaign_background: Sprite2D = $CampaignArtwork/Background
@onready var _campaign_veil: ColorRect = $CampaignArtwork/Veil
@onready var _campaign_ambience: Node2D = $CampaignArtwork/Ambience
@onready var _campaign_tunnel_fog: ColorRect = $CampaignArtwork/Ambience/TunnelFog
@onready var _safe_area: MarginContainer = $SafeArea
@onready var _logo: TextureRect = %Logo
@onready var _card: PanelContainer = %Card
@onready var _home: VBoxContainer = %HomeActions
@onready var _play_actions: VBoxContainer = %PlayActions
@onready var _mode_actions: VBoxContainer = %ModeActions
@onready var _mode_title: Label = %ModeTitle
@onready var _new_game_button: Button = %NewGameButton
@onready var _load_game_button: Button = %LoadGameButton
@onready var _library: VBoxContainer = %Library
@onready var _library_title: Label = %LibraryTitle
@onready var _library_layout: BoxContainer = %LibraryBody
@onready var _entry_list_title: Label = %EntryListTitle
@onready var _entry_scroll: ScrollContainer = %EntryScroll
@onready var _entry_list: VBoxContainer = %EntryList
@onready var _preview_title: Label = %PreviewTitle
@onready var _preview_frame: PanelContainer = %PreviewFrame
@onready var _preview_image: TextureRect = %PreviewImage
@onready var _preview_name: Label = %PreviewName
@onready var _preview_meta: Label = %PreviewMeta
@onready var _no_maps: Label = %NoMaps
@onready var _error_message: Label = %ErrorMessage
@onready var _start_button: Button = %StartButton
@onready var _hero_selection: HeroSelection = %HeroSelection
@onready var _continue_game_button: Button = %ContinueGameButton
@onready var _home_error: Label = %HomeError
const INTRO_FADE_SECONDS := 1.1
const INTRO_MUSIC_FADE_SECONDS := INTRO_FADE_SECONDS * 2.0
const SCREEN_FADE_SECONDS := 0.45
const ASH_SECONDS := 0.44
const ASH_STAGGER := 0.04
const LIBRARY_CAMPAIGNS := 0
const LIBRARY_PERSONAL := 1
const DEFAULT_CAMPAIGN_COVER: Texture2D = preload("res://assets/campaigns/default_cover.png")
const CAMPAIGN_COVER_DIRECTORY := "res://assets/campaigns/"
const TUNNEL_FOG_BOUNDS := Rect2(0.49, 0.46, 0.34, 0.32)
const CAMPAIGN_TUNNEL_FOG_BOUNDS := Rect2(0.38, 0.25, 0.25, 0.58)
const CAMPFIRE_ANCHOR := Vector2(0.44258, 0.72051)
const FIRE_ANCHORS := {
	"Campfire": CAMPFIRE_ANCHOR,
	"TorchLeft": Vector2(0.56400, 0.36663),
	"TorchRight": Vector2(0.80622, 0.34431),
	"TunnelTorchNear": Vector2(0.68062, 0.44633),
	"TunnelTorchFar": Vector2(0.71651, 0.47715),
	"Lantern": Vector2(0.11722, 0.47184)
}


const CAMPAIGN_FIRE_ANCHORS := {
	"TorchFrontLeft": Vector2(0.33074, 0.38257),
	"TorchFrontRight": Vector2(0.66806, 0.38257),
	"TorchMidLeftA": Vector2(0.40431, 0.46121),
	"TorchMidRightA": Vector2(0.59330, 0.46121),
	"TorchMidLeftB": Vector2(0.46172, 0.53454),
	"TorchMidRightB": Vector2(0.53408, 0.53454),
	"TorchDeepLeft": Vector2(0.48983, 0.58874),
	"TorchDeepRight": Vector2(0.51017, 0.58874)
}

var _selected_category: String = PlaythroughCategory.CAMPAIGN
var _library_mode: int = LIBRARY_CAMPAIGNS
var _personal_maps: Array[DungeonMap] = []
var _selected_game_map: DungeonMap
var _selected_campaign_id: String = ""
var _campaign_library: CampaignLibrary = CampaignLibrary.new()
var _campaigns: Array[CampaignDefinition] = []
var _save_store: ProgressSaveStore = ProgressSaveStore.new()
var _maps_directory: String = SavedMapLibrary.DIRECTORY
var _maps_by_id: Dictionary = {}

var _library_covers: Array[Texture2D] = []
var _library_entries: Array[Button] = []
var _selected_library_index: int = -1
var _entry_group: ButtonGroup = ButtonGroup.new()
var _panel_style := StyleBoxFlat.new()
var _menu_style := StyleBoxEmpty.new()
var _preview_style := StyleBoxFlat.new()
var _entry_style := StyleBoxFlat.new()
var _entry_hover_style := StyleBoxFlat.new()
var _entry_selected_style := StyleBoxFlat.new()
var _entry_focus_style := StyleBoxFlat.new()
var _audio_dialog: AcceptDialog
var _transitioning := false
var _slots: PlaythroughSlots
var _slot_creating := false
var _pending_slot: int = 0
var _pending_slot_token: String = ""
var _adventure_stage: MarginContainer
var _shop_view: InventoryView
var _adventure_loading: AdventureLoadingScreen
var _adventure_results: AdventureRaidResults
var _record_board: AdventureRecordBoard
var _adventure_stage_title: Label
var _adventure_stage_panel: PanelContainer
var _adventure_difficulty_panel_style: StyleBoxFlat
var _adventure_difficulty_area: Control
var _adventure_offer_selection: AdventureOfferSelection
var _adventure_name: ExpeditionNameEdit
var _adventure_difficulty_picker: AdventureDifficultyPicker
var _adventure_difficulty_save_pending := false
var _adventure_continue: StoneMenuButton
var _adventure_stage_back: StoneMenuButton
var _adventure_stage_session: GameSession
var _offer_thread: Thread
var _content_worker := ExpeditionGenerationWorker.new()
var _adventure_launch_requested := false
var _adventure_launch_scope: Dictionary = {}
var _offer_cancellation: DungeonGenerationService.Cancellation
var _offer_job: Dictionary = {}
var _offer_retry: Button
var _offer_error: String = ""


func _ready() -> void:
	%PlayButton.pressed.connect(_animate_play_menu)
	%AudioSettingsButton.pressed.connect(_open_audio_settings)
	_build_audio_settings()
	%CampaignButton.pressed.connect(_animate_mode_menu.bind(PlaythroughCategory.CAMPAIGN))
	%AdventureButton.pressed.connect(_animate_mode_menu.bind(PlaythroughCategory.ADVENTURE))
	%ModeBackButton.pressed.connect(_animate_mode_back)
	_new_game_button.pressed.connect(_new_game)
	_load_game_button.pressed.connect(_load_saved_game)
	%RecordsButton.pressed.connect(_open_records)
	%ExitButton.pressed.connect(_request_exit)
	%PlayBackButton.pressed.connect(_animate_home_menu)
	%PersonalMapsButton.pressed.connect(func() -> void: _animate_library(LIBRARY_PERSONAL))
	_continue_game_button.pressed.connect(_continue_saved_game)
	%EditorButton.pressed.connect(_request_editor)
	%ContentWorkshopButton.visible = DeveloperMode.is_enabled()
	%ContentWorkshopButton.pressed.connect(_request_content_workshop)
	%BackButton.pressed.connect(_animate_library_back)
	_start_button.pressed.connect(_start_selected)
	_entry_group.allow_unpress = false
	_hero_selection.party_chosen.connect(_launch_selected_party)
	_hero_selection.back_requested.connect(_on_hero_selection_back)
	_hero_selection.hiring_finished.connect(_show_adventure_stage)
	_hero_selection.visibility_changed.connect(_update_selection_screen)
	_build_slot_screens()
	_shop_view = preload("res://scenes/inventory_view.tscn").instantiate() as InventoryView
	_shop_view.closed.connect(_leave_adventure_stage)
	_shop_view.shop_start_requested.connect(_start_adventure_from_shop)
	add_child(_shop_view)
	_adventure_loading = preload("res://scenes/adventure_loading_screen.tscn").instantiate() as AdventureLoadingScreen
	_adventure_loading.back_requested.connect(_leave_adventure_stage)
	_adventure_loading.retry_requested.connect(_resume_adventure_departure)
	add_child(_adventure_loading)
	_adventure_results = preload("res://scenes/adventure_raid_results.tscn").instantiate() as AdventureRaidResults
	_adventure_results.continue_requested.connect(_continue_adventure_results)
	_adventure_results.leave_requested.connect(_leave_adventure_stage)
	add_child(_adventure_results)
	_record_board = preload("res://scenes/adventure_record_board.tscn").instantiate() as AdventureRecordBoard
	_record_board.closed.connect(_close_records)
	add_child(_record_board)
	_setup_card_styles()
	_adventure_stage_panel.add_theme_stylebox_override("panel", _panel_style)
	_adventure_difficulty_panel_style = _panel_style.duplicate() as StyleBoxFlat
	_adventure_difficulty_panel_style.bg_color.a = 0.66
	_configure_library_widgets()
	_update_selection_screen()
	get_viewport().size_changed.connect(_resize_layout)
	resized.connect(_resize_layout)
	_resize_layout()
	%PlayButton.grab_focus()
	_intro_fade()


func _input(_event: InputEvent) -> void:
	if _transitioning and is_visible_in_tree():
		get_viewport().set_input_as_handled()


func _begin_transition(opacity: float) -> void:
	_transitioning = true
	_curtain.color.a = opacity
	_curtain.show()


func _end_transition() -> void:
	_curtain.hide()
	_transitioning = false
	transition_finished.emit()


func _fade_to(opacity: float, duration: float) -> void:
	var tween := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(_curtain, "color:a", opacity, duration)
	await tween.finished


func _intro_fade() -> void:
	_begin_transition(1.0)
	await get_tree().process_frame
	await get_tree().process_frame
	var audio: GameAudioManager = GameAudioManager.instance(get_tree())
	if audio != null:
		audio.play_music_category(GameAudioManager.MENU_MUSIC, INTRO_MUSIC_FADE_SECONDS, Tween.TRANS_SINE)
	await _fade_to(0.0, INTRO_FADE_SECONDS)
	_end_transition()


func _visible_stone_buttons(container: Control) -> Array[StoneMenuButton]:
	var buttons: Array[StoneMenuButton] = []
	for child in container.get_children():
		if child is StoneMenuButton and child.visible:
			buttons.append(child)
	return buttons


func _ash_phase(buttons: Array[StoneMenuButton], elapsed: float, reverse: bool) -> void:
	for index in range(buttons.size()):
		var phase: float = clampf((elapsed - index * ASH_STAGGER) / ASH_SECONDS, 0.0, 1.0)
		if reverse:
			phase = 1.0 - phase
		buttons[index].set_ash_phase(minf(phase / 0.64, 1.0), smoothstep(0.48, 1.0, phase))


func _animate_ash(buttons: Array[StoneMenuButton], reverse: bool) -> void:
	if buttons.is_empty():
		return
	var duration: float = ASH_SECONDS + (buttons.size() - 1) * ASH_STAGGER
	_ash_phase(buttons, 0.0, reverse)
	var tween := create_tween()
	tween.tween_method(func(elapsed: float) -> void: _ash_phase(buttons, elapsed, reverse), 0.0, duration, duration)
	await tween.finished


func _swap_action_menu(outgoing: VBoxContainer, incoming: VBoxContainer, change_page: Callable) -> void:
	_begin_transition(0.0)
	var old_buttons: Array[StoneMenuButton] = _visible_stone_buttons(outgoing)
	await _animate_ash(old_buttons, false)
	change_page.call()
	for button in old_buttons:
		button.set_ash_phase(0.0, 0.0)
	var new_buttons: Array[StoneMenuButton] = _visible_stone_buttons(incoming)
	_ash_phase(new_buttons, 0.0, true)
	await get_tree().process_frame
	await get_tree().process_frame
	await _animate_ash(new_buttons, true)
	_end_transition()


func _animate_play_menu() -> void:
	if _transitioning or not _home.visible:
		return
	await _swap_action_menu(_home, _play_actions, _open_play_menu)


func _animate_home_menu() -> void:
	if _transitioning or not _play_actions.visible:
		return
	await _swap_action_menu(_play_actions, _home, _back_to_home)


func _fade_page(change_page: Callable) -> void:
	_begin_transition(0.0)
	await _fade_to(1.0, SCREEN_FADE_SECONDS)
	change_page.call()
	await get_tree().process_frame
	await get_tree().process_frame
	await _fade_to(0.0, SCREEN_FADE_SECONDS)
	_end_transition()


func _animate_mode_menu(category: String) -> void:
	if _transitioning or not _play_actions.visible or not PlaythroughCategory.is_persistent(category):
		return
	await _swap_action_menu(_play_actions, _mode_actions, _open_mode_menu.bind(category))


func _animate_mode_back() -> void:
	if _transitioning or not _mode_actions.visible:
		return
	await _swap_action_menu(_mode_actions, _play_actions, _open_play_menu)


func _animate_library(mode: int) -> void:
	if _transitioning:
		return
	if mode == LIBRARY_CAMPAIGNS and (not _mode_actions.visible or _selected_category != PlaythroughCategory.CAMPAIGN):
		return
	if mode == LIBRARY_PERSONAL and not _play_actions.visible:
		return
	await _fade_page(_open_library.bind(mode))


func _animate_library_back() -> void:
	if _transitioning or not _library.visible:
		return
	if _library_mode == LIBRARY_CAMPAIGNS:
		if _pending_slot > 0:
			await _fade_page(_open_slots.bind(true))
		else:
			await _fade_page(_open_mode_menu.bind(PlaythroughCategory.CAMPAIGN))
	else:
		await _fade_page(_open_play_menu)


func _request_exit() -> void:
	if not _transitioning and _home.visible:
		exit_requested.emit()


func _request_content_workshop() -> void:
	if not _transitioning and _home.visible and DeveloperMode.is_enabled():
		content_workshop_requested.emit()


func _request_editor() -> void:
	if not _transitioning and _home.visible:
		editor_requested.emit()


func _build_audio_settings() -> void:
	_audio_dialog = AcceptDialog.new()
	_audio_dialog.name = "AudioSettingsDialog"
	_audio_dialog.title = "Настройки звука"
	_audio_dialog.ok_button_text = "Закрыть"
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_audio_dialog.add_child(scroll)
	var controls := AudioVolumeControls.new()
	controls.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(controls)
	add_child(_audio_dialog)


func _open_audio_settings() -> void:
	if _transitioning:
		return
	_audio_dialog.popup_centered_clamped(Vector2i(360, 430), 0.94)


func _update_selection_screen() -> void:
	$SafeArea.visible = not _hero_selection.visible and not _slots.visible and not _adventure_stage.visible and (_adventure_results == null or not _adventure_results.visible) and (_record_board == null or not _record_board.visible)
	_apply_menu_chrome()
	_refresh_background_state()


func _setup_card_styles() -> void:
	_panel_style.bg_color = Color(0.090, 0.132, 0.18, 0.84)
	_panel_style.border_width_left = 2
	_panel_style.border_width_top = 2
	_panel_style.border_width_right = 2
	_panel_style.border_width_bottom = 2
	_panel_style.border_color = Color(0.67, 0.51, 0.29, 1)
	_panel_style.corner_radius_top_left = 12
	_panel_style.corner_radius_top_right = 12
	_panel_style.corner_radius_bottom_right = 12
	_panel_style.corner_radius_bottom_left = 12
	_panel_style.shadow_color = Color(0, 0, 0, 0.65)
	_panel_style.shadow_size = 16
	_preview_style.bg_color = Color(0.035, 0.05, 0.075, 0.72)
	_preview_style.border_width_left = 2
	_preview_style.border_width_top = 2
	_preview_style.border_width_right = 2
	_preview_style.border_width_bottom = 2
	_preview_style.border_color = Color(0.73, 0.62, 0.42, 0.88)
	_preview_style.corner_radius_top_left = 16
	_preview_style.corner_radius_top_right = 16
	_preview_style.corner_radius_bottom_right = 16
	_preview_style.corner_radius_bottom_left = 16
	_preview_style.shadow_color = Color(0, 0, 0, 0.42)
	_preview_style.shadow_size = 12
	_entry_style.bg_color = Color(0.04, 0.05, 0.07, 0.62)
	_entry_style.border_width_left = 1
	_entry_style.border_width_top = 1
	_entry_style.border_width_right = 1
	_entry_style.border_width_bottom = 1
	_entry_style.border_color = Color(0.32, 0.37, 0.42, 0.6)
	_entry_style.corner_radius_top_left = 18
	_entry_style.corner_radius_top_right = 18
	_entry_style.corner_radius_bottom_right = 18
	_entry_style.corner_radius_bottom_left = 18
	_entry_style.content_margin_left = 16
	_entry_style.content_margin_right = 16
	_entry_style.content_margin_top = 12
	_entry_style.content_margin_bottom = 12
	_entry_hover_style = _entry_style.duplicate()
	_entry_hover_style.bg_color = Color(0.085, 0.10, 0.13, 0.82)
	_entry_hover_style.border_color = Color(0.66, 0.56, 0.38, 0.75)
	_entry_selected_style = _entry_style.duplicate()
	_entry_selected_style.bg_color = Color(0.10, 0.12, 0.16, 0.92)
	_entry_selected_style.border_width_left = 2
	_entry_selected_style.border_width_top = 2
	_entry_selected_style.border_width_right = 2
	_entry_selected_style.border_width_bottom = 2
	_entry_selected_style.border_color = Color(0.79, 0.67, 0.44, 0.98)
	_entry_focus_style = _entry_selected_style.duplicate()
	_entry_focus_style.shadow_color = Color(0.93, 0.76, 0.35, 0.18)
	_entry_focus_style.shadow_size = 10


func _configure_library_widgets() -> void:
	_preview_frame.add_theme_stylebox_override("panel", _preview_style)
	_preview_image.texture = null
	_preview_name.text = ""
	_preview_meta.text = ""


func _active_action_menu() -> VBoxContainer:
	if _home.visible:
		return _home
	if _play_actions.visible:
		return _play_actions
	if _mode_actions.visible:
		return _mode_actions
	return null


func _apply_menu_chrome() -> void:
	if not is_node_ready():
		return
	var menu_mode: bool = _active_action_menu() != null
	_logo.visible = menu_mode
	_card.add_theme_stylebox_override("panel", _menu_style if menu_mode else _panel_style)


func _refresh_background_state() -> void:
	if not is_node_ready():
		return
	var use_campaign_artwork: bool = _library.visible and not _hero_selection.visible and _library_mode == LIBRARY_CAMPAIGNS
	_artwork.visible = not use_campaign_artwork
	_campaign_artwork.visible = use_campaign_artwork


func _resize_layout() -> void:
	if not is_node_ready() or size.x <= 0.0 or size.y <= 0.0:
		return
	_layout_ambience()
	var available: Vector2 = size
	if is_instance_valid(_adventure_name):
		_adventure_name.fit_to_viewport(available)
	if is_instance_valid(_adventure_stage_back):
		var action_width := clampf(minf((available.x - 80.0) / 2.0, available.y * 0.31), 112.0, 180.0)
		for button in [_adventure_stage_back, _adventure_continue]:
			button.custom_minimum_size = Vector2(action_width, button.height_for_width(action_width))
	var compact_records_menu := _mode_actions.visible and _selected_category == PlaythroughCategory.ADVENTURE and available.y < 480.0
	_mode_actions.add_theme_constant_override("separation", 4 if compact_records_menu else 12)
	_mode_title.add_theme_font_size_override("font_size", 17 if compact_records_menu else 22)
	var padding: MarginContainer = _card.get_node("Padding")
	padding.add_theme_constant_override("margin_top", 6 if compact_records_menu else 20)
	padding.add_theme_constant_override("margin_bottom", 6 if compact_records_menu else 20)
	var menu_mode: bool = _active_action_menu() != null
	var library_mode: bool = _library.visible and not _hero_selection.visible
	var side_menu: bool = menu_mode and available.x >= 640.0 and available.aspect() >= 1.3
	var margin: int = _safe_area.get_theme_constant("margin_left")
	var right_margin: int = margin
	var top_margin: int = 12
	var bottom_margin: int = 12
	var card_width: float = minf(780.0, maxf(260.0, available.x - 48.0))
	if library_mode:
		card_width = minf(1180.0, maxf(460.0, available.x - 72.0))
		top_margin = clampi(roundi(available.y * 0.045), 12, 34)
		bottom_margin = clampi(roundi(available.y * 0.04), 12, 30)
	elif menu_mode:
		card_width = minf(card_width, 560.0)
	if side_menu:
		var artwork_width: float = _background.texture.get_width() * _artwork.scale.x
		card_width = clampf(artwork_width * 0.37, 360.0, 560.0)
	if menu_mode:
		bottom_margin = clampi(roundi(available.y * 0.13), 12, 140)
		var actions: VBoxContainer = _active_action_menu()
		var action_count: int = 0
		for child in actions.get_children():
			if child is Button and child.visible:
				action_count += 1
		var compact_width: float = maxf(284.0, available.y * 0.56 / maxf(1.0, float(action_count)) * StoneMenuButton.STONE.get_size().aspect() + 44.0)
		card_width = minf(card_width, compact_width)
		if side_menu:
			var artwork_width: float = _background.texture.get_width() * _artwork.scale.x
			var desired_center: float = _artwork.position.x + artwork_width * 0.23
			var half_width: float = card_width * 0.5
			var minimum_center: float = margin + half_width
			var maximum_center: float = available.x - margin - half_width
			var lantern_edge: float = _artwork.position.x + artwork_width * (FIRE_ANCHORS["Lantern"] as Vector2).x + margin + half_width
			var torch_edge: float = _artwork.position.x + artwork_width * (FIRE_ANCHORS["TorchLeft"] as Vector2).x - margin - half_width
			if maxf(minimum_center, lantern_edge) <= minf(available.x * 0.5, minf(maximum_center, torch_edge)):
				minimum_center = maxf(minimum_center, lantern_edge)
				maximum_center = minf(maximum_center, torch_edge)
			var safe_center: float = clampf(desired_center, minimum_center, maximum_center)
			right_margin = maxi(margin, roundi(available.x + margin - 2.0 * safe_center))
		var actions_height: float = action_count * clampf(ceilf((card_width - 44.0) / StoneMenuButton.STONE.get_size().aspect()), StoneMenuButton.MIN_TOUCH_HEIGHT, StoneMenuButton.MAX_HEIGHT) + maxi(0, action_count - 1) * actions.get_theme_constant("separation")
		bottom_margin = mini(bottom_margin, maxi(12, floori(available.y - actions_height - 125.0)))
	if compact_records_menu:
		top_margin = 4
		bottom_margin = 4
	_safe_area.add_theme_constant_override("margin_top", top_margin)
	_safe_area.add_theme_constant_override("margin_bottom", bottom_margin)
	_safe_area.add_theme_constant_override("margin_right", right_margin)
	_card.custom_minimum_size.x = card_width
	var logo_aspect: float = _logo.texture.get_width() / _logo.texture.get_height() if _logo.texture != null and _logo.texture.get_height() > 0.0 else 1.5
	var logo_width: float = maxf(1.0, minf(card_width - 44.0, minf(card_width * 0.86, 520.0)))
	var logo_height: float = minf(logo_width / logo_aspect, 360.0)
	if menu_mode:
		var actions: VBoxContainer = _active_action_menu()
		var reserved: float = 57.0
		var count: int = 0
		for child in actions.get_children():
			if child is Control and child.visible:
				if child is StoneMenuButton:
					reserved += clampf(ceilf((card_width - 44.0) / StoneMenuButton.STONE.get_size().aspect()), StoneMenuButton.MIN_TOUCH_HEIGHT, StoneMenuButton.MAX_HEIGHT)
				else:
					reserved += child.get_combined_minimum_size().y
				count += 1
		reserved += maxi(0, count - 1) * actions.get_theme_constant("separation")
		var logo_budget: float = available.y - top_margin - bottom_margin - reserved
		_logo.visible = logo_budget >= 20.0
		logo_height = maxf(0.0, minf(logo_height, logo_budget))
	_logo.custom_minimum_size = Vector2(logo_width, logo_height)
	if library_mode:
		_library_layout.vertical = available.x < 1080.0 or available.aspect() < 1.28
		_entry_scroll.custom_minimum_size.y = clampf(available.y * (0.34 if _library_layout.vertical else 0.48), 180.0, 440.0)
		_preview_frame.custom_minimum_size.y = clampf(available.y * (0.34 if _library_layout.vertical else 0.56), 240.0, 580.0)


func _layout_ambience() -> void:
	_layout_artwork(_artwork, _background, _veil, _ambience, _tunnel_fog, TUNNEL_FOG_BOUNDS, FIRE_ANCHORS, true)
	_layout_artwork(_campaign_artwork, _campaign_background, _campaign_veil, _campaign_ambience, _campaign_tunnel_fog, CAMPAIGN_TUNNEL_FOG_BOUNDS, CAMPAIGN_FIRE_ANCHORS, false)


func _layout_artwork(artwork: Node2D, background: Sprite2D, veil: ColorRect, ambience: Node2D, tunnel_fog: ColorRect, fog_bounds: Rect2, fire_anchors: Dictionary, clamp_horizontal: bool) -> void:
	if not is_node_ready() or background.texture == null or size.x <= 0.0 or size.y <= 0.0:
		return
	var texture_size: Vector2 = background.texture.get_size()
	if texture_size.x <= 0.0 or texture_size.y <= 0.0:
		return
	var fill_scale: float = maxf(size.x / texture_size.x, size.y / texture_size.y)
	var drawn_size: Vector2 = texture_size * fill_scale
	artwork.scale = Vector2.ONE * fill_scale
	var offset: Vector2 = (size - drawn_size) * 0.5
	if clamp_horizontal:
		var lantern_anchor: Vector2 = FIRE_ANCHORS["Lantern"]
		var torch_anchor: Vector2 = FIRE_ANCHORS["TorchRight"]
		var safe_left: float = maxf(0.0, lantern_anchor.x - 0.025) * drawn_size.x
		var safe_right: float = minf(1.0, torch_anchor.x + 0.025) * drawn_size.x
		var min_offset: float = maxf(size.x - drawn_size.x, -safe_left)
		var max_offset: float = minf(0.0, size.x - safe_right)
		if min_offset <= max_offset:
			offset.x = clampf(offset.x, min_offset, max_offset)
	artwork.position = offset
	veil.size = texture_size
	tunnel_fog.position = texture_size * fog_bounds.position
	tunnel_fog.size = texture_size * fog_bounds.size
	for fire_name in fire_anchors:
		var fire: FireEffect = ambience.get_node(NodePath(str(fire_name))) as FireEffect
		var anchor: Vector2 = fire_anchors[fire_name]
		fire.position = texture_size * anchor


func _open_library(mode: int = LIBRARY_CAMPAIGNS) -> void:
	_library_mode = mode
	_selected_game_map = null
	_selected_campaign_id = ""
	_selected_library_index = -1
	_library_title.text = "Выбор кампании" if mode == LIBRARY_CAMPAIGNS else "Свои карты"
	_entry_list_title.text = "Кампании" if mode == LIBRARY_CAMPAIGNS else "Свои карты"
	_preview_title.text = "Карта приключения" if mode == LIBRARY_CAMPAIGNS else "Карта подземелья"
	_no_maps.text = "Кампаний пока нет" if mode == LIBRARY_CAMPAIGNS else "Свободных карт пока нет"
	_start_button.text = "Начать приключение" if mode == LIBRARY_CAMPAIGNS else "Открыть карту"
	_home_error.hide()
	_home.visible = false
	_play_actions.hide()
	_mode_actions.hide()
	_library.visible = true
	_hero_selection.visible = false
	_error_message.visible = false
	_load_saved_maps()
	_apply_menu_chrome()
	_refresh_background_state()
	_resize_layout()
	if _start_button.disabled:
		%BackButton.grab_focus()
	elif not _library_entries.is_empty():
		_library_entries[0].grab_focus()
	else:
		_start_button.grab_focus()


func _open_play_menu() -> void:
	_home.hide()
	_mode_actions.hide()
	_library.hide()
	_hero_selection.hide()
	_selected_game_map = null
	_selected_campaign_id = ""
	_home_error.hide()
	_play_actions.show()
	_apply_menu_chrome()
	_refresh_background_state()
	_resize_layout()
	var mode_button: Button = %AdventureButton if _selected_category == PlaythroughCategory.ADVENTURE else %CampaignButton
	mode_button.grab_focus()


func _open_mode_menu(category: String) -> void:
	if not PlaythroughCategory.is_persistent(category):
		return
	_selected_category = category
	_detach_adventure_stage_session()
	_slots.hide()
	_adventure_stage.hide()
	_adventure_difficulty_save_pending = false
	_hero_selection.clear_adventure()
	_pending_slot = 0
	_pending_slot_token = ""
	_home.hide()
	_play_actions.hide()
	_library.hide()
	_hero_selection.hide()
	_home_error.hide()
	%RecordsButton.visible = category == PlaythroughCategory.ADVENTURE
	_mode_title.text = "Кампания" if category == PlaythroughCategory.CAMPAIGN else "Случайное приключение"
	_mode_actions.show()
	_update_selection_screen()
	_refresh_continue_action()
	_apply_menu_chrome()
	_refresh_background_state()
	_resize_layout()
	_focus_mode_action()


func _open_records() -> void:
	if _transitioning or not _mode_actions.visible or _selected_category != PlaythroughCategory.ADVENTURE:
		return
	_record_board.present(_save_store)
	_update_selection_screen()


func _close_records() -> void:
	_update_selection_screen()
	%RecordsButton.grab_focus()


func _focus_mode_action() -> void:
	for button in [_continue_game_button, _new_game_button, _load_game_button, %RecordsButton, %ModeBackButton]:
		if button.visible and not button.disabled:
			button.grab_focus()
			return


func _back_to_home() -> void:
	_play_actions.hide()
	_mode_actions.hide()
	_home.show()
	_apply_menu_chrome()
	_refresh_background_state()
	_resize_layout()
	%PlayButton.grab_focus()


func _refresh_continue_action() -> void:
	_maps_by_id = SavedMapLibrary.load_for_game(_maps_directory) if _selected_category == PlaythroughCategory.CAMPAIGN else {}
	var available: bool = _save_store.has_valid_save(_maps_by_id, _selected_category)
	_continue_game_button.disabled = not available
	_load_game_button.disabled = not available and not _has_occupied_slots()
	_new_game_button.disabled = not _save_store.supports_category(_selected_category)


func _has_occupied_slots() -> bool:
	for slot_id in range(1, _save_store.slot_limit(_selected_category) + 1):
		if _save_store.slot_occupied(_selected_category, slot_id):
			return true
	return false


func _build_slot_screens() -> void:
	_slots = PlaythroughSlots.new()
	_slots.name = "PlaythroughSlots"
	_slots.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_slots.hide()
	add_child(_slots)
	move_child(_slots, _curtain.get_index())
	_slots.slot_chosen.connect(_slot_chosen)
	_slots.slot_deleted.connect(_slot_deleted)
	_slots.back_requested.connect(_slot_back)
	_adventure_stage = MarginContainer.new()
	_adventure_stage.name = "AdventureStage"
	_adventure_stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_adventure_stage.hide()
	add_child(_adventure_stage)
	move_child(_adventure_stage, _curtain.get_index())
	for side in ["left", "right", "top", "bottom"]:
		_adventure_stage.add_theme_constant_override("margin_" + side, 12)
	_adventure_stage_panel = PanelContainer.new()
	_adventure_stage.add_child(_adventure_stage_panel)
	var padding := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		padding.add_theme_constant_override("margin_" + side, 12)
	_adventure_stage_panel.add_child(padding)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 8)
	padding.add_child(content)
	_adventure_stage_title = Label.new()
	_adventure_stage_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_adventure_stage_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_adventure_stage_title.add_theme_font_size_override("font_size", 18)
	content.add_child(_adventure_stage_title)
	_adventure_name = ExpeditionNameEdit.new()
	_adventure_name.name = "ExpeditionName"
	_adventure_name.placeholder_text = "Название экспедиции"
	_adventure_name.max_length = ExpeditionState.MAX_NAME_LENGTH
	_adventure_name.select_all_on_focus = true
	_adventure_name.text_changed.connect(_update_adventure_continue.unbind(1))
	_adventure_name.hide()
	content.add_child(_adventure_name)
	_adventure_difficulty_area = Control.new()
	_adventure_difficulty_area.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_adventure_difficulty_area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_adventure_difficulty_area.hide()
	content.add_child(_adventure_difficulty_area)
	_adventure_difficulty_picker = AdventureDifficultyPicker.new()
	_adventure_difficulty_picker.name = "DifficultyPicker"
	_adventure_difficulty_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_adventure_difficulty_picker.selection_changed.connect(_update_adventure_continue.unbind(1))
	_adventure_difficulty_picker.hide()
	_adventure_difficulty_area.add_child(_adventure_difficulty_picker)
	_adventure_difficulty_area.resized.connect(_adventure_difficulty_picker.fit_to_parent)
	_adventure_offer_selection = AdventureOfferSelection.new()
	_adventure_offer_selection.name = "OfferSelection"
	_adventure_offer_selection.hide()
	content.add_child(_adventure_offer_selection)
	_adventure_offer_selection.selection_changed.connect(_update_adventure_continue.unbind(1))
	_offer_retry = Button.new()
	_offer_retry.text = "Повторить"
	_offer_retry.custom_minimum_size.y = 48
	_offer_retry.hide()
	_offer_retry.pressed.connect(_start_offer_geometry)
	content.add_child(_offer_retry)
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 8)
	content.add_child(actions)
	_adventure_stage_back = StoneMenuButton.adventure_action("Сохранить\nи выйти")
	_adventure_stage_back.name = "AdventureSaveExit"
	_adventure_stage_back.pressed.connect(_leave_adventure_stage)
	actions.add_child(_adventure_stage_back)
	_adventure_continue = StoneMenuButton.adventure_action("Далее")
	_adventure_continue.name = "AdventureContinue"
	_adventure_continue.pressed.connect(_confirm_adventure_choice)
	_adventure_continue.hide()
	actions.add_child(_adventure_continue)


func _new_game() -> void:
	if _transitioning or not _mode_actions.visible or _new_game_button.disabled:
		return
	await _fade_page(_open_slots.bind(true))


func _load_saved_game() -> void:
	if _transitioning or not _mode_actions.visible or _load_game_button.disabled:
		return
	await _fade_page(_open_slots.bind(false))


func _open_slots(creating: bool) -> void:
	_slot_creating = creating
	_pending_slot = 0
	_pending_slot_token = ""
	_mode_actions.hide()
	_library.hide()
	_hero_selection.hide()
	_adventure_stage.hide()
	_slots.show()
	_update_selection_screen()
	_refresh_slots()


func _refresh_slots() -> void:
	_maps_by_id = SavedMapLibrary.load_for_game(_maps_directory) if _selected_category == PlaythroughCategory.CAMPAIGN else {}
	_slots.configure(_selected_category, _slot_creating, _save_store.list_slots(_maps_by_id, _selected_category))


func _slot_back() -> void:
	if not _transitioning:
		await _fade_page(_open_mode_menu.bind(_selected_category))


func _slot_deleted(slot_id: int, token: String) -> void:
	if _transitioning or not _slots.visible:
		return
	var deleted := _save_store.delete_slot(_selected_category, slot_id, token)
	_refresh_slots()
	if not deleted:
		_slots.show_error(_save_store.last_error)


func _slot_chosen(slot_id: int, token: String) -> void:
	if _transitioning or not _slots.visible:
		return
	if not _slot_creating:
		_maps_by_id = SavedMapLibrary.load_for_game(_maps_directory) if _selected_category == PlaythroughCategory.CAMPAIGN else {}
		var session := _save_store.load_game(_maps_by_id, _selected_category, slot_id)
		if session == null:
			_refresh_slots()
			_slots.show_error(_save_store.last_error)
			return
		_resume_session(session)
		return
	if token != _save_store.slot_token(_selected_category, slot_id):
		_refresh_slots()
		_slots.show_error("Содержимое слота изменилось.")
		return
	if _selected_category == PlaythroughCategory.ADVENTURE:
		var session := GameSession.create_adventure()
		if session == null:
			_slots.show_error("Не удалось создать экспедицию.")
			return
		_pending_slot = slot_id
		_pending_slot_token = token
		_resume_session(session)
	else:
		_pending_slot = slot_id
		_pending_slot_token = token
		_slots.hide()
		_safe_area.show()
		await _fade_page(_open_library.bind(LIBRARY_CAMPAIGNS))


func resume_credited_adventure(session: GameSession) -> void:
	if session == null or session.playthrough_category() != PlaythroughCategory.ADVENTURE or session.expedition == null or session.expedition.stage != ExpeditionState.CREDIT:
		return
	_selected_category = PlaythroughCategory.ADVENTURE
	if session._autosave != null:
		_save_store = session._autosave.store
	_resume_session(session)


func _detach_adventure_stage_session() -> void:
	if _adventure_results != null:
		_adventure_results.hide()
	_cancel_adventure_generation()
	_cancel_offer_geometry()
	if _shop_view != null:
		_shop_view.dismiss()
	if _adventure_stage_session != null and _adventure_stage_session.autosave_failed.is_connected(_on_stage_save_failed):
		_adventure_stage_session.autosave_failed.disconnect(_on_stage_save_failed)
	_adventure_stage_session = null


func _resume_session(session: GameSession) -> void:
	if _adventure_stage_session != session or session.can_open_game_screen():
		_detach_adventure_stage_session()
	if session._autosave == null:
		session.enable_autosave(_save_store, _maps_by_id if session.playthrough_category() == PlaythroughCategory.CAMPAIGN else {}, true)
	if session.playthrough_category() == PlaythroughCategory.ADVENTURE and not session.can_open_game_screen():
		_adventure_stage_session = session
		if not session.autosave_failed.is_connected(_on_stage_save_failed):
			session.autosave_failed.connect(_on_stage_save_failed)
		_show_adventure_stage()
	else:
		continue_game_requested.emit(session)


func _show_adventure_stage() -> void:
	_clear_adventure_launch()
	var session := _adventure_stage_session
	if session == null:
		return
	if _shop_view.visible:
		_shop_view.dismiss()
	if session.expedition.stage == ExpeditionState.PREPARATION and not session.expedition.shop_snapshot().initialized:
		session.adventure_ensure_shop(session.expedition.revision)
	_home.hide()
	_play_actions.hide()
	_mode_actions.hide()
	_library.hide()
	_slots.hide()
	if session.expedition.stage == ExpeditionState.CREDIT:
		_show_adventure_results(session)
		return
	_adventure_results.hide()
	var choosing_difficulty := _choosing_adventure_difficulty()
	var choosing := not choosing_difficulty and session.expedition.stage == ExpeditionState.SELECTION
	_adventure_name.visible = choosing_difficulty
	_adventure_difficulty_area.visible = choosing_difficulty
	_adventure_difficulty_picker.visible = choosing_difficulty
	_adventure_stage_panel.add_theme_stylebox_override("panel", _adventure_difficulty_panel_style if choosing_difficulty else _panel_style)
	_adventure_continue.visible = choosing or choosing_difficulty
	_adventure_stage_back.text = "Назад" if _pending_slot > 0 else "Сохранить\nи выйти"
	if choosing_difficulty:
		_configure_adventure_difficulty(session)
	_adventure_offer_selection.visible = choosing
	_adventure_stage_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL if choosing or choosing_difficulty else Control.SIZE_SHRINK_CENTER
	_adventure_stage_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL if choosing or choosing_difficulty else Control.SIZE_SHRINK_CENTER
	if choosing:
		var focus_style := _entry_focus_style.duplicate() as StyleBoxFlat
		focus_style.draw_center = false
		focus_style.shadow_size = 0
		focus_style.border_color = Color(0.48, 0.73, 0.85)
		_adventure_offer_selection.configure(session.expedition.offer_passports(), session.expedition.difficulty_id,
			session.adventure_profile.difficulty_settings, session.expedition.selected_map_id,
			{"normal": _entry_style, "hover": _entry_hover_style, "pressed": _entry_selected_style,
				"hover_pressed": _entry_selected_style, "focus": focus_style})
	else:
		_adventure_offer_selection.clear()
	if session.expedition.stage == ExpeditionState.HIRE and not choosing_difficulty:
		_adventure_stage.hide()
		_hero_selection.configure_adventure(session)
		_hero_selection.show()
		_hero_selection.focus_first()
	else:
		_hero_selection.hide()
		_hero_selection.clear_adventure()
		_adventure_stage.show()
		_refresh_adventure_stage_title()
		if choosing_difficulty:
			_adventure_difficulty_picker.fit_to_parent()
		elif choosing:
			_adventure_offer_selection.focus_selection()
		else:
			_adventure_stage_back.grab_focus()
	_update_adventure_continue()
	if session.expedition.stage == ExpeditionState.PREPARATION and session.expedition.shop_snapshot().initialized:
		if session.expedition.departure_confirmed:
			_show_adventure_loading()
			_resume_adventure_departure()
		else:
			_shop_view.open_shop(session)
			_start_adventure_generation()
	else:
		_cancel_adventure_generation()
	if session.expedition.stage == ExpeditionState.OFFERS and not choosing_difficulty:
		_start_offer_geometry()
	else:
		_cancel_offer_geometry()
	_update_selection_screen()
	if session._autosave != null and not session._autosave.last_error.is_empty():
		_on_stage_save_failed(session._autosave.last_error)


func _show_adventure_results(session: GameSession) -> void:
	_cancel_adventure_generation()
	_cancel_offer_geometry()
	_adventure_stage.hide()
	_hero_selection.hide()
	_hero_selection.clear_adventure()
	_adventure_results.present(session.expedition.completed_count, session.adventure_raid_summary(), session.map_data)
	_update_selection_screen()
	if not session.flush_autosave():
		_on_stage_save_failed(session._autosave.last_error)


func _continue_adventure_results() -> void:
	var session := _adventure_stage_session
	if session == null or not _adventure_results.visible or session.expedition.stage not in [ExpeditionState.CREDIT, ExpeditionState.HIRE]:
		return
	if not session.flush_autosave():
		return
	if session.expedition.stage == ExpeditionState.CREDIT:
		if not session.adventure_next_raid(session.expedition.revision):
			return
		if not session.flush_autosave():
			return
	_adventure_results.hide()
	_show_adventure_stage()


func _choosing_adventure_difficulty() -> bool:
	return _adventure_stage_session != null and (_pending_slot > 0 or _adventure_difficulty_save_pending or _adventure_stage_session.expedition.needs_difficulty())


func _configure_adventure_difficulty(session: GameSession) -> void:
	_adventure_name.text = session.expedition.expedition_name
	_adventure_name.fit_to_viewport(size)
	_adventure_name.editable = session.expedition.needs_difficulty()
	_adventure_difficulty_picker.configure(session.adventure_profile.difficulty_settings, session.expedition.difficulty_id, session.expedition.needs_difficulty())


func _update_adventure_continue() -> void:
	_adventure_continue.disabled = ((_adventure_difficulty_picker.selected_id.is_empty() or not ExpeditionState.valid_name(_adventure_name.text.strip_edges())) if _choosing_adventure_difficulty() else _adventure_offer_selection.selected_map_id.is_empty())


func _confirm_adventure_choice() -> void:
	var session := _adventure_stage_session
	if session == null or _adventure_continue.disabled or not _adventure_continue.visible:
		return
	if _choosing_adventure_difficulty():
		var id: String = _adventure_difficulty_picker.selected_id
		if session.expedition.needs_difficulty() and not session.adventure_confirm_difficulty(session.expedition.revision, id, _adventure_name.text):
			return
		_adventure_name.text = session.expedition.expedition_name
		_adventure_name.fit_to_viewport(size)
		_adventure_name.editable = false
		_adventure_difficulty_picker.disabled = true
		_adventure_difficulty_save_pending = true
		if _pending_slot > 0:
			if not _save_store.save_game(session, {}, _pending_slot, _pending_slot_token):
				_on_stage_save_failed(_save_store.last_error)
				return
			_pending_slot = 0
			_pending_slot_token = ""
			session.enable_autosave(_save_store, {}, true)
		elif not session.flush_autosave():
			return
		_adventure_difficulty_save_pending = false
	elif not session.adventure_confirm_selection(session.expedition.revision, _adventure_offer_selection.selected_map_id):
		_refresh_adventure_stage_title()
		_adventure_stage_title.text += "\nНе удалось подтвердить лабиринт."
		return
	_show_adventure_stage()


func _start_adventure_from_shop() -> void:
	if _adventure_launch_requested or not _shop_view.visible:
		return
	var session := _adventure_stage_session
	if session == null or not session.adventure_confirm_departure(session.expedition.revision):
		return
	_show_adventure_loading()
	_resume_adventure_departure()


func _resume_adventure_departure() -> void:
	if _adventure_launch_requested or not _adventure_loading.visible or _adventure_stage_session == null or not _adventure_stage_session.expedition.departure_confirmed:
		return
	_adventure_loading.show_loading()
	_adventure_launch_scope = _current_launch_scope()
	_adventure_launch_requested = not _adventure_launch_scope.is_empty()
	if not _adventure_launch_requested:
		return
	var session := _adventure_stage_session
	if session.expedition._generation.get("status") == ExpeditionPreparation.READY:
		if session._autosave != null and not session._autosave.last_error.is_empty():
			session.checkpoint()
		_try_finish_adventure_launch()
	else:
		_show_adventure_loading()
		_start_adventure_generation()


func _show_adventure_loading() -> void:
	if _adventure_loading.visible:
		return
	_shop_view.dismiss()
	_adventure_stage.hide()
	_adventure_loading.show_loading()


func _current_launch_scope() -> Dictionary:
	var session := _adventure_stage_session
	if session == null or session.expedition == null or session.expedition.stage != ExpeditionState.PREPARATION or not (_shop_view.visible or _adventure_loading.visible) or not is_visible_in_tree() or session.is_party_defeated():
		return {}
	return ExpeditionGenerationWorker.scope_for(session.expedition._generation, session.expedition.revision, session.get_instance_id(), true)


func _current_generation_scope() -> Dictionary:
	var scope := _current_launch_scope()
	if scope.is_empty() or _adventure_stage_session.expedition._generation.get("status") != ExpeditionPreparation.PENDING:
		return {}
	return scope


func _try_finish_adventure_launch() -> void:
	if not _adventure_launch_requested:
		return
	if _adventure_launch_scope != _current_launch_scope():
		_clear_adventure_launch()
		return
	var session := _adventure_stage_session
	if session.expedition._generation.get("status") != ExpeditionPreparation.READY:
		return
	if session.save_slot_id() > 0:
		if session._autosave == null:
			_fail_adventure_launch("Не удалось сохранить подготовленный лабиринт.")
			return
		if session._autosave.has_pending_write():
			_show_adventure_loading()
			return
		if not session._autosave.last_error.is_empty():
			_fail_adventure_launch(session._autosave.last_error)
			return
		if not session._autosave.store.has_saved_preparation(session):
			if not session.checkpoint():
				_fail_adventure_launch(session._autosave.last_error)
				return
			if session._autosave.has_pending_write():
				_show_adventure_loading()
				return
			if not session._autosave.store.has_saved_preparation(session):
				_fail_adventure_launch("Не удалось подтвердить сохранение лабиринта.")
				return
	_clear_adventure_launch()
	_content_worker.cancel()
	if session.adventure_begin_exploration(session.expedition.revision):
		if _shop_view.visible:
			_shop_view.dismiss()
		continue_game_requested.emit(session)
	else:
		_fail_adventure_launch("Не удалось начать поход.")


func _fail_adventure_launch(message: String) -> void:
	_clear_adventure_launch()
	var session := _adventure_stage_session
	if session != null and session.expedition.stage == ExpeditionState.PREPARATION:
		var error := message if not message.is_empty() else "Не удалось подготовить лабиринт."
		if session.expedition.departure_confirmed:
			_show_adventure_loading()
			_adventure_loading.show_error(error)
		else:
			if not _shop_view.visible:
				_adventure_stage.show()
				_shop_view.open_shop(session)
			_shop_view.show_shop_error(error)


func _start_adventure_generation() -> void:
	var scope := _current_generation_scope()
	if _content_worker.is_running():
		if not _content_worker.matches_scope(scope):
			_content_worker.cancel()
		return
	if scope.is_empty() or _offer_thread != null:
		return
	var session := _adventure_stage_session
	if _content_worker.start(session.expedition.generation_request(), session.expedition.revision, session.get_instance_id()) != OK:
		_fail_adventure_launch("Не удалось запустить подготовку лабиринта.")


func _clear_adventure_launch() -> void:
	_adventure_launch_requested = false
	_adventure_launch_scope = {}
	if is_instance_valid(_adventure_loading):
		_adventure_loading.hide_loading()


func _cancel_adventure_generation() -> void:
	_clear_adventure_launch()
	_content_worker.cancel()


func _poll_adventure_generation() -> void:
	if not _content_worker.is_running():
		return
	var scope := _current_generation_scope()
	if _adventure_launch_requested and _adventure_launch_scope != _current_launch_scope():
		_clear_adventure_launch()
	if not _content_worker.matches_scope(scope):
		_content_worker.cancel()
	var completion := _content_worker.poll()
	if completion.is_empty():
		return
	var session := _adventure_stage_session
	if session != null and session.expedition.stage == ExpeditionState.OFFERS and not _choosing_adventure_difficulty():
		_start_offer_geometry()
		return
	if scope.is_empty():
		return
	if completion.cancelled or completion.scope != scope:
		_start_adventure_generation()
		return
	if not session.adventure_publish_generation(scope.revision, completion.result, completion.verification):
		_fail_adventure_launch("Не удалось подготовить лабиринт.")


func _on_hero_selection_back() -> void:
	if _adventure_stage_session != null:
		_leave_adventure_stage()
	else:
		_return_to_library()


func _process(_delta: float) -> void:
	_poll_offer_geometry()
	_poll_adventure_generation()
	if _adventure_stage_session != null:
		_adventure_stage_session.poll_autosave()
	_try_finish_adventure_launch()


func _start_offer_geometry() -> void:
	var session := _adventure_stage_session
	if session == null or session.expedition.stage != ExpeditionState.OFFERS or _offer_thread != null or _content_worker.is_running():
		return
	_offer_error = ""
	_offer_retry.hide()
	_offer_job = session.adventure_offer_geometry_job()
	if _offer_job.is_empty():
		_show_offer_error("Недопустимые параметры генерации.")
		return
	_offer_cancellation = DungeonGenerationService.Cancellation.new()
	_offer_thread = Thread.new()
	var error := _offer_thread.start(AdventureGeometryAdapter.generate.bind(_offer_job, _offer_cancellation))
	if error != OK:
		_offer_thread = null
		_offer_cancellation = null
		_offer_job = {}
		_show_offer_error("Не удалось запустить генерацию.")
		return
	_refresh_adventure_stage_title()


func _cancel_offer_geometry() -> void:
	if _offer_cancellation != null:
		_offer_cancellation.cancel()
	_offer_error = ""
	_offer_retry.hide()


func _poll_offer_geometry() -> void:
	if _offer_thread == null or _offer_thread.is_alive():
		return
	var result: Dictionary = _offer_thread.wait_to_finish()
	var job := _offer_job
	var cancelled := GenerationCancellation.requested(_offer_cancellation)
	_offer_thread = null
	_offer_cancellation = null
	_offer_job = {}
	var session := _adventure_stage_session
	if session != null and session.expedition.stage == ExpeditionState.PREPARATION and not _current_generation_scope().is_empty():
		_start_adventure_generation()
		return
	if session == null or session.expedition.stage != ExpeditionState.OFFERS:
		return
	if cancelled or job.expedition_id != session.expedition.expedition_id or job.revision != session.expedition.revision:
		_start_offer_geometry()
		return
	if session.adventure_publish_offer_geometry(result):
		_show_adventure_stage()
	else:
		_show_offer_error(str(result.get("message", "Не удалось создать лабиринт.")))


func _show_offer_error(message: String) -> void:
	_offer_error = message
	_offer_retry.show()
	_refresh_adventure_stage_title()


func _exit_tree() -> void:
	_clear_adventure_launch()
	_content_worker.shutdown()
	if _offer_cancellation != null:
		_offer_cancellation.cancel()
	if _offer_thread != null:
		_offer_thread.wait_to_finish()
		_offer_thread = null
	_offer_cancellation = null
	_offer_job = {}
	if _adventure_stage_session != null and not _adventure_stage_session.can_open_game_screen():
		var autosave := _adventure_stage_session._autosave
		if autosave != null and autosave.has_pending_write():
			_adventure_stage_session.flush_autosave()


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT] and is_node_ready():
		save_before_exit()


func save_before_exit() -> bool:
	if _adventure_stage_session == null or _pending_slot > 0:
		return true
	if _adventure_stage_session.flush_autosave():
		_hero_selection.show_save_error("")
		_refresh_adventure_stage_title()
		return true
	_on_stage_save_failed(_adventure_stage_session._autosave.last_error)
	return false


func _refresh_adventure_stage_title() -> void:
	var session := _adventure_stage_session
	if session != null:
		if _choosing_adventure_difficulty():
			_adventure_stage_title.text = ""
			_adventure_stage_title.hide()
			return
		_adventure_stage_title.show()
		_adventure_stage_title.text = "%s\nПоход %d · Золото: %d" % [PlaythroughSlots.stage_name(session.expedition.stage), session.expedition.next_raid_number, session.gold]
		if session.expedition.stage == ExpeditionState.PREPARATION:
			var difficulty := session.adventure_profile.difficulty_settings.profile(session.expedition.difficulty_id)
			var selected := session.expedition.selected_map()
			if selected != null and difficulty != null:
				_adventure_stage_title.text += "\n%s · %s" % [selected.display_name, difficulty.display_name]
		if session.expedition.stage == ExpeditionState.OFFERS:
			if not _offer_error.is_empty():
				_adventure_stage_title.text += "\n" + _offer_error
			elif _offer_thread != null:
				_adventure_stage_title.text += "\nГенерация…"


func _on_stage_save_failed(message: String) -> void:
	if _adventure_loading != null and _adventure_loading.visible:
		_clear_adventure_launch()
		_show_adventure_loading()
		_adventure_loading.show_error(message)
		return
	if _adventure_results != null and _adventure_results.visible:
		_adventure_results.show_error(message)
		return
	if _shop_view != null and _shop_view.visible:
		_shop_view.show_shop_error(message)
		return
	if _hero_selection.visible and _adventure_stage_session != null:
		_hero_selection.show_save_error(message)
		return
	_refresh_adventure_stage_title()
	_adventure_stage_title.text = message if _adventure_stage_title.text.is_empty() else _adventure_stage_title.text + "\n" + message
	_adventure_stage_title.show()


func _leave_adventure_stage() -> void:
	if _pending_slot > 0:
		_open_mode_menu(PlaythroughCategory.ADVENTURE)
		_open_slots(true)
		return
	if save_before_exit():
		_open_mode_menu(PlaythroughCategory.ADVENTURE)
		_back_to_home()
	elif _adventure_stage_session != null and _adventure_stage_session.expedition.stage == ExpeditionState.PREPARATION and not _adventure_stage_session.expedition.departure_confirmed:
		_shop_view.open_shop(_adventure_stage_session)
		if _adventure_stage_session._autosave != null:
			_shop_view.show_shop_error(_adventure_stage_session._autosave.last_error)


func _continue_saved_game() -> void:
	if _transitioning or not _mode_actions.visible or _continue_game_button.disabled:
		return
	_home_error.hide()
	_maps_by_id = SavedMapLibrary.load_for_game(_maps_directory) if _selected_category == PlaythroughCategory.CAMPAIGN else {}
	var session: GameSession = _save_store.load_game(_maps_by_id, _selected_category)
	if session == null or session.playthrough_category() != _selected_category:
		_home_error.text = _save_store.last_error if not _save_store.last_error.is_empty() else "Сохранение не соответствует режиму."
		_home_error.show()
		_refresh_continue_action()
		_resize_layout()
		_focus_mode_action()
		return
	_resume_session(session)


func _load_saved_maps() -> void:
	_campaigns.clear()
	_personal_maps.clear()
	_library_covers.clear()
	_selected_library_index = -1
	_clear_library_entries()
	_maps_by_id = SavedMapLibrary.load_for_game(_maps_directory)
	var campaigns: Dictionary = _campaign_library.load_for_game(_maps_by_id)
	if not _campaign_library.last_error.is_empty():
		_error_message.text = _campaign_library.last_error
		_error_message.show()
	if _library_mode == LIBRARY_CAMPAIGNS:
		var ids: Array = campaigns.keys()
		ids.sort()
		for campaign_id in ids:
			var campaign: CampaignDefinition = campaigns[campaign_id]
			var start_map: DungeonMap = _maps_by_id.get(campaign.start_map_id) as DungeonMap
			if start_map == null:
				continue
			_campaigns.append(campaign)
			_library_covers.append(campaign_cover(campaign))
	else:
		_personal_maps = unassigned_maps(_maps_by_id, campaigns)
		for _dungeon in _personal_maps:
			_library_covers.append(DEFAULT_CAMPAIGN_COVER)
	_build_library_entries()
	var has_entries: bool = not _campaigns.is_empty() if _library_mode == LIBRARY_CAMPAIGNS else not _personal_maps.is_empty()
	_no_maps.visible = not has_entries and _campaign_library.last_error.is_empty()
	_start_button.disabled = not has_entries or not _campaign_library.last_error.is_empty()
	if has_entries:
		_select_library_index(0)
	else:
		_update_library_preview()


static func campaign_cover(campaign: CampaignDefinition) -> Texture2D:
	if campaign == null or not OfficialCampaignLibrary.is_official_id(campaign.campaign_id):
		return DEFAULT_CAMPAIGN_COVER
	var path: String = campaign.cover_image
	if not path.begins_with(CAMPAIGN_COVER_DIRECTORY) or path.contains(".."):
		return DEFAULT_CAMPAIGN_COVER
	if ResourceLoader.exists(path, "Texture2D"):
		var cover: Texture2D = ResourceLoader.load(path, "Texture2D") as Texture2D
		if cover != null:
			return cover
	return DEFAULT_CAMPAIGN_COVER


func _clear_library_entries() -> void:
	for child in _entry_list.get_children():
		_entry_list.remove_child(child)
		child.queue_free()
	_library_entries.clear()


func _build_library_entries() -> void:
	_clear_library_entries()
	var count: int = _campaigns.size() if _library_mode == LIBRARY_CAMPAIGNS else _personal_maps.size()
	for index in range(count):
		var entry := Button.new()
		entry.toggle_mode = true
		entry.button_group = _entry_group
		entry.focus_mode = Control.FOCUS_ALL
		entry.custom_minimum_size = Vector2(0, 104)
		entry.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		entry.alignment = HORIZONTAL_ALIGNMENT_LEFT
		entry.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
		entry.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
		entry.add_theme_constant_override("icon_max_width", 82)
		entry.clip_text = false
		entry.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		entry.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		entry.add_theme_stylebox_override("normal", _entry_style)
		entry.add_theme_stylebox_override("hover", _entry_hover_style)
		entry.add_theme_stylebox_override("pressed", _entry_selected_style)
		entry.add_theme_stylebox_override("hover_pressed", _entry_selected_style)
		entry.add_theme_stylebox_override("focus", _entry_focus_style)
		entry.add_theme_color_override("font_color", Color(0.94, 0.94, 0.92, 1.0))
		entry.add_theme_color_override("font_hover_color", Color(0.99, 0.97, 0.92, 1.0))
		entry.add_theme_color_override("font_pressed_color", Color(0.99, 0.97, 0.92, 1.0))
		entry.add_theme_color_override("font_focus_color", Color(0.99, 0.97, 0.92, 1.0))
		entry.add_theme_font_size_override("font_size", 20)
		entry.add_theme_constant_override("h_separation", 14)
		entry.tooltip_text = _library_entry_title(index)
		entry.text = _library_entry_text(index)
		entry.icon = _library_covers[index] if index < _library_covers.size() else null
		entry.pressed.connect(_select_library_index.bind(index))
		entry.focus_entered.connect(_select_library_index.bind(index))
		_entry_list.add_child(entry)
		_library_entries.append(entry)


func _library_entry_title(index: int) -> String:
	if _library_mode == LIBRARY_CAMPAIGNS:
		if index < 0 or index >= _campaigns.size():
			return ""
		return _campaigns[index].display_name
	if index < 0 or index >= _personal_maps.size():
		return ""
	return _personal_maps[index].display_name


func _library_entry_text(index: int) -> String:
	if _library_mode == LIBRARY_CAMPAIGNS:
		if index < 0 or index >= _campaigns.size():
			return ""
		var campaign: CampaignDefinition = _campaigns[index]
		var total_maps: int = campaign.map_ids.size()
		var subtitle: String = _campaign_size_label(total_maps)
		return "%s\n%s" % [campaign.display_name, subtitle]
	if index < 0 or index >= _personal_maps.size():
		return ""
	var dungeon: DungeonMap = _personal_maps[index]
	return "%s\nОтдельное приключение" % dungeon.display_name


static func _campaign_size_label(count: int) -> String:
	var noun: String = "глав"
	if count % 100 < 11 or count % 100 > 14:
		if count % 10 == 1:
			noun = "глава"
		elif count % 10 >= 2 and count % 10 <= 4:
			noun = "главы"
	return "%d %s" % [count, noun]


func _select_library_index(index: int) -> void:
	var count: int = _campaigns.size() if _library_mode == LIBRARY_CAMPAIGNS else _personal_maps.size()
	if index < 0 or index >= count:
		return
	_selected_library_index = index
	for button_index in range(_library_entries.size()):
		_library_entries[button_index].set_pressed_no_signal(button_index == index)
	_error_message.visible = false
	_start_button.disabled = false
	_update_library_preview()


func _update_library_preview() -> void:
	if _selected_library_index < 0:
		_preview_image.texture = null
		_preview_name.text = "Нет доступных приключений"
		_preview_meta.text = ""
		return
	if _selected_library_index < _library_covers.size():
		_preview_image.texture = _library_covers[_selected_library_index]
	else:
		_preview_image.texture = null
	if _library_mode == LIBRARY_CAMPAIGNS:
		var campaign: CampaignDefinition = _campaigns[_selected_library_index]
		_preview_name.text = campaign.display_name
		_preview_meta.text = _campaign_size_label(campaign.map_ids.size())
	else:
		var dungeon: DungeonMap = _personal_maps[_selected_library_index]
		_preview_name.text = dungeon.display_name
		_preview_meta.text = "Отдельное приключение"


static func unassigned_maps(maps_by_id: Dictionary, campaigns: Dictionary) -> Array[DungeonMap]:
	var assigned: Dictionary = {}
	for campaign in campaigns.values():
		if not (campaign is CampaignDefinition):
			continue
		for member_id in campaign.map_ids:
			assigned[member_id] = true
	var result: Array[DungeonMap] = []
	var ids: Array = maps_by_id.keys()
	ids.sort()
	for map_id in ids:
		var dungeon: DungeonMap = maps_by_id[map_id] as DungeonMap
		if dungeon != null and not assigned.has(map_id) and not OfficialCampaignLibrary.is_official_id(str(map_id)):
			result.append(dungeon)
	return result

func _start_selected() -> void:
	if _transitioning:
		return
	if _selected_library_index < 0:
		return
	_maps_by_id = SavedMapLibrary.load_for_game(_maps_directory)
	var campaigns: Dictionary = _campaign_library.load_for_game(_maps_by_id)
	if not _campaign_library.last_error.is_empty():
		_error_message.text = _campaign_library.last_error
		_error_message.show()
		return
	var chosen: DungeonMap
	var selected_campaign_id: String = ""
	if _library_mode == LIBRARY_CAMPAIGNS:
		if _selected_library_index >= _campaigns.size():
			return
		selected_campaign_id = _campaigns[_selected_library_index].campaign_id
		var campaign: CampaignDefinition = campaigns.get(selected_campaign_id) as CampaignDefinition
		if campaign != null:
			chosen = _maps_by_id.get(campaign.start_map_id) as DungeonMap
	else:
		if _selected_library_index >= _personal_maps.size():
			return
		var selected_id: String = _personal_maps[_selected_library_index].map_id
		for dungeon in unassigned_maps(_maps_by_id, campaigns):
			if dungeon.map_id == selected_id:
				chosen = dungeon
				break
	if chosen == null:
		_error_message.text = "Карта больше недоступна для выбранного режима"
		_error_message.show()
		return
	if chosen.find_entity_position("player_spawn") == Vector2i(-1, -1):
		_error_message.text = "На выбранной карте не задана точка старта героя"
		_error_message.show()
		return
	_selected_game_map = chosen
	_selected_campaign_id = selected_campaign_id
	_library.visible = false
	_hero_selection.visible = true
	_refresh_background_state()
	_hero_selection.configure_party_rules(HeroPartyRules.from_metadata(chosen.metadata))
	_hero_selection.focus_first()

func _return_to_library() -> void:
	_hero_selection.visible = false
	_library.visible = true
	_refresh_background_state()
	if _selected_library_index >= 0 and _selected_library_index < _library_entries.size():
		_library_entries[_selected_library_index].grab_focus()
	else:
		_start_button.grab_focus()


func _launch_selected_party(hero_ids: Array[String]) -> void:
	if hero_ids.is_empty() or hero_ids.size() > GameSession.MAX_PARTY_SIZE or PartyFormation.members(hero_ids).is_empty():
		return
	var unique_ids: Dictionary = {}
	for hero_id in PartyFormation.members(hero_ids):
		if not HeroCatalog.has(hero_id) or unique_ids.has(hero_id):
			return
		unique_ids[hero_id] = true
	if _selected_game_map == null:
		return
	_maps_by_id = SavedMapLibrary.load_for_game(_maps_directory)
	var campaigns: Dictionary = _campaign_library.load_for_game(_maps_by_id)
	if not _campaign_library.last_error.is_empty():
		_show_changed_selection(_campaign_library.last_error)
		return
	if _selected_campaign_id.is_empty():
		for dungeon in unassigned_maps(_maps_by_id, campaigns):
			if dungeon.map_id == _selected_game_map.map_id and dungeon.find_entity_position("player_spawn") != Vector2i(-1, -1):
				if not HeroPartyRules.from_metadata(dungeon.metadata).accepts_party(PartyFormation.members(hero_ids)):
					_show_changed_selection("Состав отряда больше не соответствует настройкам карты.")
					return
				var mechanism_error: String = SlidingPlatesDiagnostics.launch_error(dungeon.map_id, _maps_by_id, campaigns)
				if not mechanism_error.is_empty():
					_show_changed_selection(mechanism_error)
					return
				var session := GameSession.start_for_party(dungeon, hero_ids)
				if session == null or not _save_store.save_game(session, _maps_by_id):
					_show_changed_selection(_save_store.last_error if session != null else "Не удалось создать прохождение.")
					return
				_resume_session(session)
				return
		_show_changed_selection("Карта больше не доступна в разделе «Свои карты». Выбери её заново.")
		return
	var campaign: CampaignDefinition = campaigns.get(_selected_campaign_id) as CampaignDefinition
	if campaign == null or campaign.start_map_id != _selected_game_map.map_id:
		_show_changed_selection("Стартовая карта кампании изменилась. Выбери приключение заново.")
		return
	var starting_map: DungeonMap = _maps_by_id.get(campaign.start_map_id) as DungeonMap
	if starting_map == null or starting_map.find_entity_position("player_spawn") == Vector2i(-1, -1):
		_show_changed_selection("Стартовая карта кампании недоступна.")
		return
	if not HeroPartyRules.from_metadata(starting_map.metadata).accepts_party(PartyFormation.members(hero_ids)):
		_show_changed_selection("Состав отряда больше не соответствует настройкам кампании.")
		return
	var mechanism_error: String = SlidingPlatesDiagnostics.launch_error(starting_map.map_id, _maps_by_id, campaigns)
	if not mechanism_error.is_empty():
		_show_changed_selection(mechanism_error)
		return
	var session := GameSession.start_for_party(starting_map, hero_ids)
	if session == null or not session.set_campaign(campaign):
		_show_changed_selection("Не удалось создать прохождение.")
		return
	if not _save_store.save_game(session, _maps_by_id, _pending_slot, _pending_slot_token):
		_show_changed_selection(_save_store.last_error)
		return
	_pending_slot = 0
	_pending_slot_token = ""
	_resume_session(session)

func _show_changed_selection(message: String) -> void:
	_hero_selection.visible = false
	_library.visible = true
	_refresh_background_state()
	_load_saved_maps()
	_error_message.text = message
	_error_message.show()
	if _selected_library_index >= 0 and _selected_library_index < _library_entries.size():
		_library_entries[_selected_library_index].grab_focus()
