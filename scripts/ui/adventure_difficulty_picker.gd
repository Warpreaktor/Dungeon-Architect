class_name AdventureDifficultyPicker
extends GridContainer

signal selection_changed(difficulty_id: String)

const GATE_ART := {
	"quiet_descent": "easy",
	"unfriendly_depths": "normal",
	"cursed_catacombs": "hard",
	"inferno": "hell",
}
const ART_DIRECTORY := "res://assets/ui/difficult_level/"
const CAPTION_MIN_HEIGHT := 42.0
const CAPTION_MAX_HEIGHT := 76.0
const CAPTION_FONT := preload("res://themes/battle_display_font.tres")
const CAPTION_PROFILES := {
	"quiet_descent": preload("res://data/adventure/gate_magic/frost.tres"),
	"unfriendly_depths": preload("res://data/adventure/gate_magic/gold.tres"),
	"cursed_catacombs": preload("res://data/adventure/gate_magic/curse.tres"),
	"inferno": preload("res://data/adventure/gate_magic/fire.tres"),
}
const CAPTION_GAP := 4
const GATE_MIN_WIDTH := 64.0

var selected_id := ""
var disabled := false:
	set(value):
		disabled = value
		for button in _buttons.values():
			button.disabled = value
		_refresh_gates()

var _buttons: Dictionary[String, Button] = {}
var _artwork: Dictionary[String, TextureRect] = {}
var _art_slots: Dictionary[String, Control] = {}
var _captions: Dictionary[String, MagicalLabel] = {}
var _caption_slots: Dictionary[String, Control] = {}
var _pair_sizes: Dictionary[String, Vector2] = {}
var _closed: Dictionary[String, Texture2D] = {}
var _opened: Dictionary[String, Texture2D] = {}
var _group := ButtonGroup.new()
var _touch_mode := false
var _keyboard_mode := false


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("h_separation", 8)
	add_theme_constant_override("v_separation", 8)
	_group.allow_unpress = false
	get_viewport().size_changed.connect(fit_to_parent)
	fit_to_parent()


func configure(settings: AdventureDifficultySettings, confirmed_id: String, editable: bool) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_buttons.clear()
	_artwork.clear()
	_art_slots.clear()
	_captions.clear()
	_caption_slots.clear()
	_pair_sizes.clear()
	_closed.clear()
	_opened.clear()
	selected_id = ""
	_group = ButtonGroup.new()
	_group.allow_unpress = false
	_touch_mode = false
	_keyboard_mode = false
	for profile in settings.profiles:
		_add_gate(profile)
	if _buttons.has(confirmed_id):
		selected_id = confirmed_id
		_buttons[confirmed_id].set_pressed_no_signal(true)
	disabled = not editable
	fit_to_parent()


func _add_gate(profile: AdventureDifficultyProfile) -> void:
	var id := profile.difficulty_id
	var button := Button.new()
	button.name = id
	button.toggle_mode = true
	button.button_group = _group
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.size_flags_vertical = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size = Vector2(GATE_MIN_WIDTH, 76)
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.text = profile.display_name
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.focus_entered.connect(_refresh_gate.bind(id))
	button.focus_exited.connect(_refresh_gate.bind(id))
	button.pressed.connect(select_difficulty.bind(id))
	button.mouse_entered.connect(_refresh_gate.bind(id))
	button.mouse_exited.connect(_refresh_gate.bind(id))
	_buttons[id] = button
	add_child(button)
	var art_name: String = GATE_ART.get(id, id)
	var closed := _load_art(art_name + "_closed.png")
	var opened := _load_art(art_name + "_opened.png")
	if closed == null or opened == null:
		return
	_closed[id] = _visible_texture(closed)
	_opened[id] = _visible_texture(opened)
	_pair_sizes[id] = _closed[id].get_size().max(_opened[id].get_size())
	button.text = ""
	button.flat = true
	var content := VBoxContainer.new()
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_theme_constant_override("separation", CAPTION_GAP)
	button.add_child(content)
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var slot := Control.new()
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slot.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(slot)
	_art_slots[id] = slot
	var art := TextureRect.new()
	art.name = "GateArtwork"
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_SCALE
	art.texture = _closed[id]
	slot.add_child(art)
	_artwork[id] = art
	slot.resized.connect(_fit_artwork.bind(id))
	_fit_artwork(id)
	var caption_slot := Control.new()
	caption_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caption_slot.custom_minimum_size.y = CAPTION_MIN_HEIGHT
	content.add_child(caption_slot)
	_caption_slots[id] = caption_slot
	var caption := MagicalLabel.new()
	caption.name = "GateCaption"
	caption.text = profile.display_name
	caption.font = CAPTION_FONT
	caption.font_size = 16
	caption.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	if CAPTION_PROFILES.has(id):
		caption.effect_profile = CAPTION_PROFILES[id]
	caption_slot.add_child(caption)
	caption.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_captions[id] = caption


