extends Control
## In-game menu: a three-bar menu button in the HUD corner (or Esc on
## desktop) opens a small panel over the game. The game keeps running
## underneath; nothing is paused, locally or for other players.
##
## Resume closes the panel. Save writes the current world into its own save
## (docs/world-saves.md). A new match is named after the date and time; later
## saves of that match replace that file. The line under the buttons stays
## one line high, and the panel stays open. Main menu leaves the match:
## Flagoria closes the network session and reloads the main scene.

enum Page { CLOSED, ROOT, SETTINGS, ADMIN, TUNING, MAP_SETTINGS, STUDIO }

const MenuVolume = preload("res://Scripts/shell/menu_volume.gd")
const Studio := preload("res://Scripts/ui/asset_studio.tscn")
const StudioPhoneLayout := preload("res://Scripts/ui/studio_phone_layout.gd")

## The HUD menu button is an 18 px square (48 screen px at 1280x720): big
## enough to tap, small enough to keep the corner clear.

@export var resource_grants: AdminResourceGrants
@export var tuning_sync: TuningSync

var _page := Page.CLOSED
var _studio: AssetStudio

@onready var menu_button: Button = $MenuButton
@onready var panel: Control = $Pause
@onready var resume_button: Button = $Pause/Panel/Margin/VBox/Resume
@onready var save_button: Button = $Pause/Panel/Margin/VBox/Save
@onready var scoreboard: ScoreboardPanel = get_node_or_null("../ScoreboardPanel")
@onready var scores_button: Button = $Pause/Panel/Margin/VBox/Scores
@onready var customize_hud_button: Button = $Pause/Panel/Margin/VBox/CustomizeHud
@onready var root_page: Control = $Pause/Panel/Margin/VBox
@onready var settings_button: Button = root_page.get_node("Settings")
@onready var admin_button: Button = root_page.get_node("Admin")
@onready var settings_page: Control = $Pause/Panel/Margin/Settings
@onready var admin_page: Control = $Pause/Panel/Margin/Admin
@onready var map_settings_button: Button = admin_page.get_node("MapSettings")
@onready var add_wood_button: Button = admin_page.get_node("AddWood")
@onready var max_resources_button: Button = admin_page.get_node("MaxResources")
@onready var tuning_button: Button = admin_page.get_node("Tuning")
@onready var studio_button: Button = admin_page.get_node("AssetStudio")
@onready var tuning_panel: TuningPanel = $TuningPanel
@onready var main_menu_button: Button = root_page.get_node("MainMenu")
@onready var music_volume: HSlider = settings_page.get_node("MusicVolumeRow/MusicVolume")
@onready var music_value: Label = settings_page.get_node("MusicVolumeRow/MusicValue")
@onready var sfx_volume: HSlider = settings_page.get_node("SFXVolumeRow/SFXVolume")
@onready var sfx_value: Label = settings_page.get_node("SFXVolumeRow/SFXValue")
@onready var status_label: Label = $Pause/Panel/Margin/VBox/Status
@onready var hud_layout_edit: Control = $HudLayoutEdit


func _ready() -> void:
	menu_button.icon = null
	menu_button.text = ""
	RoundHudStyle.apply_menu(menu_button)
	menu_button.pressed.connect(open)
	resume_button.pressed.connect(close)
	save_button.pressed.connect(save_world)
	scores_button.pressed.connect(_on_scores_pressed)
	customize_hud_button.pressed.connect(_on_customize_hud_pressed)
	settings_button.pressed.connect(_open_settings)
	settings_page.get_node("Back").pressed.connect(_return_to_root.bind(settings_button))
	admin_button.pressed.connect(_open_admin)
	admin_page.get_node("Back").pressed.connect(_return_to_root.bind(admin_button))
	map_settings_button.pressed.connect(_on_map_settings_pressed)
	add_wood_button.icon = RoundHudStyle.texture("log")
	add_wood_button.texture_filter = RoundHudStyle.FILTER
	if resource_grants != null:
		add_wood_button.pressed.connect(resource_grants.grant.bind(false))
		max_resources_button.pressed.connect(resource_grants.grant.bind(true))
	tuning_panel.tuning_sync = tuning_sync
	tuning_button.pressed.connect(_open_tuning)
	studio_button.pressed.connect(_open_studio)
	tuning_panel.close_requested.connect(close_tuning)
	main_menu_button.pressed.connect(_on_main_menu_pressed)
	MenuVolume.bind_controls(self)


func is_open() -> bool:
	return _page != Page.CLOSED


func open() -> void:
	if scoreboard != null and scoreboard.is_open():
		scoreboard.close()
	_return_to_root(resume_button)


func _show_page(page: Page) -> void:
	_page = page
	panel.visible = page in [Page.ROOT, Page.SETTINGS, Page.ADMIN]
	root_page.visible = page == Page.ROOT
	settings_page.visible = page == Page.SETTINGS
	admin_page.visible = page == Page.ADMIN
	tuning_panel.visible = page == Page.TUNING
	if is_instance_valid(_studio):
		_studio.visible = page == Page.STUDIO
	menu_button.visible = page == Page.CLOSED


func _return_to_root(focus: Button) -> void:
	_refresh_admin_actions()
	_show_page(Page.ROOT)
	focus.grab_focus()


func _open_settings() -> void:
	MenuVolume.refresh_controls(self)
	_show_page(Page.SETTINGS)
	music_volume.grab_focus()


func _refresh_admin_actions() -> void:
	var can_grant := resource_grants != null and resource_grants.can_grant()
	add_wood_button.visible = can_grant
	max_resources_button.visible = can_grant
	tuning_button.visible = tuning_sync != null and tuning_sync.can_edit()
	map_settings_button.visible = multiplayer.is_server()
	admin_button.visible = can_grant or tuning_button.visible or map_settings_button.visible
	studio_button.visible = admin_button.visible


