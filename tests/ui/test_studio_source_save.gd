extends "res://tests/helpers/test_helpers.gd"


func _test_studio_source_save_rejects_bad_draft() -> int:
	print("-- test_studio_source_save_rejects_bad_draft")
	var path := MobCatalog.TIMING.resource_path
	var digest := FileAccess.get_sha256(path)
	var draft := MobCatalog.TIMING.duplicate() as MobTiming
	draft.contact_pause = -1.0
	var error := StudioSourceSave.save(path, draft, digest)
	if error != "The draft has invalid timing values." or FileAccess.get_sha256(path) != digest:
		printerr("FAIL studio_source_save_rejects_bad_draft: ", error)
		return 1
	var bomb_path := BombShot.TIMING.resource_path
	var bomb_digest := FileAccess.get_sha256(bomb_path)
	var bomb := BombShot.TIMING.duplicate() as BombTiming
	bomb.min_flight_seconds = 0.8
	bomb.max_flight_seconds = 0.4
	error = StudioSourceSave.save(bomb_path, bomb, bomb_digest)
	if (
		error != "The draft has invalid timing values."
		or FileAccess.get_sha256(bomb_path) != bomb_digest
	):
		printerr("FAIL studio_source_save_rejects_bad_draft (bomb): ", error)
		return 1
	print("PASS test_studio_source_save_rejects_bad_draft")
	return 0
