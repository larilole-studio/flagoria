extends PanelContainer

signal new_player_added
signal new_player_joined(port: int)
signal join_cancelled
signal join_retry_requested

enum Page {
	ROOT,
	MULTIPLAYER,
	SETTINGS,
	HUD,
	WORLDS,
	SELF_HOST,
	HOSTING,
	GAMEPLAY,
	MAP_SETTINGS,
	MATCH_MAP_SETTINGS,
	MATCH,
	CONNECTING,
	JOIN_FAILED,
}

const AppearancePicker = preload("res://Scripts/shell/appearance_picker.gd")
const MenuVolume = preload("res://Scripts/shell/menu_volume.gd")
const MenuJoinFlow = preload("res://Scripts/shell/menu_join_flow.gd")
const MenuWorlds = preload("res://Scripts/shell/menu_worlds.gd")
const PlayerProfile = preload("res://Scripts/shell/player_profile.gd")

const ADDRESS_HOLD_MS := 500
const ADDRESS_DRAG_LIMIT := 12.0

var letter_keyboard: NumberPad
var admin_panel: PanelContainer
var host_endpoints := ""
var player_profile := PlayerProfile.new()
var _address_touch := -1
var _address_touch_at := Vector2.ZERO
var _address_touch_started := 0
var _page := Page.ROOT
var _map_settings_from := Page.WORLDS
var _worlds := MenuWorlds.new(self)
var _join_appearance := AppearancePicker.new(2)

@onready var join_name_entry: LineEdit = %JoinName
@onready var address_entry: LineEdit = %AddressEntry
@onready var password_entry: LineEdit = %JoinPassword
@onready var join_status: Label = $MultiplayerPanel/VBoxContainer/JoinStatus
@onready var ux_layer = $/root/Flagoria/CanvasLayer1
@onready var play_panel: Control = $RootLayout
@onready var start_controls: Control = $RootLayout/Controls
@onready var island: TextureRect = $RootLayout/Island
@onready var multiplayer_panel: MarginContainer = $MultiplayerPanel
@onready var join_overlay: MarginContainer = $JoinOverlay
@onready var join_message: Label = $JoinOverlay/Rows/Status
@onready var join_reason: Label = $JoinOverlay/Rows/Reason
@onready var join_cancel: Button = $JoinOverlay/Rows/Actions/Cancel
@onready var join_retry: Button = $JoinOverlay/Rows/Actions/Retry
@onready var join_back: Button = $JoinOverlay/Rows/Actions/Back
@onready var settings_panel: MarginContainer = $SettingsPanel
@onready var music_volume: HSlider = %SettingsRows/MusicVolumeRow/MusicVolume
@onready var sfx_volume: HSlider = %SettingsRows/SFXVolumeRow/SFXVolume
@onready var music_value: Label = %SettingsRows/MusicVolumeRow/MusicValue
@onready var sfx_value: Label = %SettingsRows/SFXVolumeRow/SFXValue
@onready var hud_editor: Control = ux_layer.get_node("InGameMenu/HudLayoutEdit")


func _ready() -> void:
	join_cancel.pressed.connect(_cancel_join)
	join_retry.pressed.connect(join_retry_requested.emit)
	join_back.pressed.connect(_on_multiplayer_back_pressed)
	play_panel.resized.connect(_fit_start_screen)
	_fit_start_screen()
	var join_rows := multiplayer_panel.get_node("VBoxContainer")
	join_rows.add_child(_join_appearance)
	_join_appearance.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	join_rows.move_child(_join_appearance, join_name_entry.get_index() + 1)
	bind_profile_editor(join_name_entry, _join_appearance)
	var music = get_node("/root/MusicPlayer")
	music.play(music.MENU_TRACK)
	MenuVolume.bind_controls(self)
	hud_editor.closed.connect(_on_hud_preview_closed)
	letter_keyboard = preload("res://Scripts/ui/number_pad.tscn").instantiate()
	letter_keyboard.name = "LetterKeyboard"
	add_child(letter_keyboard)
	if not OS.has_feature("android"):
		# The join address is typed on the in-game letter keyboard, not the OS one.
		letter_keyboard.attach_text(address_entry)
		letter_keyboard.attach_text(password_entry)
	address_entry.visibility_changed.connect(func() -> void: _address_touch = -1)
	%PasteButton.pressed.connect(_paste_address)
	visibility_changed.connect(letter_keyboard.close)
	admin_panel = preload("res://Scripts/ui/map_admin_panel.tscn").instantiate()
	admin_panel.visible = false
	admin_panel.closed.connect(_on_admin_closed)
	admin_panel.start_host_requested.connect(_on_admin_host_requested)
	# Defer so we are not adding children while the parent CanvasLayer is still setting up.
	get_parent().call_deferred("add_child", admin_panel)
	start_controls.get_node("WorldsButton").grab_focus()


