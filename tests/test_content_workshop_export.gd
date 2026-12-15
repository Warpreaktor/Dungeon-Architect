extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var previous := DeveloperMode.is_enabled()
	assert(DeveloperMode.set_enabled(true))
	var path := "user://content_exports/content_catalog_test.csv"
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var source_path := "res://abilities/heroes/greb/greb_peck_while_hot.tres"
	var source_hash := FileAccess.get_sha256(source_path)
	assert(not ContentWorkshopExport.export_csv("res://abilities/test.csv").get("ok", false))
	var result := ContentWorkshopExport.export_csv(path)
	assert(result.get("ok", false))
	assert(result["rows"] > ContentCatalog.list_ids(ContentCatalog.ITEM).size())
	assert(FileAccess.get_sha256(source_path) == source_hash)
	var file := FileAccess.open(path, FileAccess.READ)
	assert(file != null)
	assert(file.get_csv_line() == PackedStringArray(ContentWorkshopExport.HEADER))
	var seen: Dictionary = {}
	var total := 0
	while file.get_position() < file.get_length():
		var fields := file.get_csv_line()
		assert(fields.size() == ContentWorkshopExport.HEADER.size())
		var key := str(fields[0]) + "/" + str(fields[1])
		seen[key] = true
		total += 1
	file.close()
	assert(total == result["rows"])
	for category in ContentCatalog.categories():
		for resource_id in ContentCatalog.list_ids(category):
			assert(seen.has(category + "/" + resource_id))
	assert(seen.has(ContentCatalog.EFFECT + "/" + ContentCatalog.effect_id("greb_peck_while_hot", 0)))
	assert(not ContentWorkshopExport.export_csv(path).get("ok", false))
	assert(ContentWorkshopExport._safe_text("=2+2") == "'=2+2")
	assert(ContentWorkshopExport._safe_text("  =2+2") == "'  =2+2")
	assert(ContentWorkshopExport._safe_text("-3", true) == "-3")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	assert(DeveloperMode.set_enabled(previous))
	print("Content export: %d CSV rows and all categories OK" % total)
	quit()
