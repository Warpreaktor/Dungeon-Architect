extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var bar := BattleResourceBar.new()
	root.add_child(bar)
	for kind in [BattleResourceBar.Kind.HERO_HEALTH, BattleResourceBar.Kind.MONSTER_HEALTH, BattleResourceBar.Kind.BOSS_HEALTH]:
		bar.configure(kind)
		for width in [44.0, 80.0, 150.0, 260.0]:
			for limit in [26.0, BattleResourceBar.MAX_HEIGHT]:
				bar.fit(width, 13, limit)
				bar.size = Vector2(width, bar.custom_minimum_size.y)
				var art := bar._art
				var texture := art.texture
				assert(is_equal_approx(art.size.aspect(), texture.get_size().aspect()))
				assert(art.size.x <= width and art.size.y <= limit + 0.001)
				assert(art.position.x >= 0.0 and art.position.y >= -0.001)
				assert(art.get_rect().get_center().is_equal_approx(bar.size * 0.5))
				_check_caption(bar._caption, art, BattleResourceBar.HEALTH_BOUNDS if kind == BattleResourceBar.Kind.HERO_HEALTH else BattleResourceBar.MONSTER_BOUNDS)
				if kind == BattleResourceBar.Kind.HERO_HEALTH:
					_check_caption(bar._energy_caption, art, BattleResourceBar.ENERGY_BOUNDS)
		bar.fit(150.0, 13)
		bar.size = Vector2(150.0, bar.custom_minimum_size.y)
		var original_width := minf(150.0 * 0.76, 182.0)
		assert(is_equal_approx(bar._art.size.x / original_width, BattleResourceBar.DISPLAY_SCALE))
	bar.free()
	print("Battle resource bars: uniform scale, aspect ratio and captions OK")
	quit()


func _check_caption(label: Label, art: TextureRect, bounds: Vector4) -> void:
	var center := art.position + art.size * Vector2((bounds.x + bounds.z) * 0.5, (bounds.y + bounds.w) * 0.5)
	assert(label.get_rect().get_center().distance_to(center) < 1.0)
