class_name AdventureThemeZones
extends RefCounted

const METADATA_KEY := "adventure_zones"
const VERSION := 1
const MAX_ZONES := 8
const DIRECTIONS: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]


static func palette_for(primary: Dictionary, themes: Array[AdventureThemeDefinition], count: int, seed_value: int) -> Array[Dictionary]:
	var palette: Array[Dictionary] = [_material_pair(primary)]
	var remaining: Array[AdventureThemeDefinition] = []
	for theme in themes:
		if theme.theme_id != primary.theme_id:
			remaining.append(theme)
	var theme_rng := RandomNumberGenerator.new()
	theme_rng.seed = seed_value
	var material_rng := RandomNumberGenerator.new()
	material_rng.seed = AdventureOfferParameters._domain_seed(str(seed_value), "materials")
	while palette.size() < count and not remaining.is_empty():
		var pair := AdventureThemeCatalog.choose_materials(remaining, theme_rng, material_rng)
		if pair.is_empty():
			break
		palette.append(pair)
		for index in range(remaining.size()):
			if remaining[index].theme_id == pair.theme_id:
				remaining.remove_at(index)
				break
	return palette


static func _material_pair(value: Dictionary) -> Dictionary:
	return {"theme_id": value.theme_id, "floor_style_id": value.floor_style_id, "wall_style_id": value.wall_style_id}


static func valid_palette(raw: Variant, primary: Dictionary) -> bool:
	if not raw is Array or raw.size() < 2 or raw.size() > MAX_ZONES or not primary.has_all(["theme_id", "floor_style_id", "wall_style_id"]):
		return false
	var seen := {}
	for entry in raw:
		if not entry is Dictionary:
			return false
		for key in ["theme_id", "floor_style_id", "wall_style_id"]:
			if not entry.get(key) is String or not ResourceCatalog.is_valid_id(entry[key]):
				return false
		if seen.has(entry.theme_id):
			return false
		seen[entry.theme_id] = true
	return _material_pair(raw[0]) == _material_pair(primary)


static func resolve_palette(variant: Dictionary) -> void:
	if not variant.has("zone_palette"):
		return
	var palette: Array[Dictionary] = [_material_pair(variant)]
	var seen := {variant.theme_id: true}
	for index in range(1, variant.zone_palette.size()):
		var pair: Dictionary = variant.zone_palette[index]
		var floor_style := TerrainStyleCatalog.definition(pair.floor_style_id)
		var wall_style := TerrainStyleCatalog.definition(pair.wall_style_id)
		if floor_style == null or floor_style.terrain_kind != "floor" or wall_style == null or wall_style.terrain_kind != "wall":
			pair = AdventureThemeCatalog.resolve_materials(pair.theme_id, variant.generation.profile_id, pair.floor_style_id, pair.wall_style_id)
		if not pair.is_empty() and not seen.has(pair.theme_id):
			palette.append(_material_pair(pair))
			seen[pair.theme_id] = true
	if palette.size() > 1:
		variant.zone_palette = palette
	else:
		variant.erase("zone_palette")


static func apply(draft: DungeonGenerationDraft, primary: Dictionary, palette: Array, cancellation: GenerationCancellation = null) -> bool:
	var dungeon := draft.map_data
	var selected: Array = palette.slice(0, mini(palette.size(), draft.area_rooms.size()))
	var owners := PackedInt32Array()
	owners.resize(dungeon.width * dungeon.height)
	owners.fill(0)
	if selected.size() > 1:
		owners = _partition(draft, selected.size(), cancellation)
		if owners.is_empty():
			return false
		var zones: Array = []
		for index in range(selected.size()):
			var zone: Dictionary = selected[index].duplicate(true)
			zone["id"] = "zone_%d" % (index + 1)
			zones.append(zone)
		var rows: Array = []
		for y in range(dungeon.height):
			var row: Array = []
			for x in range(dungeon.width):
				row.append(owners[y * dungeon.width + x])
			rows.append(row)
		dungeon.metadata[METADATA_KEY] = {"version": VERSION, "zones": zones, "rows": rows}
	else:
		selected = [primary]
	var styles: Array = []
	for y in range(dungeon.height):
		if GenerationCancellation.requested(cancellation):
			return false
		for x in range(dungeon.width):
			var pair: Dictionary = selected[owners[y * dungeon.width + x]]
			if pair.floor_style_id != TerrainStyleCatalog.default_id("floor"):
				styles.append({"x": x, "y": y, "kind": "floor", "style": pair.floor_style_id})
			if dungeon.get_terrain(x, y) == "wall" and pair.wall_style_id != TerrainStyleCatalog.default_id("wall"):
				styles.append({"x": x, "y": y, "kind": "wall", "style": pair.wall_style_id})
	if not dungeon.restore_terrain_styles(styles, true):
		return false
	return selected.size() == 1 or validate(dungeon, primary)