func _fit_start_screen() -> void:
	var image_size := island.texture.get_size()
	var crop_scale := maxf(play_panel.size.x / image_size.x, play_panel.size.y / image_size.y)
	island.size = (image_size * crop_scale).ceil()
	# Keep the castle in the crop on tall displays.
	island.position = ((play_panel.size - island.size) * Vector2(0.70, 0.5)).round()

	var portrait := play_panel.size.y > play_panel.size.x
	var controls_scale := 1.7 if portrait else 1.0
	start_controls.scale = Vector2.ONE * controls_scale
	start_controls.size = play_panel.size / controls_scale


static func percent(v: float) -> String:
	return MenuVolume.percent(v)


func _unhandled_input(event: InputEvent) -> void:
	if (
		event.is_action_pressed("ui_cancel")
		and (not ux_layer.visible or _page in [Page.HOSTING, Page.MATCH_MAP_SETTINGS])
		and navigate_back()
	):
		get_viewport().set_input_as_handled()

	# No "quit" action is mapped in project.godot. Without this guard the check
	# logs an InputMap error for every unhandled event.
	if InputMap.has_action("quit") and Input.is_action_just_pressed("quit"):
		get_tree().quit()


func is_self_host() -> bool:
	return (
		_page == Page.SELF_HOST
		or (_page == Page.MAP_SETTINGS and _map_settings_from == Page.SELF_HOST)
	)


func bind_profile_editor(field: LineEdit, picker: AppearancePicker) -> void:
	var refresh := func() -> void:
		if field.text != player_profile.username:
			field.text = player_profile.username
		picker.apply_choice(player_profile.appearance)
	player_profile.changed.connect(refresh)
	field.text_changed.connect(player_profile.set_username)
	picker.choice_changed.connect(player_profile.set_appearance)
	refresh.call()


func _on_new_world_pressed() -> void:
	MenuJoinFlow._on_new_world_pressed(self)


func _on_host_button_pressed():
	MenuJoinFlow._on_host_button_pressed(self)


func _begin_host() -> void:
	MenuJoinFlow._begin_host(self)


func _on_join_button_pressed():
	MenuJoinFlow._on_join_button_pressed(self)


func _on_worlds_pressed(opener: NodePath = ^"WorldsButton") -> void:
	_worlds.open(opener == ^"SelfHostButton")


func _on_worlds_back_pressed() -> void:
	var button := "SelfHostButton" if is_self_host() else "WorldsButton"
	_worlds._on_worlds_back_pressed()
	_show_page(Page.ROOT)
	start_controls.get_node(button).grab_focus()


func show_worlds(self_host := false) -> void:
	_show_page(Page.SELF_HOST if self_host else Page.WORLDS)


func show_hosting(port: int) -> void:
	var endpoints := PackedStringArray()
	for address in IP.get_local_addresses():
		if (
			address.is_valid_ip_address()
			and not address.contains(":")
			and not address.begins_with("127.")
		):
			endpoints.append("%s:%d" % [address, port])
	if endpoints.is_empty():
		endpoints.append("127.0.0.1:%d" % port)
	endpoints.sort()
	host_endpoints = ", ".join(endpoints)
	_show_page(Page.HOSTING)
	_worlds.show_hosting(host_endpoints)


func show_gameplay_settings() -> void:
	_show_page(Page.GAMEPLAY)


