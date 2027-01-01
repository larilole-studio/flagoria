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

enum Page { CLOSED, ROOT, SETTINGS, PLAYERS, MAP_SETTINGS, GUIDE, COUNT }

const MenuVolume = preload("res://Scripts/shell/menu_volume.gd")
const PlayerGuide = preload("res://Scripts/shell/player_guide.gd")
const BuildVersion = preload("res://Scripts/shell/build_version.gd")

## The HUD menu button is an 18 px square (48 screen px at 1280x720): big
## enough to tap, small enough to keep the corner clear.

var _page := Page.CLOSED
var _guide: PlayerGuide

@onready var menu_button: Button = $MenuButton
@onready var panel: Control = $Pause
@onready var resume_button: Button = $Pause/Panel/Margin/VBox/Resume
@onready var save_button: Button = $Pause/Panel/Margin/VBox/Save
@onready var scoreboard: ScoreboardPanel = get_node_or_null("../ScoreboardPanel")
@onready var scores_button: Button = $Pause/Panel/Margin/VBox/Scores
@onready var players_button: Button = $Pause/Panel/Margin/VBox/Players
@onready var players_page: VBoxContainer = $Pause/Panel/Margin/Players
@onready var customize_hud_button: Button = $Pause/Panel/Margin/VBox/CustomizeHud
@onready var root_page: Control = $Pause/Panel/Margin/VBox
@onready var player_guide_button: Button = root_page.get_node("PlayerGuide")
@onready var settings_button: Button = root_page.get_node("Settings")
@onready var settings_page: Control = $Pause/Panel/Margin/Settings
@onready var match_map_settings_button: Button = settings_page.get_node("MapSettings")
@onready var main_menu_button: Button = root_page.get_node("MainMenu")
@onready var music_volume: HSlider = settings_page.get_node("MusicVolumeRow/MusicVolume")
@onready var music_value: Label = settings_page.get_node("MusicVolumeRow/MusicValue")
@onready var sfx_volume: HSlider = settings_page.get_node("SFXVolumeRow/SFXVolume")
@onready var sfx_value: Label = settings_page.get_node("SFXVolumeRow/SFXValue")
@onready var bomb_aim_slider: HSlider = settings_page.get_node("BombAimRow/Sensitivity")
@onready var bomb_aim_value: Label = settings_page.get_node("BombAimRow/Value")
@onready var show_coordinates: CheckButton = settings_page.get_node("ShowCoordinates")
@onready var status_label: Label = $Pause/Panel/Margin/VBox/Status
@onready var server_version_label: Label = root_page.get_node("ServerVersion")
@onready var hud_layout_edit: Control = $HudLayoutEdit
@onready var _game_settings := get_node("/root/GameSettings")
@onready var _sessions := get_node_or_null("/root/Flagoria/PlayerSessions")


func _ready() -> void:
	root_page.get_node("Version").text = "Build: " + BuildVersion.display()
	menu_button.icon = null
	menu_button.text = ""
	RoundHudStyle.apply_menu(menu_button)
	menu_button.pressed.connect(open)
	resume_button.pressed.connect(close)
	save_button.pressed.connect(save_world)
	scores_button.pressed.connect(_on_scores_pressed)
	players_button.pressed.connect(_open_players)
	players_page.closed.connect(_return_to_root.bind(players_button))
	if _sessions != null:
		_sessions.names_changed.connect(_refresh_player_access)
		_bind_player_invites.call_deferred()
	customize_hud_button.pressed.connect(_on_customize_hud_pressed)
	settings_button.pressed.connect(_open_settings)
	player_guide_button.pressed.connect(open_player_guide)
	settings_page.get_node("Back").pressed.connect(_return_to_root.bind(settings_button))
	match_map_settings_button.pressed.connect(_on_map_settings_pressed)
	main_menu_button.pressed.connect(_on_main_menu_pressed)
	MenuVolume.bind_controls(self)
	show_coordinates.toggled.connect(_game_settings.set_show_coordinates)
	bomb_aim_slider.min_value = _game_settings.BOMB_AIM_MIN
	bomb_aim_slider.max_value = _game_settings.BOMB_AIM_MAX
	bomb_aim_slider.step = _game_settings.BOMB_AIM_STEP
	bomb_aim_slider.value_changed.connect(
		func(value: float) -> void:
			_game_settings.set_bomb_aim_sensitivity(value)
			bomb_aim_value.text = MenuVolume.percent(_game_settings.bomb_aim_sensitivity)
	)


