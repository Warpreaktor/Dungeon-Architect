class_name ContentWorkshopExport
extends RefCounted

const DIRECTORY := "user://content_exports"
const HEADER := ["category", "id", "name", "field", "type", "value", "source_path"]


static func export_csv(path: String = "") -> Dictionary:
	if not DeveloperMode.is_enabled():
		return {"ok": false, "error": "Режим разработчика выключен"}
	if path.is_empty():
		path = _unique_path()
	if not path.begins_with(DIRECTORY + "/") or path.contains("..") or not path.ends_with(".csv"):
		return {"ok": false, "error": "Недопустимый путь экспорта"}
	if FileAccess.file_exists(path):
		return {"ok": false, "error": "Файл экспорта уже существует"}
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIRECTORY)) != OK:
		return {"ok": false, "error": "Не удалось создать каталог экспорта"}
	var temporary := path + ".tmp"
	if FileAccess.file_exists(temporary):
		return {"ok": false, "error": "Временный файл экспорта занят"}
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return {"ok": false, "error": "Не удалось открыть файл экспорта"}
	file.store_csv_line(PackedStringArray(HEADER))
	var rows := 0
	for category in ContentCatalog.categories():
		for resource_id in ContentCatalog.list_ids(category):
			var resource := ContentCatalog.get_resource(category, resource_id)
			if resource == null:
				continue
			var name := ContentWorkshopIndex.display_name(category, resource_id, resource)
			var path_value := resource.resource_path.get_slice("::", 0)
			for property in resource.get_property_list():
				if not (int(property["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE) or not (int(property["usage"]) & PROPERTY_USAGE_EDITOR):
					continue
				var field_name := str(property["name"])
				var value: Variant = resource.get(field_name)
				var value_type := type_string(typeof(value))
				var encoded := _display_value(value)
				file.store_csv_line(PackedStringArray([
					_safe_text(category), _safe_text(resource_id), _safe_text(name),
					_safe_text(field_name), value_type, _safe_text(encoded, typeof(value) in [TYPE_INT, TYPE_FLOAT]), _safe_text(path_value)
				]))
				rows += 1
	var write_error := file.get_error()
	file.close()
	if write_error != OK:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(temporary))
		return {"ok": false, "error": "Ошибка записи CSV"}
	var result := DirAccess.rename_absolute(ProjectSettings.globalize_path(temporary), ProjectSettings.globalize_path(path))
	if result != OK:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(temporary))
		return {"ok": false, "error": "Не удалось завершить экспорт"}
	return {"ok": true, "path": ProjectSettings.globalize_path(path), "rows": rows}


static func _unique_path() -> String:
	var timestamp := Time.get_datetime_string_from_system().replace(":", "-").replace("T", "_")
	var base := DIRECTORY + "/content_" + timestamp
	var path := base + ".csv"
	var suffix := 1
	while FileAccess.file_exists(path):
		path = "%s_%03d.csv" % [base, suffix]
		suffix += 1
	return path


static func _safe_text(value: String, numeric: bool = false) -> String:
	var first := value.lstrip(" \t\r\n")
	if not numeric and not first.is_empty() and (first[0] in ["=", "+", "-", "@"]):
		return "'" + value
	return value


static func _display_value(value: Variant) -> String:
	if value == null:
		return ""
	if value is Resource:
		return value.resource_path
	if value is Array or value is PackedStringArray:
		var values := PackedStringArray()
		for element in value:
			values.append(_display_value(element))
		return JSON.stringify(Array(values))
	if value is Dictionary:
		var output: Dictionary = {}
		for key in value:
			output[str(key)] = _display_value(value[key])
		return JSON.stringify(output)
	if value is bool:
		return "true" if value else "false"
	return str(value)