static func _partition(draft: DungeonGenerationDraft, count: int, cancellation: GenerationCancellation) -> PackedInt32Array:
	var dungeon := draft.map_data
	var owners := PackedInt32Array()
	owners.resize(dungeon.width * dungeon.height)
	owners.fill(-1)
	var room_by_cell: Dictionary[Vector2i, int] = {}
	var room_cells: Array[Array] = []
	for index in range(draft.area_rooms.size()):
		var room := draft.area_rooms[index]
		var cells: Array[Vector2i] = []
		for y in range(room.position.y, room.end.y):
			for x in range(room.position.x, room.end.x):
				if dungeon.get_terrain(x, y) == "floor":
					var cell := Vector2i(x, y)
					cells.append(cell)
					room_by_cell[cell] = index
		room_cells.append(cells)
	var seeds := _seed_rooms(draft, count)
	var queue: Array[Vector2i] = []
	for index in range(seeds.size()):
		for cell: Vector2i in room_cells[seeds[index]]:
			owners[cell.y * dungeon.width + cell.x] = index
			queue.append(cell)
	var cursor := 0
	while cursor < queue.size():
		if cursor % 128 == 0 and GenerationCancellation.requested(cancellation):
			return PackedInt32Array()
		var cell := queue[cursor]
		cursor += 1
		var owner := owners[cell.y * dungeon.width + cell.x]
		for direction in DIRECTIONS:
			var neighbor := cell + direction
			if not dungeon.contains(neighbor.x, neighbor.y) or dungeon.get_terrain(neighbor.x, neighbor.y) != "floor" or owners[neighbor.y * dungeon.width + neighbor.x] >= 0:
				continue
			if room_by_cell.has(neighbor):
				for member: Vector2i in room_cells[room_by_cell[neighbor]]:
					owners[member.y * dungeon.width + member.x] = owner
					queue.append(member)
			else:
				owners[neighbor.y * dungeon.width + neighbor.x] = owner
				queue.append(neighbor)
	for y in range(dungeon.height):
		for x in range(dungeon.width):
			if dungeon.get_terrain(x, y) == "floor" and owners[y * dungeon.width + x] < 0:
				return PackedInt32Array()
	cursor = 0
	while cursor < queue.size():
		if cursor % 128 == 0 and GenerationCancellation.requested(cancellation):
			return PackedInt32Array()
		var cell := queue[cursor]
		cursor += 1
		var owner := owners[cell.y * dungeon.width + cell.x]
		for direction in DIRECTIONS:
			var neighbor := cell + direction
			if not dungeon.contains(neighbor.x, neighbor.y) or owners[neighbor.y * dungeon.width + neighbor.x] >= 0:
				continue
			owners[neighbor.y * dungeon.width + neighbor.x] = owner
			queue.append(neighbor)
	return owners


static func _seed_rooms(draft: DungeonGenerationDraft, count: int) -> Array[int]:
	var graph := draft.graph
	var adjacency: Array[Array] = []
	for index in range(graph.areas.size()):
		adjacency.append([])
	for edge in graph.transitions:
		adjacency[edge.from].append(edge.to)
		adjacency[edge.to].append(edge.from)
	var seeds: Array[int] = [graph.entrance_id]
	while seeds.size() < count:
		var distances := PackedInt32Array()
		distances.resize(graph.areas.size())
		distances.fill(-1)
		var queue := seeds.duplicate()
		for seed_room in seeds:
			distances[seed_room] = 0
		var cursor := 0
		while cursor < queue.size():
			var room: int = queue[cursor]
			cursor += 1
			for neighbor: int in adjacency[room]:
				if distances[neighbor] < 0:
					distances[neighbor] = distances[room] + 1
					queue.append(neighbor)
		var farthest := -1
		for secret in [false, true]:
			for index in range(distances.size()):
				if (graph.areas[index].kind == "secret") != secret or distances[index] <= 0:
					continue
				if farthest < 0 or distances[index] > distances[farthest]:
					farthest = index
			if farthest >= 0:
				break
		if farthest < 0:
			break
		seeds.append(farthest)
	return seeds