func set_server_version(version: String) -> void:
	server_version_label.text = "Server: " + version
	server_version_label.visible = not version.is_empty()


func is_open() -> bool:
	return _page != Page.CLOSED


func open() -> void:
	if scoreboard != null and scoreboard.is_open() and not scoreboard.is_pinned():
		scoreboard.close()
	save_button.visible = multiplayer.is_server()
	_return_to_root(resume_button)


func open_player_guide(page_id: StringName = &"") -> void:
	if _page == Page.ROOT:
		_open_guide(page_id)


func open_contextual_guide(page_id: StringName = &"") -> void:
	if _page == Page.CLOSED:
		_open_guide(page_id)


func _open_guide(page_id: StringName) -> void:
	var return_page := _page
	_show_page(Page.GUIDE)
	_guide = PlayerGuide.new()
	add_child(_guide)
	_guide.closed.connect(_close_player_guide.bind(return_page))
	if page_id != &"":
		_guide.open_page(page_id)


func _close_player_guide(return_page: Page) -> void:
	_show_page(return_page)
	if return_page == Page.ROOT:
		player_guide_button.grab_focus()


func _show_page(page: int) -> void:
	if _page == Page.GUIDE and page != Page.GUIDE:
		_guide.queue_free()
		_guide = null
	if _page == Page.PLAYERS and page != Page.PLAYERS:
		players_page.reset()
	_page = page
	panel.visible = page in [Page.ROOT, Page.SETTINGS, Page.PLAYERS]
	root_page.visible = page == Page.ROOT
	settings_page.visible = page == Page.SETTINGS
	players_page.visible = page == Page.PLAYERS
	menu_button.visible = page == Page.CLOSED


func _return_to_root(focus: Button) -> void:
	_show_page(Page.ROOT)
	_refresh_player_access()
	focus.grab_focus()


func _refresh_player_access() -> void:
	players_button.visible = (
		_sessions != null
		and multiplayer.has_multiplayer_peer()
		and _sessions.is_admin(multiplayer.get_unique_id())
	)
	if _page == Page.PLAYERS and not players_button.visible:
		_return_to_root(resume_button)


func _bind_player_invites() -> void:
	players_page.bind_invites(_sessions.get_node("PlayerInvites"))


func _open_players() -> void:
	_refresh_player_access()
	if players_button.visible:
		_show_page(Page.PLAYERS)
		players_page.open()


func _open_settings() -> void:
	MenuVolume.refresh_controls(self)
	show_coordinates.set_pressed_no_signal(_game_settings.show_coordinates)
	bomb_aim_slider.set_value_no_signal(_game_settings.bomb_aim_sensitivity)
	bomb_aim_value.text = MenuVolume.percent(bomb_aim_slider.value)
	match_map_settings_button.visible = multiplayer.is_server()
	_show_page(Page.SETTINGS)
	music_volume.grab_focus()


func return_from_map_settings() -> void:
	if _page == Page.MAP_SETTINGS:
		_open_settings()
		match_map_settings_button.grab_focus()


func navigate_back() -> bool:
	match _page:
		Page.GUIDE:
			_guide.navigate_back()
		Page.SETTINGS:
			_return_to_root(settings_button)
		Page.PLAYERS:
			if not players_page.close_keyboard():
				_return_to_root(players_button)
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
	var result := {"path": "", "error": "the world has not loaded yet"}
	if owner != null and owner.world_params != null:
		if owner.save_name.is_empty():
			owner.save_name = unused_save_name(auto_save_name(Time.get_datetime_dict_from_system()))
		result = owner.save_world(owner.save_name)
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