func enter_match() -> void:
	_show_page(Page.MATCH)
	ux_layer.show()
	var music = get_node("/root/MusicPlayer")
	music.play(music.GAME_TRACK)


func stop_hosting() -> void:
	get_parent().get_parent().leave_to_main_menu()


func _show_page(page: Page) -> void:
	_page = page
	theme_type_variation = &"StartMenu" if page == Page.ROOT else &""
	play_panel.visible = page == Page.ROOT
	multiplayer_panel.visible = page == Page.MULTIPLAYER
	settings_panel.visible = page == Page.SETTINGS
	join_overlay.visible = page in [Page.CONNECTING, Page.JOIN_FAILED]
	join_cancel.visible = page == Page.CONNECTING
	join_reason.visible = page == Page.JOIN_FAILED
	join_retry.visible = page == Page.JOIN_FAILED
	join_back.visible = page == Page.JOIN_FAILED
	visible = page in [Page.ROOT, Page.MULTIPLAYER, Page.SETTINGS, Page.HUD] or join_overlay.visible
	_worlds.show_pages(
		page in [Page.WORLDS, Page.SELF_HOST, Page.HOSTING],
		page == Page.GAMEPLAY,
		page in [Page.SELF_HOST, Page.HOSTING]
	)
	if admin_panel != null:
		admin_panel.visible = page in [Page.MAP_SETTINGS, Page.MATCH_MAP_SETTINGS]


func open_settings_over_match() -> bool:
	## Host, during a match: show the same Map Settings panel with Host disabled.
	if admin_panel == null or not admin_panel.is_inside_tree():
		return false
	var game := get_parent().get_parent()
	var draft := MapGen.draft_snapshot()
	if game.world_params != null:
		draft.day_night_cycle = DayNight.enabled
	admin_panel.load_from_params(draft)
	var start := admin_panel.get_node("Margin/VBox/Buttons2/Start") as Button
	start.show()
	start.disabled = true
	_show_page(Page.MATCH_MAP_SETTINGS)
	_focus_map_back()
	return true


func _on_settings_pressed() -> void:
	MenuVolume.refresh_controls(self)
	_show_page(Page.SETTINGS)
	music_volume.grab_focus()


func _on_settings_back_pressed() -> void:
	_show_page(Page.ROOT)
	start_controls.get_node("SettingsButton").grab_focus()


func _on_customize_hud_pressed() -> void:
	_show_page(Page.HUD)
	ux_layer.layer = get_parent().layer + 1
	hud_editor.open(true)
	ux_layer.show()


func _on_hud_preview_closed() -> void:
	if _page != Page.HUD:
		return
	ux_layer.hide()
	ux_layer.layer = get_parent().layer
	_show_page(Page.SETTINGS)
	%SettingsRows.get_node("CustomizeHud").grab_focus()


func _input(event: InputEvent) -> void:
	if not address_entry.is_visible_in_tree():
		return
	if event is InputEventScreenTouch:
		if (
			event.pressed
			and _address_touch == -1
			and address_entry.get_global_rect().has_point(event.position)
		):
			_address_touch = event.index
			_address_touch_at = event.position
			_address_touch_started = Time.get_ticks_msec()
		elif not event.pressed and event.index == _address_touch:
			_address_touch = -1
			if (
				not event.canceled
				and Time.get_ticks_msec() - _address_touch_started >= ADDRESS_HOLD_MS
			):
				address_entry.grab_focus()
				var edit_menu := address_entry.get_menu()
				edit_menu.position = Vector2i(address_entry.get_screen_position())
				edit_menu.reset_size()
				edit_menu.popup.call_deferred()
	elif event is InputEventScreenDrag and event.index == _address_touch:
		if event.position.distance_to(_address_touch_at) > ADDRESS_DRAG_LIMIT:
			_address_touch = -1


func _paste_address() -> void:
	var address := DisplayServer.clipboard_get().strip_edges()
	if address.is_empty():
		return
	address_entry.text = address
	address_entry.caret_column = address.length()
	address_entry.text_changed.emit(address)
	join_status.hide()


