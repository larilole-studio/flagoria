class_name StudioSourceSave
extends RefCounted

const SOURCES := [
	"res://data/animations/hero_sword.tres",
	"res://data/mobs/mob_timing.tres",
	"res://data/projectiles/bomb.tres",
	"res://data/projectiles/spit.tres",
	"res://data/projectiles/tower_bolt.tres",
]


static func available() -> bool:
	return (
		OS.has_feature("editor")
		and OS.get_name() in ["Linux", "Windows", "macOS"]
		and FileAccess.file_exists(ProjectSettings.globalize_path("res://project.godot"))
	)


static func save(source: String, draft: Resource, original_digest: String) -> String:
	if not available() or source not in SOURCES:
		return "Checkout saves require a local desktop project."
	if original_digest.is_empty() or FileAccess.get_sha256(source) != original_digest:
		return "Source changed on disk. Reload the draft before saving."
	var current := ResourceLoader.load(source, "", ResourceLoader.CACHE_MODE_IGNORE)
	if current == null or draft == null or current.get_script() != draft.get_script():
		return "The draft type does not match the source."
	if current.get_class() != draft.get_class() or not _valid(draft):
		return "The draft has invalid timing values."
	var directory := source.get_base_dir()
	var temporary := directory.path_join(
		".studio-%d-%d.tres" % [OS.get_process_id(), Time.get_ticks_usec()]
	)
	var dependencies := _copy_resource_ids(source, temporary)
	var result := ResourceSaver.save(draft, temporary)
	if (
		result == OK
		and ResourceLoader.load(temporary, "", ResourceLoader.CACHE_MODE_IGNORE) == null
	):
		result = ERR_FILE_CORRUPT
	for dependency in dependencies:
		dependency.set_id_for_path(temporary, "")
	if result == OK and FileAccess.get_sha256(source) != original_digest:
		result = ERR_BUSY
	if result == OK:
		result = DirAccess.rename_absolute(temporary, source)
	if result != OK:
		DirAccess.remove_absolute(temporary)
		return "Could not save the source. Error %d." % result
	return ""


static func _copy_resource_ids(source: String, temporary: String) -> Array[Resource]:
	var resources: Array[Resource] = []
	for dependency in ResourceLoader.get_dependencies(source):
		var path := dependency.get_slice("::", 2) if dependency.contains("::") else dependency
		var resource := ResourceLoader.get_cached_ref(path)
		if resource != null:
			resource.set_id_for_path(temporary, resource.get_id_for_path(source))
			resources.append(resource)
	return resources


static func _valid(draft: Resource) -> bool:
	if draft is MobTiming:
		return _valid_mob(draft)
	if draft is AnimationLibrary:
		return _valid_sword(draft)
	if draft is BombTiming:
		return (
			draft.min_flight_seconds <= draft.max_flight_seconds
			and _positive(
				[
					draft.speed,
					draft.max_range,
					draft.min_flight_seconds,
					draft.max_flight_seconds,
					draft.arc_height,
					draft.fuse_seconds,
					draft.cooldown_seconds,
					draft.blast_seconds,
				]
			)
		)
	if draft is SpitTiming:
		return _positive([draft.speed, draft.flight_range, draft.impact_seconds])
	if draft is BoltTiming:
		return _positive([draft.speed, draft.max_flight_seconds, draft.impact_seconds])
	return false


static func _valid_mob(draft: MobTiming) -> bool:
	if not _positive([draft.contact_pause, draft.spitter_windup, draft.spitter_cooldown]):
		return false
	for state in ["attack", "walk", "idle", "hurt"]:
		var cadence: MobAnimationCadence = draft.animations.get(state)
		if (
			cadence == null
			or not _positive([cadence.fps])
			or cadence.row < 0
			or cadence.row > MobCatalog.SHEET_ROWS - 4
			or cadence.frames < 1
			or cadence.frames > MobCatalog.SHEET_COLS
		):
			return false
	return true


static func _valid_sword(library: AnimationLibrary) -> bool:
	for direction in ["Down", "Left", "Right", "Up"]:
		var animation := library.get_animation("attack" + direction)
		if animation == null or not _positive([animation.length]):
			return false
	return true


static func _positive(values: Array) -> bool:
	for value: float in values:
		if not is_finite(value) or value <= 0.0:
			return false
	return true
