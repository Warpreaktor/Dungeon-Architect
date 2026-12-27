class_name ContentWorkshopStore
extends RefCounted

const READ_ONLY_FIELDS := ["hero_id", "monster_id", "item_id", "ability_id"]
const SUPPORTED_TYPES := [TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_STRING]


static func can_edit(resource: Resource) -> bool:
	return DeveloperMode.is_enabled() and not source_path(resource).is_empty()


static func source_path(resource: Resource) -> String:
	if resource == null:
		return ""
	var path := resource.resource_path.get_slice("::", 0)
	if not path.begins_with("res://") or not path.ends_with(".tres") or path.contains(".."):
		return ""
	return path if FileAccess.file_exists(path) else ""


static func fields(resource: Resource) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if resource == null:
		return result
	for property in resource.get_property_list():
		var usage := int(property["usage"])
		if not (usage & PROPERTY_USAGE_EDITOR) or not (usage & PROPERTY_USAGE_SCRIPT_VARIABLE):
			continue
		var name := str(property["name"])
		if name in READ_ONLY_FIELDS or name.ends_with("_id") or name.ends_with("_ids") or ContentWorkshopIndex.is_legacy_damage_field(resource, name):
			continue
		var value: Variant = resource.get(name)
		var kind := int(property["type"])
		if kind in SUPPORTED_TYPES:
			result.append({"key": name, "name": name, "value": value, "type": kind, "hint": int(property["hint"]), "hint_string": str(property["hint_string"])})
		elif kind == TYPE_DICTIONARY and value is Dictionary:
			for child_key in value:
				if typeof(child_key) != TYPE_STRING or str(child_key).is_empty():
					continue
				var item: Variant = value[child_key]
				if typeof(item) not in SUPPORTED_TYPES:
					continue
				result.append({"key": name + "." + child_key, "name": "%s[%s]" % [name, child_key], "value": item, "type": typeof(item), "hint": PROPERTY_HINT_NONE, "hint_string": ""})
	return result


static func preview(resource: Resource, changes: Dictionary) -> Dictionary:
	if not can_edit(resource):
		return {"ok": false, "error": "Редактирование недоступно"}
	if changes.is_empty():
		return {"ok": false, "error": "Изменений нет"}
	var specs: Dictionary = {}
	for field in fields(resource):
		specs[field["key"]] = field
	var draft := resource.duplicate(true)
	if draft == null:
		return {"ok": false, "error": "Не удалось подготовить копию ресурса"}
	var changed: Array[Dictionary] = []
	for key in changes:
		if not specs.has(key):
			return {"ok": false, "error": "Поле недоступно: " + str(key)}
		var field: Dictionary = specs[key]
		var value: Variant = changes[key]
		if typeof(value) != int(field["type"]):
			return {"ok": false, "error": "Неверный тип поля: " + str(key)}
		var validation := _check_hint(field, value)
		if not validation.is_empty():
			return {"ok": false, "error": "%s: %s" % [key, validation]}
		if value == field["value"]:
			continue
		var root_key := str(key).get_slice(".", 0)
		if str(key).contains("."):
			var nested := draft.get(root_key) as Dictionary
			if nested == null:
				return {"ok": false, "error": "Недоступен словарь: " + root_key}
			nested = nested.duplicate(true)
			nested[str(key).substr(root_key.length() + 1)] = value
			draft.set(root_key, nested)
		else:
			draft.set(root_key, value)
		changed.append({"key": str(key), "before": field["value"], "after": value})
	if changed.is_empty():
		return {"ok": false, "error": "Изменений нет"}
	if draft.has_method("validation_error"):
		var error: String = draft.call("validation_error")
		if not error.is_empty():
			return {"ok": false, "error": error}
	var path := source_path(resource)
	return {"ok": true, "path": path, "hash": FileAccess.get_sha256(path), "changes": changed}


