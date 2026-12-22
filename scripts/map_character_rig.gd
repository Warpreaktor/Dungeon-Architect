class_name MapCharacterRig
extends Node2D

@export var render_size: Vector2i = Vector2i(256, 256)
@export var map_padding: Vector2i = Vector2i.ZERO
@onready var skeleton: Skeleton2D = $Skeleton2D
@onready var animation_player: AnimationPlayer = $AnimationPlayer


func map_draw_rect(cell_rect: Rect2) -> Rect2:
	var frame_size := Vector2(render_size - map_padding * 2)
	if frame_size.x <= 0.0 or frame_size.y <= 0.0:
		return cell_rect
	var padding := cell_rect.size * Vector2(map_padding) / frame_size
	return Rect2(cell_rect.position - padding, cell_rect.size + padding * 2.0)


func set_tier_badge(texture: Texture2D) -> void:
	var badge := get_node_or_null("TierBadge") as Sprite2D
	if texture == null:
		if badge != null:
			badge.hide()
		return
	if badge == null:
		badge = Sprite2D.new()
		badge.name = "TierBadge"
		var frame := get_node_or_null("Frame") as Sprite2D
		badge.z_index = frame.z_index + 1 if frame != null else -1
		add_child(badge)
	badge.texture = texture
	badge.position = Vector2(render_size) * 0.5
	badge.scale = Vector2(render_size - map_padding * 2) / texture.get_size()
	badge.show()


func start_walk(direction: Vector2, duration: float) -> void:
	if not is_node_ready():
		return
	if not is_zero_approx(direction.x):
		var horizontal := -1.0 if direction.x < 0.0 else 1.0
		skeleton.transform = Transform2D(Vector2(horizontal, 0.0), Vector2.DOWN, skeleton.position)
	if animation_player.has_animation(&"walk"):
		var cycle := animation_player.get_animation(&"walk").length
		animation_player.play(&"walk", -1.0, cycle / maxf(duration, 0.001))
		animation_player.seek(0.0, true)


func stop_walk() -> void:
	if is_node_ready() and animation_player.has_animation(&"idle") and animation_player.current_animation != &"idle":
		animation_player.play(&"idle")


static func create_viewport(rig: MapCharacterRig) -> SubViewport:
	var viewport := SubViewport.new()
	viewport.size = rig.render_size
	viewport.transparent_bg = true
	viewport.world_2d = World2D.new()
	viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	viewport.gui_disable_input = true
	return viewport
