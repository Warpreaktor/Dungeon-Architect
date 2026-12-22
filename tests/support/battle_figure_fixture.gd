extends RefCounted


static func visible_rect(portrait: TextureRect) -> Rect2:
	var profile := BattleFigureLayout.combat_profile(portrait)
	var rect := BattleFigureLayout.visual_rect(portrait)
	if profile == null or not profile.uses_idle_rig():
		return Rect2(portrait.global_position + rect.position, rect.size)
	var rig := portrait.get_node("CombatIdleViewport").get_child(0) as Node2D
	var frame := profile.idle_render_frame()
	var art := BattleRigCanvas.artwork_bounds(rig)
	assert(art.has_area() and frame.encloses(art))
	var factor := rect.size / frame.size
	return Rect2(portrait.global_position + rect.position + (art.position - frame.position) * factor, art.size * factor)
