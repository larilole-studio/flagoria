extends "res://Scripts/shell/ingame_menu.gd"

enum DevPage { ADMIN = Page.COUNT, TUNING, STUDIO }

const AdminPanel := preload("res://dev_tools/admin_panel.tscn")
const TuningPanelScene := preload("res://dev_tools/tuning_panel.tscn")
const Studio := preload("res://dev_tools/asset_studio.tscn")
const StudioPhoneLayout := preload("res://dev_tools/studio_phone_layout.gd")

var resource_grants: AdminResourceGrants
var tuning_sync: TuningSync
var _studio: AssetStudio

@onready var admin_page: Control = AdminPanel.instantiate()
@onready var admin_button: Button = Button.new()
@onready var map_settings_button: Button = admin_page.get_node("MapSettings")
@onready var add_wood_button: Button = admin_page.get_node("AddWood")
@onready var max_resources_button: Button = admin_page.get_node("MaxResources")
@onready var tuning_button: Button = admin_page.get_node("Tuning")
@onready var studio_button: Button = admin_page.get_node("AssetStudio")
@onready var tuning_panel: TuningPanel = TuningPanelScene.instantiate()


func _ready() -> void:
	super()
	admin_button.name = "Admin"
	admin_button.text = "Admin"
	admin_button.hide()
	root_page.add_child(admin_button)
	root_page.move_child(admin_button, main_menu_button.get_index())
	root_page.get_parent().add_child(admin_page)
	add_child(tuning_panel)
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


func _show_page(page: int) -> void:
	super(page)
	if page == DevPage.ADMIN:
		panel.show()
	admin_page.visible = page == DevPage.ADMIN
	tuning_panel.visible = page == DevPage.TUNING
	if is_instance_valid(_studio):
		_studio.visible = page == DevPage.STUDIO


func _return_to_root(focus: Button) -> void:
	_refresh_admin_actions()
	super(focus)


func _open_settings() -> void:
	super()
	match_map_settings_button.hide()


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
		_show_page(DevPage.ADMIN)
		admin_page.get_node("Back").grab_focus()
	else:
		_return_to_root(resume_button)


func _open_tuning() -> void:
	if tuning_sync != null and tuning_sync.can_edit():
		_show_page(DevPage.TUNING)
		tuning_panel.open()


func close_tuning() -> bool:
	if _page != DevPage.TUNING:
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
	_show_page(DevPage.STUDIO)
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
		DevPage.ADMIN:
			_return_to_root(admin_button)
		DevPage.TUNING:
			close_tuning()
		DevPage.STUDIO:
			_close_studio()
		_:
			return super()
	return true
