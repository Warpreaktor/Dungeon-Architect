class_name GameTooltip
extends PanelContainer

const TOOLTIP_THEME: Theme = preload("res://themes/game_tooltip.tres")
const MAX_WIDTH: float = 360.0
const SCREEN_MARGIN: float = 10.0
const MAX_HEIGHT_SHARE: float = 0.82
const SPACING: int = 6
const ICON_SIDE: float = 32.0
const CLOSE_SIDE: float = 44.0

signal close_requested

var interactive: bool = false
var heading: Label
var description: Label
var scroll: ScrollContainer
var _top: HBoxContainer
var _icon: TextureRect
var _separator: HSeparator
var _close: Button
var _layout_revision: int = 0


func _ready() -> void:
	theme = TOOLTIP_THEME
	mouse_filter = Control.MOUSE_FILTER_STOP if interactive else Control.MOUSE_FILTER_IGNORE
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", SPACING)
	add_child(column)
	_top = HBoxContainer.new()
	_top.add_theme_constant_override("separation", SPACING)
	column.add_child(_top)
	_icon = TextureRect.new()
	_icon.custom_minimum_size = Vector2.ONE * ICON_SIDE
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.hide()
	_top.add_child(_icon)
	heading = Label.new()
	heading.theme_type_variation = &"TooltipHeading"
	heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_top.add_child(heading)
	if interactive:
		_close = Button.new()
		_close.text = "×"
		_close.custom_minimum_size = Vector2.ONE * CLOSE_SIDE
		_close.pressed.connect(func() -> void: close_requested.emit())
		_top.add_child(_close)
	_separator = HSeparator.new()
	column.add_child(_separator)
	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(scroll)
	description = Label.new()
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(description)
	if not interactive:
		_ignore_mouse(column)


func _ignore_mouse(node: Node) -> void:
	if node is Control:
		(node as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in node.get_children(true):
		_ignore_mouse(child)


func set_content(title: String, body: String, icon: Texture2D = null) -> void:
	if title.length() > 80:
		body = title + ("\n" + body if not body.is_empty() else "")
		title = ""
	heading.text = title
	heading.visible = not title.is_empty()
	description.text = body
	_icon.texture = icon
	_icon.visible = icon != null
	_top.visible = heading.visible or _icon.visible or interactive
	_separator.visible = _top.visible and not body.is_empty()
	scroll.visible = not body.is_empty()
	scroll.scroll_vertical = 0


func fit_to_viewport(viewport_size: Vector2) -> void:
	var width := maxf(1.0, minf(MAX_WIDTH, viewport_size.x - SCREEN_MARGIN * 2.0))
	var style := get_theme_stylebox("panel")
	var inner_width := maxf(1.0, width - style.get_minimum_size().x)
	var title_width := inner_width
	if _icon.visible:
		title_width -= ICON_SIDE + SPACING
	if interactive:
		title_width -= CLOSE_SIDE + SPACING
	var title_height := _text_height(heading, title_width)
	heading.custom_minimum_size.y = title_height
	var header_height := maxf(title_height, CLOSE_SIDE if interactive else 0.0)
	if _icon.visible:
		header_height = maxf(header_height, ICON_SIDE)
	var max_height := maxf(1.0, minf(viewport_size.y * MAX_HEIGHT_SHARE, viewport_size.y - SCREEN_MARGIN * 2.0))
	var body_width := maxf(1.0, inner_width - scroll.get_v_scroll_bar().get_combined_minimum_size().x)
	var body_height := _text_height(description, body_width)
	var overhead := style.get_minimum_size().y + header_height + SPACING * 2 + _separator.get_combined_minimum_size().y
	scroll.custom_minimum_size.y = minf(body_height + 2.0, maxf(1.0, max_height - overhead)) if scroll.visible else 0.0
	custom_minimum_size.x = width
	size = Vector2(width, 0.0)
	_layout_revision += 1
	modulate.a = 0.0
	_settle_size.call_deferred(_layout_revision)


func _settle_size(revision: int) -> void:
	for index in range(2):
		await get_tree().process_frame
		if revision != _layout_revision or not is_inside_tree():
			return
		size = Vector2(custom_minimum_size.x, get_combined_minimum_size().y)
	modulate.a = 1.0


func _text_height(label: Label, width: float) -> float:
	if label.text.is_empty():
		return 0.0
	var font := label.get_theme_font("font")
	var font_size := label.get_theme_font_size("font_size")
	return ceilf(font.get_multiline_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, maxf(1.0, width), font_size).y)


func place_above(anchor: Rect2, viewport_rect: Rect2) -> void:
	var x := anchor.get_center().x - size.x * 0.5
	var y := anchor.position.y - size.y - SCREEN_MARGIN
	if y < viewport_rect.position.y + SCREEN_MARGIN:
		y = anchor.end.y + SCREEN_MARGIN
	position = clamp_position(Vector2(x, y), viewport_rect)


func clamp_position(wanted: Vector2, viewport_rect: Rect2) -> Vector2:
	var lower := viewport_rect.position + Vector2.ONE * SCREEN_MARGIN
	var upper := (viewport_rect.end - size - Vector2.ONE * SCREEN_MARGIN).max(lower)
	return wanted.clamp(lower, upper)