func _fit_captions(width: float, height: float) -> void:
	var font_size := clampi(roundi(width * 0.105), 12, 26)
	while font_size > 10:
		var fits := true
		for caption in _captions.values():
			var padding: int = caption.effect_profile.padding_for_font(font_size) * 2
			var measured := CAPTION_FONT.get_multiline_string_size(caption.text, HORIZONTAL_ALIGNMENT_CENTER, maxf(1.0, width - padding), font_size)
			if measured.y + padding > height or measured.x + padding > width + 0.5:
				fits = false
				break
		if fits:
			break
		font_size -= 1
	for id in _captions:
		_caption_slots[id].custom_minimum_size.y = height
		if _captions[id].font_size != font_size:
			_captions[id].font_size = font_size


func _load_art(filename: String) -> Texture2D:
	var path := ART_DIRECTORY + filename
	return ResourceLoader.load(path) as Texture2D if ResourceLoader.exists(path) else null


func _visible_texture(texture: Texture2D) -> Texture2D:
	var image := texture.get_image()
	if image == null or image.is_empty():
		return texture
	if image.is_compressed() and image.decompress() != OK:
		return texture
	var bounds := image.get_used_rect()
	if not bounds.has_area() or bounds == Rect2i(Vector2i.ZERO, image.get_size()):
		return texture
	var cropped := AtlasTexture.new()
	cropped.atlas = texture
	cropped.region = Rect2(bounds)
	cropped.filter_clip = true
	return cropped


func _fit_artwork(id: String) -> void:
	if not _artwork.has(id):
		return
	var art := _artwork[id]
	var slot := _art_slots[id]
	var pair_size := _pair_sizes[id]
	var factor := minf(slot.size.x / pair_size.x, slot.size.y / pair_size.y)
	art.size = art.texture.get_size() * factor
	art.position = Vector2((slot.size.x - art.size.x) * 0.5, slot.size.y - art.size.y)


func select_difficulty(id: String) -> void:
	if disabled or not _buttons.has(id):
		return
	_buttons[id].button_pressed = true
	selected_id = id
	_refresh_gates()
	selection_changed.emit(id)


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	var was_touch := _touch_mode
	var was_keyboard := _keyboard_mode
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		_touch_mode = true
		_keyboard_mode = false
	elif event is InputEventMouseMotion or event is InputEventMouseButton:
		_touch_mode = false
		_keyboard_mode = false
	elif event.is_action_pressed("ui_focus_next") or event.is_action_pressed("ui_focus_prev") or event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right") or event.is_action_pressed("ui_up") or event.is_action_pressed("ui_down"):
		_keyboard_mode = true
	if was_touch != _touch_mode or was_keyboard != _keyboard_mode:
		_refresh_gates()


func _refresh_gates() -> void:
	for id in _buttons:
		_refresh_gate(id)


func _refresh_gate(id: String) -> void:
	if not _buttons.has(id):
		return
	var button := _buttons[id]
	var focused := not disabled and _keyboard_mode and button.has_focus()
	if not _artwork.has(id):
		button.add_theme_color_override("font_focus_color", Color(1.0, 0.83, 0.48) if focused else button.get_theme_color("font_color"))
		return
	var opened := selected_id == id or (not disabled and not _touch_mode and button.is_hovered())
	var texture := _opened[id] if opened else _closed[id]
	if _artwork[id].texture != texture:
		_artwork[id].texture = texture
		_fit_artwork(id)
	_artwork[id].self_modulate = Color(1.12, 1.07, 0.92) if focused else Color.WHITE
	if _captions.has(id):
		_captions[id].set_revealed(opened)


func fit_to_parent() -> void:
	var viewport_size := get_viewport_rect().size
	columns = maxi(1, mini(_buttons.size(), 2 if viewport_size.x < viewport_size.y else 4))
	var area := get_parent() as Control
	if area == null or _buttons.is_empty() or area.size.x <= 0.0 or area.size.y <= 0.0:
		return
	var rows := ceili(float(_buttons.size()) / columns)
	var horizontal_gaps := float(get_theme_constant("h_separation") * (columns - 1))
	var vertical_gaps := float(get_theme_constant("v_separation") * (rows - 1))
	var available_width := (area.size.x - horizontal_gaps) / columns
	var available_height := (area.size.y - vertical_gaps) / rows
	var caption_space := clampf(minf(available_width * 0.25, available_height * 0.33), CAPTION_MIN_HEIGHT, CAPTION_MAX_HEIGHT)
	var caption_height := caption_space + CAPTION_GAP
	var gate_width := minf(available_width, maxf(GATE_MIN_WIDTH, available_height - caption_height))
	var gate_height := minf(available_height, gate_width + caption_height)
	_fit_captions(gate_width, caption_space)
	var target := Vector2(gate_width * columns + horizontal_gaps, gate_height * rows + vertical_gaps)
	size = target.max(get_combined_minimum_size())
	position = (area.size - size) * 0.5