static func matches_palette(raw: Variant, variant: Dictionary) -> bool:
	if raw == null:
		return not variant.has("zone_palette")
	if not raw is Dictionary or not raw.get("zones") is Array or not variant.has("zone_palette") or raw.zones.size() < 2 or raw.zones.size() > variant.zone_palette.size():
		return false
	for index in range(raw.zones.size()):
		var zone: Variant = raw.zones[index]
		if not zone is Dictionary or not zone.has_all(["theme_id", "floor_style_id", "wall_style_id"]) or _material_pair(zone) != variant.zone_palette[index]:
			return false
	return true


static func validate(dungeon: DungeonMap, primary: Dictionary) -> bool:
	var raw: Variant = dungeon.metadata.get(METADATA_KEY)
	if not raw is Dictionary or raw.get("version") != VERSION or not raw.get("zones") is Array or not raw.get("rows") is Array:
		return false
	var zones: Array = raw.zones
	var rows: Array = raw.rows
	if not valid_palette(zones, primary) or rows.size() != dungeon.height:
		return false
	for index in range(zones.size()):
		if zones[index].get("id") != "zone_%d" % (index + 1):
			return false
	var floor_counts := PackedInt32Array()
	floor_counts.resize(zones.size())
	var cell_counts := PackedInt32Array()
	cell_counts.resize(zones.size())
	var starts := {}
	for y in range(dungeon.height):
		if not rows[y] is Array or rows[y].size() != dungeon.width:
			return false
		for x in range(dungeon.width):
			var owner: Variant = rows[y][x]
			if not ProgressSnapshotCodec._is_integer(owner) or owner < 0 or owner >= zones.size():
				return false
			var cell := Vector2i(x, y)
			var kind := dungeon.get_terrain(x, y)
			var zone: Dictionary = zones[int(owner)]
			cell_counts[int(owner)] += 1
			if dungeon.terrain_style_at("floor", cell, true) != zone.floor_style_id:
				return false
			if kind == "wall" and dungeon.terrain_style_at("wall", cell, true) != zone.wall_style_id:
				return false
			if kind == "floor":
				floor_counts[int(owner)] += 1
				starts[int(owner)] = cell
	var spawn := dungeon.find_entity_position("player_spawn")
	if not dungeon.contains(spawn.x, spawn.y) or rows[spawn.y][spawn.x] != 0:
		return false
	for index in range(zones.size()):
		if not starts.has(index):
			return false
		var queue: Array[Vector2i] = [starts[index]]
		var visited := {starts[index]: true}
		var cursor := 0
		while cursor < queue.size():
			var cell := queue[cursor]
			cursor += 1
			for direction in DIRECTIONS:
				var neighbor := cell + direction
				if dungeon.contains(neighbor.x, neighbor.y) and not visited.has(neighbor) and rows[neighbor.y][neighbor.x] == index and dungeon.get_terrain(neighbor.x, neighbor.y) == "floor":
					visited[neighbor] = true
					queue.append(neighbor)
		if visited.size() != floor_counts[index]:
			return false
		cursor = 0
		while cursor < queue.size():
			var cell := queue[cursor]
			cursor += 1
			for direction in DIRECTIONS:
				var neighbor := cell + direction
				if dungeon.contains(neighbor.x, neighbor.y) and not visited.has(neighbor) and rows[neighbor.y][neighbor.x] == index:
					visited[neighbor] = true
					queue.append(neighbor)
		if visited.size() != cell_counts[index]:
			return false
	return true


static func zone_at(dungeon: DungeonMap, cell: Vector2i) -> Dictionary:
	if not dungeon.contains(cell.x, cell.y):
		return {}
	var raw: Variant = dungeon.metadata.get(METADATA_KEY)
	if raw is Dictionary:
		if not raw.get("rows") is Array or cell.y >= raw.rows.size() or not raw.rows[cell.y] is Array or cell.x >= raw.rows[cell.y].size() or not raw.get("zones") is Array:
			return {}
		var owner: Variant = raw.rows[cell.y][cell.x]
		if not ProgressSnapshotCodec._is_integer(owner) or owner < 0 or owner >= raw.zones.size() or not raw.zones[int(owner)] is Dictionary:
			return {}
		return raw.zones[int(owner)].duplicate(true)
	var passport: Variant = dungeon.metadata.get(AdventureOfferPassport.METADATA_KEY)
	if passport is Dictionary and passport.has_all(["theme_id", "floor_style_id", "wall_style_id"]):
		var zone := _material_pair(passport)
		zone["id"] = "zone_1"
		return zone
	return {}
