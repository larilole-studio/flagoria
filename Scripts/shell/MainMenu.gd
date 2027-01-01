extends PanelContainer

signal new_player_joined(port: int)
signal join_cancelled
signal join_retry_requested

enum Page {
	ROOT,
	MULTIPLAYER,
	SETTINGS,
	HUD,
	WORLDS,
	GAMEPLAY,
	MAP_SETTINGS,
	MATCH_MAP_SETTINGS,
	MATCH,
	CONNECTING,
	JOIN_FAILED,
	DISCONNECTED,
	GUIDE,
}

const AppearancePicker = preload("res://Scripts/shell/appearance_picker.gd")
const BuildVersion = preload("res://Scripts/shell/build_version.gd")
const MenuVolume = preload("res://Scripts/shell/menu_volume.gd")
const JoinHandshake = preload("res://Scripts/net/join_handshake.gd")
const MenuJoinFlow = preload("res://Scripts/shell/menu_join_flow.gd")
const MenuWorlds = preload("res://Scripts/shell/menu_worlds.gd")
const PlayerGuide = preload("res://Scripts/shell/player_guide.gd")
const PlayerProfile = preload("res://Scripts/shell/player_profile.gd")

const ADDRESS_HOLD_MS := 500
const ADDRESS_DRAG_LIMIT := 12.0

var letter_keyboard: NumberPad
var admin_panel: PanelContainer
var player_profile := PlayerProfile.new()
var _address_touch := -1
var _address_touch_at := Vector2.ZERO
var _address_touch_started := 0
var _page := Page.ROOT
var _guide: PlayerGuide
var _worlds := MenuWorlds.new(self)
var _join_appearance := AppearancePicker.new()
var _rejoining := false
var _resuming := false
var _rejoin_requires_password := false

@onready var join_name_entry: LineEdit = %JoinName
@onready var address_entry: LineEdit = %AddressEntry
@onready var password_entry: LineEdit = %JoinPassword
@onready var join_invite_code: LineEdit = %JoinInviteCode
@onready var join_status: Label = $MultiplayerPanel/VBoxContainer/JoinStatus
@onready var multiplayer_back: Button = $MultiplayerPanel/VBoxContainer/Actions/BackButton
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
@onready var show_coordinates: CheckButton = %SettingsRows/ShowCoordinates
@onready var hud_editor: Control = ux_layer.get_node("InGameMenu/HudLayoutEdit")
@onready var _game_settings := get_node("/root/GameSettings")


func _ready() -> void:
	$RootLayout/Controls/Version.text = "Build: " + BuildVersion.display()
	join_cancel.pressed.connect(_cancel_join)
	join_retry.pressed.connect(_on_join_retry_pressed)
	join_back.pressed.connect(_back_from_join_failure)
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
	show_coordinates.toggled.connect(_game_settings.set_show_coordinates)
	hud_editor.closed.connect(_on_hud_preview_closed)
	letter_keyboard = preload("res://Scripts/ui/number_pad.tscn").instantiate()
	letter_keyboard.name = "LetterKeyboard"
	add_child(letter_keyboard)
	if not OS.has_feature("android"):
		# The join address is typed on the in-game letter keyboard, not the OS one.
		letter_keyboard.attach_text(address_entry)
		letter_keyboard.attach_text(password_entry)
		letter_keyboard.attach_text(join_invite_code)
	address_entry.visibility_changed.connect(func() -> void: _address_touch = -1)
	%PasteButton.pressed.connect(_paste_address)
	visibility_changed.connect(letter_keyboard.close)
	admin_panel = preload("res://Scripts/ui/map_admin_panel.tscn").instantiate()
	admin_panel.visible = false
	admin_panel.closed.connect(_on_admin_closed)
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
		and (not ux_layer.visible or _page == Page.MATCH_MAP_SETTINGS)
		and navigate_back()
	):
		get_viewport().set_input_as_handled()

	# No "quit" action is mapped in project.godot. Without this guard the check
	# logs an InputMap error for every unhandled event.
	if InputMap.has_action("quit") and Input.is_action_just_pressed("quit"):
		get_tree().quit()


func bind_profile_editor(field: LineEdit, picker: AppearancePicker) -> void:
	var refresh := func() -> void:
		if field.text != player_profile.username:
			field.text = player_profile.username
		picker.apply_choice(player_profile.appearance)
	player_profile.changed.connect(refresh)
	field.text_changed.connect(player_profile.set_username)
	picker.choice_changed.connect(player_profile.set_appearance)
	refresh.call()