func _open_admin() -> void:
	_refresh_admin_actions()
	if admin_button.visible:
		_show_page(Page.ADMIN)
		admin_page.get_node("Back").grab_focus()
	else:
		_return_to_root(resume_button)


func _open_tuning() -> void:
	if tuning_sync != null and tuning_sync.can_edit():
		_show_page(Page.TUNING)
		tuning_panel.open()


func close_tuning() -> bool:
	if _page != Page.TUNING:
		return false
	_open_admin()
	if tuning_button.is_visible_in_tree():
		tuning_button.grab_focus()
	return true


func _open_studio() -> void:
	_refresh_admin_actions()
	if not studio_button.is_visible_in_tree():
		return
	if not is_instance_valid(_studio):
		_studio = Studio.instantiate()
		add_child(_studio)
		_studio.add_child(StudioPhoneLayout.new())
		_studio.close_requested.connect(_close_studio)
	_show_page(Page.STUDIO)
	if _studio.get_viewport_rect().size.aspect() >= 1.0:
		_studio.focus_filter()


func _close_studio() -> void:
	_open_admin()
	if studio_button.is_visible_in_tree():
		studio_button.grab_focus()


func return_from_map_settings() -> void:
	if _page == Page.MAP_SETTINGS:
		_open_admin()
		if map_settings_button.is_visible_in_tree():
			map_settings_button.grab_focus()


func navigate_back() -> bool:
	match _page:
		Page.SETTINGS:
			_return_to_root(settings_button)
		Page.ADMIN:
			_return_to_root(admin_button)
		Page.TUNING:
			close_tuning()
		Page.STUDIO:
			_close_studio()
		Page.ROOT:
			close()
		_:
			return false
	return true


func _on_scores_pressed() -> void:
	close()
	if scoreboard != null:
		scoreboard.open()


func _on_map_settings_pressed() -> void:
	var menu := get_node_or_null("/root/Flagoria/CanvasLayer2/MainMenu")
	if menu != null and menu.open_settings_over_match():
		_show_page(Page.MAP_SETTINGS)


func close() -> void:
	_show_page(Page.CLOSED)
	status_label.text = ""


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event.is_action_pressed("ui_cancel"):
		return
	if hud_layout_edit.visible:
		hud_layout_edit.close_editor()
	elif _page == Page.MAP_SETTINGS:
		return
	elif not navigate_back():
		open()
	get_viewport().set_input_as_handled()


func save_world() -> Dictionary:
	## Saves the world being played: its generation inputs as this peer
	## received or chose them (Flagoria.world_params), this peer's tree and
	## bush cuts (world.object_changes), plank bridges (world.tile_edits,
	## #226), placed structures and walls (world.structures, #42), and this
	## peer's player state (world.player, #197) and the day/night clock
	## (world.clock_elapsed, #558). {"path", "error"}.
	var params: MapGenParams = owner.world_params if owner else null
	var result := {"path": "", "error": "the world has not loaded yet"}
	if params != null:
		var save_name := str(owner.save_name) if owner != null and owner.save_name != "" else ""
		if save_name == "":
			save_name = unused_save_name(auto_save_name(Time.get_datetime_dict_from_system()))
			if owner != null:
				owner.save_name = save_name
		var world := WorldSave.new(params)
		world.tuning_overrides = Tuning.overrides_for_save()
		var world_map := owner.get_node_or_null("World/worldMap")
		if world_map:
			world.object_changes = world_map.object_changes()
			world.tile_edits = BridgeBuilder.to_changes(world_map.bridges_for_sync())
			world.structures = StructureSaves.to_changes(world_map)
			SoldierSaves.capture_world(world, owner)
		world.player = PlayerSave.capture(owner)
		owner.get_node("PlayerSessions").capture_save(world)
		var clock := get_node_or_null("/root/DayNight")
		if clock != null:
			world.clock_elapsed = float(clock.elapsed)
			params.day_night_cycle = bool(clock.enabled)
		result = get_node("/root/MapGen").save_world(world, save_name)
	if result["error"] == "":
		status_label.text = saved_text(result["path"].get_file().get_basename())
	else:
		status_label.text = "Not saved: %s" % result["error"]
	return result


static func saved_text(save_name: String) -> String:
	## "Saved: 10-27 22:15" for "2026-10-27 22-15-03" (" 2" and the like
	## dropped): one line in the panel at the theme's label size.
	return "Saved: %s %s" % [save_name.substr(5, 5), save_name.substr(11, 5).replace("-", ":")]


static func auto_save_name(now: Dictionary) -> String:
	## "2026-10-27 22-15-03" for a Time datetime dict. Sorts by time, and
	## has no characters that validate_filename would change.
	return (
		"%04d-%02d-%02d %02d-%02d-%02d"
		% [now["year"], now["month"], now["day"], now["hour"], now["minute"], now["second"]]
	)


static func unused_save_name(base: String) -> String:
	## base, or "base 2", "base 3"... so a second save in the same second
	## never replaces the first.
	var save_name := base
	var n := 2
	while FileAccess.file_exists(MapSave.path_for(save_name)):
		save_name = "%s %d" % [base, n]
		n += 1
	return save_name


func _on_customize_hud_pressed() -> void:
	if hud_layout_edit != null and hud_layout_edit.has_method("open"):
		await hud_layout_edit.open()


func _on_main_menu_pressed() -> void:
	get_node("/root/Flagoria").leave_to_main_menu()
