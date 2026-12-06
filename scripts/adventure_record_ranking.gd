class_name AdventureRecordRanking
extends RefCounted

const CRITERIA := ["completed_count", "completed_area", "monsters_defeated"]


static func compare(left: Dictionary, right: Dictionary) -> int:
	for criterion in CRITERIA:
		var a := int(left.get(criterion, 0))
		var b := int(right.get(criterion, 0))
		if a != b:
			return -1 if a > b else 1
	return 0


static func category(records: Array[Dictionary], difficulty_id: String) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for record in records:
		if record.get("difficulty_id") == difficulty_id:
			rows.append(record.duplicate())
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var order := compare(a, b)
		return order < 0 if order != 0 else str(a.expedition_id) < str(b.expedition_id))
	var place := 0
	for index in range(rows.size()):
		if index == 0 or compare(rows[index - 1], rows[index]) != 0:
			place = index + 1
		rows[index]["place"] = place if not difficulty_id.is_empty() else 0
	return rows