func join_appearance() -> Dictionary:
	return _join_appearance.choice() if _rejoining or _resuming else player_profile.appearance


func _on_join_button_pressed():
	multiplayer_panel.remember_custom_address()
	if (
		not join_invite_code.text.strip_edges().is_empty()
		and %JoinName.text.strip_edges().is_empty()
	):
		show_address_error("Enter the username the invite was issued for.")
		return
	MenuJoinFlow._on_join_button_pressed(self)


func _on_worlds_pressed() -> void:
	_worlds.open()


func _on_worlds_back_pressed() -> void:
	_worlds._on_worlds_back_pressed()
	_show_page(Page.ROOT)
	start_controls.get_node("WorldsButton").grab_focus()


func show_worlds() -> void:
	_show_page(Page.WORLDS)


func show_gameplay_settings() -> void:
	_show_page(Page.GAMEPLAY)


func enter_match() -> void:
	join_invite_code.clear()
	_resuming = false
	_show_page(Page.MATCH)
	ux_layer.show()
	var music = get_node("/root/MusicPlayer")
	music.play(music.GAME_TRACK)


func open_player_guide(page_id: StringName = &"") -> void:
	if _page != Page.ROOT:
		return
	_show_page(Page.GUIDE)
	_guide = PlayerGuide.new()
	add_child(_guide)
	_guide.closed.connect(_close_player_guide)
	if page_id != &"":
		_guide.open_page(page_id)


func _close_player_guide() -> void:
	_show_page(Page.ROOT)
	start_controls.get_node("PlayerGuideButton").grab_focus()


func _show_page(page: Page) -> void:
	if _page == Page.GUIDE and page != Page.GUIDE:
		_guide.queue_free()
		_guide = null
	_page = page
	theme_type_variation = &"StartMenu" if page == Page.ROOT else &""
	play_panel.visible = page == Page.ROOT
	multiplayer_panel.visible = page == Page.MULTIPLAYER
	settings_panel.visible = page == Page.SETTINGS
	join_overlay.visible = page in [Page.CONNECTING, Page.JOIN_FAILED, Page.DISCONNECTED]
	join_cancel.visible = page == Page.CONNECTING
	join_reason.visible = page == Page.JOIN_FAILED
	join_retry.visible = page in [Page.JOIN_FAILED, Page.DISCONNECTED]
	join_retry.text = "Rejoin" if page == Page.DISCONNECTED else "Retry"
	join_back.visible = join_retry.visible
	visible = (
		page in [Page.ROOT, Page.MULTIPLAYER, Page.SETTINGS, Page.HUD, Page.GUIDE]
		or join_overlay.visible
	)
	_worlds.show_pages(page == Page.WORLDS, page == Page.GAMEPLAY)
	if admin_panel != null:
		admin_panel.visible = page in [Page.MAP_SETTINGS, Page.MATCH_MAP_SETTINGS]


func open_settings_over_match() -> bool:
	if admin_panel == null or not admin_panel.is_inside_tree():
		return false
	var game := get_parent().get_parent()
	var draft := MapGen.draft_snapshot()
	if game.world_params != null:
		draft.day_night_cycle = DayNight.enabled
	admin_panel.load_from_params(draft)
	_show_page(Page.MATCH_MAP_SETTINGS)
	_focus_map_back()
	return true


func _on_settings_pressed() -> void:
	MenuVolume.refresh_controls(self)
	show_coordinates.set_pressed_no_signal(_game_settings.show_coordinates)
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
	if _page == Page.ROOT:
		multiplayer_panel.restore_custom_address()
	multiplayer_panel.refresh_servers()
	var rows := multiplayer_panel.get_node("VBoxContainer")
	for path in [
		"BuiltInServers",
		"SavedTitle",
		"SavedScroll",
		"JoinName",
		"Actions/PasteButton",
		"Actions/DeleteButton",
	]:
		rows.get_node(path).visible = not _rejoining
	address_entry.visible = not _rejoining
	multiplayer_panel.refresh_invite()
	password_entry.placeholder_text = ("Server password" if _rejoining else "Password (optional)")
	multiplayer_back.text = "Cancel" if _rejoining else "Back"
	_show_page(Page.MULTIPLAYER)
	multiplayer_back.grab_focus()


