class_name ResourceCatalog
extends RefCounted

const RESOURCE_EXTENSION: String = ".tres"

static var _ids_by_directory: Dictionary = {}
static var _resources_by_directory: Dictionary = {}
static var _nested_paths_by_directory: Dictionary = {}
static var _mutex := Mutex.new()
static var _content_revision: int = 0


static func content_revision() -> int:
	_mutex.lock()
	var revision := _content_revision
	_mutex.unlock()
	return revision


static func invalidate_content() -> void:
	_mutex.lock()
	_content_revision += 1
	_mutex.unlock()


static func list_ids(directory: String, recursive: bool = false) -> Array[String]:
	_mutex.lock()
	if recursive:
		var paths := _nested_paths(directory)
		var nested_ids: Array[String] = []
		nested_ids.assign(paths.keys())
		nested_ids.sort()
		_mutex.unlock()
		return nested_ids
	if not _ids_by_directory.has(directory):
		var ids: Array[String] = []
		for filename in ResourceLoader.list_directory(directory):
			if filename.ends_with(RESOURCE_EXTENSION):
				ids.append(filename.trim_suffix(RESOURCE_EXTENSION))
		ids.sort()
		_ids_by_directory[directory] = ids
	var cached: Array[String] = _ids_by_directory[directory]
	var result := cached.duplicate()
	_mutex.unlock()
	return result


static func _nested_paths(directory: String) -> Dictionary:
	if not _nested_paths_by_directory.has(directory):
		var paths: Dictionary = {}
		var duplicates: Dictionary = {}
		_collect_paths(directory, paths, duplicates)
		_nested_paths_by_directory[directory] = paths
	return _nested_paths_by_directory[directory]


static func _collect_paths(directory: String, paths: Dictionary, duplicates: Dictionary) -> void:
	for filename in ResourceLoader.list_directory(directory):
		if filename.begins_with("."):
			continue
		var path := directory.path_join(filename)
		if filename.ends_with("/"):
			_collect_paths(path.trim_suffix("/"), paths, duplicates)
		elif filename.ends_with(RESOURCE_EXTENSION):
			var id := filename.trim_suffix(RESOURCE_EXTENSION)
			if not is_valid_id(id) or duplicates.has(id):
				continue
			if paths.has(id):
				push_error("Duplicate resource ID '%s': %s, %s" % [id, paths[id], path])
				paths.erase(id)
				duplicates[id] = true
			else:
				paths[id] = path


static func invalidate_directory(directory: String) -> void:
	_mutex.lock()
	_ids_by_directory.erase(directory)
	_nested_paths_by_directory.erase(directory)
	_resources_by_directory.erase(directory)
	_content_revision += 1
	_mutex.unlock()


static func load_by_id(directory: String, resource_id: String, recursive: bool = false) -> Resource:
	if not is_valid_id(resource_id):
		return null
	_mutex.lock()
	if not _resources_by_directory.has(directory):
		_resources_by_directory[directory] = {}
	var resources: Dictionary = _resources_by_directory[directory]
	if resources.has(resource_id):
		var cached := resources[resource_id] as Resource
		_mutex.unlock()
		return cached
	var path: String = str(_nested_paths(directory).get(resource_id, "")) if recursive else directory.path_join(resource_id + RESOURCE_EXTENSION)
	_mutex.unlock()
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	var resource: Resource = ResourceLoader.load(path)
	if resource != null:
		_mutex.lock()
		if not resources.has(resource_id):
			resources[resource_id] = resource
			if not resource.changed.is_connected(invalidate_content):
				resource.changed.connect(invalidate_content)
		resource = resources[resource_id] as Resource
		_mutex.unlock()
	return resource


static func warm(directory: String, recursive: bool = false) -> void:
	for resource_id in list_ids(directory, recursive):
		load_by_id(directory, resource_id, recursive)


static func is_valid_id(resource_id: String) -> bool:
	if resource_id.is_empty():
		return false
	const VALID_CHARS: String = "abcdefghijklmnopqrstuvwxyz0123456789_"
	for character in resource_id:
		if not VALID_CHARS.contains(character):
			return false
	return true
