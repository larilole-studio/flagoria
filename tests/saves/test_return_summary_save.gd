extends "res://tests/helpers/test_helpers.gd"


func _test_return_summary_save() -> int:
	var record := {"owner": 2147483648, "away": {"holdings": {"castle/20,30": "castle"}}}
	var mill := {"name": "sawmill", "anchor": Vector2i(14, 29)}
	AwaySummary.record_damage(record, mill, 2)
	AwaySummary.record_damage(record, mill, 1)
	var before := WorldSave.new()
	before.client_progress = {"test-kingdom": record}
	var after := WorldSave.new()
	var encoded: Dictionary = JSON.parse_string(JSON.stringify(before.world_to_dict()))
	if not after.world_from_dict(encoded).is_empty():
		return 1
	var holdings := {"city/25,30": "city"}
	var report := AwaySummary.report_of(
		after.client_progress["test-kingdom"], holdings, Vector2i(6, 4)
	)
	var ok := (
		(
			report
			== {
				"collected": Vector2i(6, 4),
				"damage": [["sawmill", 3]],
				"lost": {"castle": 1},
				"gained": {"city": 1}
			}
		)
		and AwaySummary.report_of({}, holdings, Vector2i.ZERO).is_empty()
	)
	if not ok:
		printerr("FAIL return summary save: ", report)
	return 0 if ok else 1