static func save(resource: Resource, prepared: Dictionary) -> Dictionary:
	if not can_edit(resource) or not prepared.get("ok", false):
		return {"ok": false, "error": "Сохранение недоступно"}
	var path := source_path(resource)
	if path != str(prepared.get("path", "")) or FileAccess.get_sha256(path) != str(prepared.get("hash", "")):
		return {"ok": false, "error": "Файл был изменён после предпросмотра"}
	var changes: Dictionary = {}
	for field in prepared["changes"]:
		changes[field["key"]] = field["after"]
	var current := preview(resource, changes)
	if not current.get("ok", false) or current["changes"] != prepared["changes"]:
		return {"ok": false, "error": "Данные изменились после предпросмотра"}
	var original := FileAccess.get_file_as_string(path)
	var section := resource.resource_path.get_slice("::", 1) if resource.resource_path.contains("::") else ""
	var updated := original
	var root_updates: Dictionary = {}
	for field in prepared["changes"]:
		var key := str(field["key"])
		var root_key := key.get_slice(".", 0)
		if key.contains("."):
			var dictionary: Dictionary = root_updates.get(root_key, resource.get(root_key).duplicate(true))
			dictionary[key.substr(root_key.length() + 1)] = field["after"]
			root_updates[root_key] = dictionary
		else:
			root_updates[root_key] = field["after"]
	for key in root_updates:
		updated = _replace_property(updated, section, str(key), var_to_str(root_updates[key]))
		if updated.is_empty():
			return {"ok": false, "error": "Не удалось найти раздел ресурса"}
	var temporary := path.get_base_dir().path_join("." + path.get_file().trim_suffix(".tres") + ".workshop.tres")
	if FileAccess.file_exists(temporary):
		return {"ok": false, "error": "Существует незавершённый временный файл"}
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return {"ok": false, "error": "Нет доступа к файлу ресурса"}
	file.store_string(updated)
	file.close()
	var loaded := ResourceLoader.load(temporary, "", ResourceLoader.CACHE_MODE_IGNORE)
	if loaded == null:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(temporary))
		return {"ok": false, "error": "Godot не смог прочитать изменённый ресурс"}
	var target := _find_section_resource(loaded, section)
	if target == null:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(temporary))
		return {"ok": false, "error": "Вложенный ресурс не найден после записи"}
	for key in root_updates:
		if target.get(key) != root_updates[key]:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(temporary))
			return {"ok": false, "error": "Проверка записанных значений не прошла"}
	for candidate in [target, loaded]:
		if candidate.has_method("validation_error") and not str(candidate.call("validation_error")).is_empty():
			DirAccess.remove_absolute(ProjectSettings.globalize_path(temporary))
			return {"ok": false, "error": "Проверка ресурса после записи не прошла"}
	var status := DirAccess.rename_absolute(ProjectSettings.globalize_path(temporary), ProjectSettings.globalize_path(path))
	if status != OK:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(temporary))
		return {"ok": false, "error": "Не удалось заменить исходный файл"}
	for key in root_updates:
		resource.set(key, root_updates[key])
	ResourceCatalog.invalidate_content()
	resource.emit_changed()
	return {"ok": true, "path": path}


static func _check_hint(field: Dictionary, value: Variant) -> String:
	if int(field["hint"]) == PROPERTY_HINT_ENUM and value is int:
		var allowed: Array[int] = enum_values(field)
		return "Недопустимый вариант" if not allowed.has(value) else ""
	if int(field["hint"]) == PROPERTY_HINT_RANGE and (value is int or value is float):
		var tokens := str(field["hint_string"]).split(",")
		if tokens.size() >= 2:
			if float(value) < tokens[0].to_float() and not tokens.has("or_less"):
				return "Значение меньше допустимого"
			if float(value) > tokens[1].to_float() and not tokens.has("or_greater"):
				return "Значение больше допустимого"
	return ""


static func enum_values(field: Dictionary) -> Array[int]:
	var result: Array[int] = []
	var current := 0
	for choice in str(field["hint_string"]).split(","):
		var parts := choice.split(":")
		if parts.size() >= 2 and parts[1].strip_edges().is_valid_int():
			current = parts[1].strip_edges().to_int()
		result.append(current)
		current += 1
	return result


static func _replace_property(contents: String, section_id: String, property: String, serialized: String) -> String:
	var lines := contents.split("\n")
	var section_start := -1
	var section_end := lines.size()
	for i in lines.size():
		var line := lines[i].strip_edges()
		var is_header := line.begins_with("[resource]") if section_id.is_empty() else (line.begins_with("[sub_resource ") and line.contains('id="' + section_id + '"'))
		if is_header:
			section_start = i
			break
	if section_start < 0:
		return ""
	for i in range(section_start + 1, lines.size()):
		if lines[i].begins_with("["):
			section_end = i
			break
	var entry := -1
	for i in range(section_start + 1, section_end):
		if lines[i].begins_with(property + " ="):
			entry = i
			break
	if entry >= 0:
		var end := entry + 1
		while end < section_end:
			if lines[end].strip_edges().is_empty() or lines[end].begins_with("[") or (lines[end].find(" = ") > 0 and not lines[end].begins_with("\"") and not lines[end].begins_with(" ") and not lines[end].begins_with("\t")):
				break
			end += 1
		for _i in range(entry, end):
			lines.remove_at(entry)
		lines.insert(entry, property + " = " + serialized)
	else:
		lines.insert(section_end, property + " = " + serialized)
	return "\n".join(lines)


static func _find_section_resource(root: Resource, section_id: String) -> Resource:
	if section_id.is_empty():
		return root
	var visited: Dictionary = {}
	var pending: Array[Resource] = [root]
	while not pending.is_empty():
		var current := pending.pop_back() as Resource
		if visited.has(current.get_instance_id()):
			continue
		visited[current.get_instance_id()] = true
		if current.resource_path == root.resource_path + "::" + section_id:
			return current
		for property in current.get_property_list():
			if not (int(property["usage"]) & PROPERTY_USAGE_STORAGE):
				continue
			var value: Variant = current.get(str(property["name"]))
			if value is Resource:
				if value.resource_path.begins_with(root.resource_path + "::"):
					pending.append(value)
			elif value is Array:
				for child in value:
					if child is Resource and child.resource_path.begins_with(root.resource_path + "::"):
						pending.append(child)
			elif value is Dictionary:
				for child in value.values():
					if child is Resource and child.resource_path.begins_with(root.resource_path + "::"):
						pending.append(child)
	return null