func show_multiplayer() -> void:
	join_status.hide()
	multiplayer_panel.refresh_servers()
	_show_page(Page.MULTIPLAYER)
	multiplayer_panel.get_node("VBoxContainer/Actions/BackButton").grab_focus()


func _on_multiplayer_back_pressed() -> void:
	letter_keyboard.close()
	password_entry.clear()
	_show_page(Page.ROOT)
	start_controls.get_node("MultiplayerButton").grab_focus()


func navigate_back() -> bool:
	if _page == Page.HUD:
		hud_editor.close_editor()
		return true
	if letter_keyboard.is_visible_in_tree():
		letter_keyboard.close()
		return true
	match _page:
		Page.MAP_SETTINGS, Page.MATCH_MAP_SETTINGS:
			var pad := admin_panel.get_node("NumberPad") as NumberPad
			if pad.is_visible_in_tree():
				pad.close()
			else:
				admin_panel._on_back_pressed()
		Page.GAMEPLAY:
			_worlds.back_from_gameplay()
		Page.WORLDS, Page.SELF_HOST:
			_on_worlds_back_pressed()
		Page.HOSTING:
			stop_hosting()
		Page.CONNECTING:
			_cancel_join()
		Page.MULTIPLAYER, Page.JOIN_FAILED:
			_on_multiplayer_back_pressed()
		Page.SETTINGS:
			_on_settings_back_pressed()
		_:
			if not ux_layer.visible:
				return false
			return ux_layer.get_node("InGameMenu").navigate_back()
	return true


func _on_map_settings_pressed() -> void:
	letter_keyboard.close()
	# The panel is deferred-added while its CanvasLayer is setting up.
	if not admin_panel.is_inside_tree():
		await admin_panel.ready
	_map_settings_from = _page
	admin_panel.load_from_params(get_node("/root/MapGen").params)
	admin_panel.get_node("Margin/VBox/Buttons2/Start").visible = is_self_host()
	_show_page(Page.MAP_SETTINGS)
	_focus_map_back()


func _focus_map_back() -> void:
	admin_panel.get_node("Margin/VBox/ButtonsDefaults/Back").grab_focus()


func _on_admin_host_requested() -> void:
	_store_admin_settings()
	if is_self_host():
		show_worlds(true)
		_on_new_world_pressed()
	else:
		_on_host_button_pressed()


func _store_admin_settings() -> MapGenParams:
	var applied: MapGenParams = admin_panel.applied_settings(MapGen.draft_snapshot())
	MapGen.store_draft(applied)
	return applied


func _on_admin_closed() -> void:
	var applied := _store_admin_settings()
	admin_panel.get_node("Margin/VBox/Buttons2/Start").disabled = false
	if _page == Page.MATCH_MAP_SETTINGS:
		DayNight.set_match_enabled(applied.day_night_cycle, get_parent().get_parent().world_params)
		_show_page(Page.MATCH)
		ux_layer.get_node("InGameMenu").return_from_map_settings()
	else:
		show_worlds(_map_settings_from == Page.SELF_HOST)
		_worlds.focus_action("MapSettingsButton")


func show_host_failed(message: String) -> void:
	if _page == Page.MAP_SETTINGS:
		show_worlds(_map_settings_from == Page.SELF_HOST)
	_worlds.show_status(message)


func show_join_connecting(address: String) -> void:
	letter_keyboard.close()
	join_status.hide()
	ux_layer.hide()
	join_message.text = "Connecting to %s…" % address
	_show_page(Page.CONNECTING)
	join_cancel.grab_focus()


func show_join_failed(address: String, transport: String, timed_out: bool) -> void:
	join_message.text = "Could not join %s" % address
	join_reason.text = (
		"Could not reach the server over %s. The connection timed out." % transport
		if timed_out
		else "Could not reach the server over %s." % transport
	)
	_show_page(Page.JOIN_FAILED)
	join_retry.grab_focus()


func _cancel_join() -> void:
	join_cancelled.emit()
	password_entry.clear()
	show_multiplayer()


func show_password_rejected() -> void:
	password_entry.clear()
	show_address_error("Wrong password. Try again.")


func show_address_error(message: String) -> void:
	MenuJoinFlow.show_address_error(self, message)
