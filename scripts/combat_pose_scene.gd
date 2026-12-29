@tool
class_name CombatPoseScene
extends Node2D

const REFERENCE_HEIGHT: float = 1000.0


static func relative_transform(root: Node2D, node: Node2D) -> Transform2D:
	var result := Transform2D.IDENTITY
	var current: Node = node
	while current != root:
		if current is Node2D:
			result = (current as Node2D).transform * result
		current = current.get_parent()
	return result


static func visible_sprite(root: Node2D, sprite: Sprite2D) -> bool:
	var current: Node = sprite
	while current != root:
		if current is CanvasItem and not (current as CanvasItem).visible:
			return false
		current = current.get_parent()
	return true


static func visible_rect(sprite: Sprite2D) -> Rect2:
	var rect := sprite.get_rect()
	if sprite.region_enabled or sprite.hframes != 1 or sprite.vframes != 1:
		return rect
	var texture := sprite.texture
	if not texture.has_meta(&"_combat_visible_rect"):
		var image := texture.get_image()
		var used := Rect2(Vector2.ZERO, texture.get_size())
		if image != null and not image.is_empty() and (not image.is_compressed() or image.decompress() == OK):
			var factor := texture.get_size() / Vector2(image.get_size())
			var image_rect := Rect2(image.get_used_rect())
			used = Rect2(image_rect.position * factor, image_rect.size * factor)
		texture.set_meta(&"_combat_visible_rect", used)
		texture.changed.connect(texture.remove_meta.bind(&"_combat_visible_rect"), CONNECT_ONE_SHOT)
	var used: Rect2 = texture.get_meta(&"_combat_visible_rect")
	if sprite.flip_h:
		used.position.x = rect.size.x - used.end.x
	if sprite.flip_v:
		used.position.y = rect.size.y - used.end.y
	return Rect2(rect.position + used.position, used.size)


static func bounds_of(root: Node2D, visible_only: bool = true) -> Rect2:
	var bounds := Rect2()
	for node in root.find_children("*", "Sprite2D", true, false):
		var sprite := node as Sprite2D
		if sprite.texture == null or not visible_sprite(root, sprite):
			continue
		var rect := visible_rect(sprite) if visible_only else sprite.get_rect()
		if not rect.has_area():
			continue
		var transformed := relative_transform(root, sprite) * rect
		bounds = bounds.merge(transformed) if bounds.has_area() else transformed
	return bounds


func artwork_bounds(visible_only: bool = false) -> Rect2:
	return bounds_of(self, visible_only)


func marker_position(marker_name: StringName, fallback: Vector2 = Vector2.ZERO) -> Vector2:
	var marker := get_node_or_null(NodePath("%" + String(marker_name))) as Marker2D
	return relative_transform(self, marker).origin if marker != null else fallback


func geometry() -> Dictionary:
	var bounds := artwork_bounds()
	if bounds.has_area():
		bounds = Rect2(bounds.position.floor(), bounds.end.ceil() - bounds.position.floor())
	if not bounds.has_area():
		return {}
	var texture: Texture2D
	for node in find_children("*", "Sprite2D", true, false):
		var sprite := node as Sprite2D
		if sprite.texture != null and visible_sprite(self, sprite):
			texture = sprite.texture
			break
	var result := {"bounds": bounds, "texture": texture,
		"ground": marker_position(&"Ground", bounds.position + bounds.size * Vector2(0.5, 1.0)),
		"hit": marker_position(&"Hit", bounds.position + bounds.size * Vector2(0.5, 0.4)),
		"effect": marker_position(&"Effect", bounds.position + bounds.size * Vector2(0.5, 0.4))}
	if get_node_or_null("%Mouth") is Marker2D:
		result["mouth"] = marker_position(&"Mouth")
	if get_node_or_null("%Contact") is Marker2D:
		result["contact"] = marker_position(&"Contact")
	return result


static func anchor(data: Dictionary, marker_name: String, fallback: Vector2) -> Vector2:
	if not data.has(marker_name):
		return fallback
	var bounds: Rect2 = data["bounds"]
	return (data[marker_name] - bounds.position) / bounds.size


static func viewport_for(parent: Node, packed: PackedScene, bounds: Rect2) -> SubViewport:
	if packed == null or not bounds.has_area():
		return null
	var node := packed.instantiate()
	if not node is CombatPoseScene:
		if node != null:
			node.free()
		return null
	var instance := node as CombatPoseScene
	var viewport := SubViewport.new()
	viewport.disable_3d = true
	viewport.transparent_bg = true
	viewport.world_2d = World2D.new()
	viewport.gui_disable_input = true
	viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE if instance.get_node_or_null("AnimationPlayer") != null else SubViewport.UPDATE_ONCE
	parent.add_child(viewport)
	viewport.add_child(instance)
	BattleRigCanvas.configure_viewport(viewport, instance, bounds)
	return viewport
