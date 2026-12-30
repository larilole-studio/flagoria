extends RefCounted

signal changed

const PATH := "user://player_profile.cfg"
const SECTION := "profile"

var username := ""
var appearance := PlayerAppearance.fallback(1)
var _initialized := false


func _init() -> void:
	var config := ConfigFile.new()
	if config.load(PATH) != OK or not config.has_section(SECTION):
		return
	_initialized = true
	var saved_name: Variant = config.get_value(SECTION, "username", "")
	if saved_name is String:
		username = saved_name.left(24)
	var saved_appearance := PlayerAppearance.validated(config.get_value(SECTION, "appearance", {}))
	if not saved_appearance.is_empty():
		appearance = saved_appearance


func set_username(value: String) -> void:
	if username != value:
		username = value
		_save()


func set_appearance(value: Dictionary) -> void:
	if value != appearance:
		appearance = value
		_save()


func migrate_world_profile(saved_name: String, saved_appearance: Dictionary) -> void:
	if _initialized or (saved_name.is_empty() and saved_appearance == PlayerAppearance.fallback(1)):
		return
	username = saved_name
	appearance = saved_appearance
	_save()


func _save() -> void:
	_initialized = true
	var config := ConfigFile.new()
	config.set_value(SECTION, "username", username)
	config.set_value(SECTION, "appearance", appearance)
	var temporary := "%s.%d.tmp" % [PATH, OS.get_process_id()]
	if config.save(temporary) != OK or DirAccess.rename_absolute(temporary, PATH) != OK:
		push_error("Could not save the local player profile.")
	changed.emit()
