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
	print("PASS test_studio_source_save_rejects_bad_draft")
	return 0