func _on_multiplayer_back_pressed() -> void:
	letter_keyboard.close()
	multiplayer_panel.remember_custom_address()
	password_entry.clear()
	_rejoining = false
	join_name_entry.text = player_profile.username
	_join_appearance.apply_choice(player_profile.appearance)
	join_invite_code.clear()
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
		Page.GUIDE:
			_guide.navigate_back()
		Page.MAP_SETTINGS, Page.MATCH_MAP_SETTINGS:
			var pad := admin_panel.get_node("NumberPad") as NumberPad
			if pad.is_visible_in_tree():
				pad.close()
			else:
				admin_panel._on_back_pressed()
		Page.GAMEPLAY:
			_worlds.back_from_gameplay()
		Page.WORLDS:
			_on_worlds_back_pressed()
		Page.CONNECTING:
			_cancel_join()
		Page.MULTIPLAYER, Page.DISCONNECTED:
			_on_multiplayer_back_pressed()
		Page.JOIN_FAILED:
			_back_from_join_failure()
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
	admin_panel.load_from_params(get_node("/root/MapGen").params)
	_show_page(Page.MAP_SETTINGS)
	_focus_map_back()


func _focus_map_back() -> void:
	admin_panel.get_node("Margin/VBox/ButtonsDefaults/Back").grab_focus()


func _store_admin_settings() -> MapGenParams:
	var applied: MapGenParams = admin_panel.applied_settings(MapGen.draft_snapshot())
	MapGen.store_draft(applied)
	return applied


func _on_admin_closed() -> void:
	var applied := _store_admin_settings()
	if _page == Page.MATCH_MAP_SETTINGS:
		DayNight.set_match_enabled(applied.day_night_cycle, get_parent().get_parent().world_params)
		_show_page(Page.MATCH)
		ux_layer.get_node("InGameMenu").return_from_map_settings()
	else:
		show_worlds()
		_worlds.focus_action("MapSettingsButton")


func show_join_connecting(address: String) -> void:
	letter_keyboard.close()
	join_status.hide()
	ux_layer.hide()
	join_message.text = ("Reconnecting to %s…" if _resuming else "Connecting to %s…") % address
	_show_page(Page.CONNECTING)
	join_cancel.grab_focus()


func show_join_failed(address: String, transport: String, timed_out: bool) -> void:
	var reason := (
		"Could not reach the server over %s. The connection timed out." % transport
		if timed_out
		else "Could not reach the server over %s." % transport
	)
	if not join_invite_code.text.strip_edges().is_empty():
		reason = "Check the server address, username, and invite code."
	if _resuming:
		show_address_error(reason)
		return
	join_message.text = "Could not join %s" % address
	join_reason.text = reason
	_show_page(Page.JOIN_FAILED)
	join_retry.grab_focus()


func rejoin_after_resume(details: Dictionary) -> void:
	_prefill_rejoin(details)
	_resuming = true
	_on_join_button_pressed()


func _prefill_rejoin(details: Dictionary) -> void:
	address_entry.text = details["address"]
	join_name_entry.text = details["username"]
	_join_appearance.apply_choice(details["appearance"])


func show_disconnected(details: Dictionary) -> void:
	_prefill_rejoin(details)
	_rejoin_requires_password = details["password_required"]
	join_message.text = "Disconnected from %s" % address_entry.text
	_show_page(Page.DISCONNECTED)
	join_retry.grab_focus()


func _on_join_retry_pressed() -> void:
	if _page != Page.DISCONNECTED:
		join_retry_requested.emit()
		return
	_rejoining = true
	if _rejoin_requires_password:
		show_address_error("Enter the password to rejoin %s." % address_entry.text)
	else:
		_on_join_button_pressed()


func _back_from_join_failure() -> void:
	if _page != Page.JOIN_FAILED or join_invite_code.text.is_empty():
		_on_multiplayer_back_pressed()
	else:
		show_multiplayer()


func _cancel_join() -> void:
	_resuming = false
	join_cancelled.emit()
	if _rejoining:
		_on_multiplayer_back_pressed()
	else:
		password_entry.clear()
		show_multiplayer()


func show_address_error(message: String) -> void:
	_resuming = false
	if message == JoinHandshake.INVITE_REQUIRED_MESSAGE:
		multiplayer_panel.require_invite_for_address()
	MenuJoinFlow.show_address_error(self, message)
