extends RefCounted
## Builds the Worlds picker and handles saved-world actions.

const WorldsSaveList = preload("res://Scripts/shell/worlds_save_list.gd")
const WorldSavePreview = preload("res://Scripts/ui/world_save_preview.gd")

const GameplayPanel = preload("res://Scripts/shell/worlds_gameplay_settings.tscn")
const MenuGameplaySettings = preload("res://Scripts/shell/menu_gameplay_settings.gd")

var menu: PanelContainer


func _init(main_menu: PanelContainer) -> void:
	menu = main_menu


func _on_worlds_pressed(self_host := false) -> void:
	var panel := _worlds_panel()
	menu.show_worlds(self_host)
	focus_action("NewWorld" if self_host else "HostButton")
	show_status("")
	_refresh_worlds()
	var scroll := panel.get_node_or_null("Margin/VBox/Body/ListInset/Scroll") as ScrollContainer
	if scroll:
		scroll.scroll_vertical = 0


func show_pages(worlds: bool, gameplay: bool, self_host: bool) -> void:
	var panel := menu.get_parent().get_node_or_null("WorldsPanel") as PanelContainer
	if panel == null:
		if not worlds and not gameplay:
			return
		panel = _worlds_panel()
	var box := panel.get_node("Margin/VBox")
	box.visible = worlds
	var actions := box.get_node("Body/Actions")
	box.get_node("Header/Title").text = "Self-Host" if self_host else "Worlds"
	actions.get_node("Load").text = "Host saved world" if self_host else "Load"
	actions.get_node("NewWorld").text = "Host new world" if self_host else "New world"
	for action in ["Delete", "Rename", "HostButton", "GameplaySettingsButton"]:
		actions.get_node(action).visible = not self_host
	panel.get_node("Margin/Hosting").hide()
	panel.get_node("Margin/GameplaySettings").visible = gameplay
	panel.visible = worlds or gameplay


func show_hosting(endpoints: String) -> void:
	var panel := _worlds_panel()
	panel.get_node("Margin/VBox").hide()
	var hosting := panel.get_node("Margin/Hosting")
	hosting.get_node("Endpoints").text = endpoints
	hosting.show()
	hosting.get_node("Actions/Continue").grab_focus()


func focus_action(action: String) -> void:
	_worlds_panel().get_node("Margin/VBox/Body/Actions/" + action).grab_focus()


func _open_gameplay() -> void:
	menu.letter_keyboard.close()
	menu.show_gameplay_settings()
	_worlds_panel().get_node("Margin/GameplaySettings/Back").grab_focus()


func back_from_gameplay() -> void:
	menu.show_worlds()
	focus_action("GameplaySettingsButton")


func host_name_entry() -> LineEdit:
	return _worlds_panel().get_node("Margin/VBox/Header/HostName") as LineEdit


func host_appearance() -> Dictionary:
	return _worlds_panel().get_node("Margin/VBox/Header/AppearancePicker").choice()


func _worlds_list() -> ItemList:
	return _worlds_panel().get_node("Margin/VBox/Body/ListInset/Scroll/List") as ItemList


func _worlds_panel() -> PanelContainer:
	var existing := menu.get_parent().get_node_or_null("WorldsPanel") as PanelContainer
	if existing:
		return existing
	var panel := PanelContainer.new()
	panel.name = "WorldsPanel"
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.theme = menu.theme
	panel.visible = false
	var margin := MarginContainer.new()
	margin.name = "Margin"
	margin.theme_type_variation = &"ScreenMargin"
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_child(margin)
	var box := VBoxContainer.new()
	box.name = "VBox"
	box.custom_minimum_size = Vector2(240, 0)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(box)
	var header := HBoxContainer.new()
	header.name = "Header"
	box.add_child(header)
	var title := Label.new()
	title.name = "Title"
	title.text = "Worlds"
	title.theme_type_variation = &"TitleLabel"
	title.add_theme_font_size_override("font_size", 24)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var host_name := LineEdit.new()
	host_name.name = "HostName"
	host_name.placeholder_text = "Host name"
	host_name.max_length = 24
	host_name.custom_minimum_size.x = 144.0
	host_name.add_theme_font_size_override("font_size", 14)
	header.add_child(host_name)
	header.add_child(menu.AppearancePicker.new())
	var body := HBoxContainer.new()
	body.name = "Body"
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 4)
	box.add_child(body)
	var list_inset := MarginContainer.new()
	list_inset.name = "ListInset"
	list_inset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_inset.size_flags_stretch_ratio = 3.0
	for side in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		list_inset.add_theme_constant_override(side, 0)
	body.add_child(list_inset)
	var scroll := ScrollContainer.new()
	scroll.name = "Scroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(0, 48)
	list_inset.add_child(scroll)
	var list := WorldsSaveList.new()
	list.name = "List"
	list.auto_height = true
	list.fixed_icon_size = WorldSavePreview.ICON_SIZE
	list.icon_mode = ItemList.ICON_MODE_LEFT
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	var empty := Label.new()
	empty.name = "Empty"
	empty.text = "No saved worlds"
	empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	empty.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	empty.offset_top = 12.0
	list.add_child(empty)
	var actions := VBoxContainer.new()
	actions.name = "Actions"
	actions.size_flags_horizontal = Control.SIZE_SHRINK_END
	actions.size_flags_vertical = Control.SIZE_EXPAND_FILL
	actions.add_theme_constant_override("separation", 1)
	body.add_child(actions)
	_world_button(actions, "Load", _on_load_world_pressed)
	_world_button(actions, "Delete", _on_delete_world_pressed)
	_world_button(actions, "Rename", _on_rename_world_pressed)
	_world_button(actions, "NewWorld", menu._on_new_world_pressed).text = "New world"
	_world_button(actions, "HostButton", menu._on_host_button_pressed).text = "Host"
	_world_button(actions, "MapSettingsButton", menu._on_map_settings_pressed).text = "Map Settings"
	_world_button(actions, "GameplaySettingsButton", _open_gameplay).text = "Gameplay Settings"
	_world_button(actions, "Back", menu._on_worlds_back_pressed).add_to_group("ui_back")
	for button: Button in actions.get_children():
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.size_flags_vertical = Control.SIZE_EXPAND_FILL
		button.add_theme_font_size_override("font_size", 14)
	var confirm := HBoxContainer.new()
	confirm.name = "Confirm"
	confirm.visible = false
	box.add_child(confirm)
	var ask := Label.new()
	ask.name = "Ask"
	ask.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ask.text = "Delete this world?"
	confirm.add_child(ask)
	_world_button(confirm, "Yes", _on_delete_yes_pressed)
	_world_button(confirm, "No", _on_delete_no_pressed)
	var rename := HBoxContainer.new()
	rename.name = "Rename"
	rename.visible = false
	box.add_child(rename)
	var rename_field := LineEdit.new()
	rename_field.name = "Name"
	rename_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rename_field.text_submitted.connect(_on_rename_yes_pressed)
	rename.add_child(rename_field)
	var keyboard := menu.get_node_or_null("LetterKeyboard")
	if keyboard:
		keyboard.attach_text(rename_field)
	_world_button(rename, "Confirm", _on_rename_yes_pressed)
	_world_button(rename, "Cancel", _on_rename_no_pressed)
	var status := Label.new()
	status.name = "Status"
	status.visible = false
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(status)
	# Confirm, rename and status sit under the title, not under the list, so
	# the letter keyboard does not cover Yes/Confirm.
	box.move_child(body, box.get_child_count() - 1)
	var bottom_inset := Control.new()
	bottom_inset.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(bottom_inset)
	var gameplay_page := VBoxContainer.new()
	gameplay_page.name = "GameplaySettings"
	gameplay_page.hide()
	margin.add_child(gameplay_page)
	var gameplay_title := Label.new()
	gameplay_title.text = "Gameplay Settings"
	gameplay_title.theme_type_variation = &"TitleLabel"
	gameplay_page.add_child(gameplay_title)
	var gameplay := GameplayPanel.instantiate() as ScrollContainer
	gameplay.size_flags_vertical = Control.SIZE_EXPAND_FILL
	gameplay_page.add_child(gameplay)
	_world_button(gameplay_page, "Back", back_from_gameplay).add_to_group("ui_back")
	var hosting := VBoxContainer.new()
	hosting.name = "Hosting"
	hosting.alignment = BoxContainer.ALIGNMENT_CENTER
	hosting.hide()
	margin.add_child(hosting)
	var hosting_title := Label.new()
	hosting_title.text = "Self-Host"
	hosting_title.theme_type_variation = &"TitleLabel"
	hosting_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hosting.add_child(hosting_title)
	var share := Label.new()
	share.text = "Hosting now. Share an address below with friends on your network."
	share.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	share.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hosting.add_child(share)
	var endpoints := Label.new()
	endpoints.name = "Endpoints"
	endpoints.add_theme_font_size_override("font_size", 14)
	endpoints.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	endpoints.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hosting.add_child(endpoints)
	var host_actions := HBoxContainer.new()
	host_actions.name = "Actions"
	host_actions.alignment = BoxContainer.ALIGNMENT_CENTER
	hosting.add_child(host_actions)
	_world_button(host_actions, "Continue", menu.continue_hosting).text = "Continue to world"
	var stop := _world_button(host_actions, "Back", menu.stop_hosting)
	stop.text = "Stop hosting"
	stop.add_to_group("ui_back")
	menu.get_parent().add_child(panel)
	# Balance the Worlds title above the list without changing the shared margins.
	bottom_inset.custom_minimum_size.y = ceilf(header.get_combined_minimum_size().y)
	for state in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
		var style := actions.get_theme_stylebox(state, &"Button").duplicate() as StyleBox
		style.content_margin_top = 0
		style.content_margin_bottom = 0
		for button: Button in actions.get_children():
			button.add_theme_stylebox_override(state, style)
	MenuGameplaySettings.bind_controls(gameplay.get_node("Rows"))
	return panel


func _world_button(parent: Node, node_name: String, handler: Callable) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = node_name
	button.pressed.connect(handler)
	parent.add_child(button)
	return button


func _refresh_worlds() -> void:
	var list := _worlds_list()
	list.clear()
	list.fixed_icon_size = WorldSavePreview.ICON_SIZE
	for row in MapSave.list_saves():
		var when: Dictionary = Time.get_datetime_dict_from_unix_time(int(row["modified"]))
		var stamp := (
			"%04d-%02d-%02d %02d:%02d"
			% [when["year"], when["month"], when["day"], when["hour"], when["minute"]]
		)
		list.add_item("%s  %s" % [row["name"], stamp])
		var i := list.item_count - 1
		list.set_item_icon(
			i, WorldSavePreview.icon_for(menu.get_tree(), str(row["path"]), str(row["name"]))
		)
		list.set_item_metadata(i, row["name"])
	list.get_node("Empty").visible = list.item_count == 0


func _selected_world() -> String:
	var list := _worlds_list()
	var picked := list.get_selected_items()
	if picked.is_empty():
		return ""
	return str(list.get_item_metadata(picked[0]))


func show_status(text: String) -> void:
	var status := _worlds_panel().get_node("Margin/VBox/Status") as Label
	status.text = text
	status.visible = text != ""


func _on_load_world_pressed() -> void:
	menu.letter_keyboard.close()
	var save_name := _selected_world()
	if save_name == "":
		show_status("Select a world")
		return
	var map_gen = menu.get_node("/root/MapGen")
	var draft: MapGenParams = map_gen.params
	var err := str(map_gen.load_map_inputs(MapSave.path_for(save_name)))
	if err != "":
		show_status(err)
		return
	menu.get_node("/root/Flagoria").save_name = save_name
	menu._begin_host()
	map_gen.params = draft


func _on_delete_world_pressed() -> void:
	if _selected_world() == "":
		show_status("Select a world")
		return
	_on_rename_no_pressed()
	var panel := _worlds_panel()
	panel.get_node("Margin/VBox/Confirm").show()
	show_status("")


func _on_rename_world_pressed() -> void:
	var save_name := _selected_world()
	if save_name == "":
		show_status("Select a world")
		return
	_on_delete_no_pressed()
	var panel := _worlds_panel()
	var rename := panel.get_node("Margin/VBox/Rename")
	rename.show()
	var field := rename.get_node("Name") as LineEdit
	field.text = save_name
	field.grab_focus()
	show_status("")


func _on_rename_yes_pressed(_new_text: String = "") -> void:
	var save_name := _selected_world()
	var rename := _worlds_panel().get_node("Margin/VBox/Rename")
	var field := rename.get_node("Name") as LineEdit
	var new_name := field.text
	var err := str(
		MapSave.rename_save(save_name, new_name) if save_name != "" else "Select a world"
	)
	if err != "":
		show_status(err)
		return
	var clean := new_name.strip_edges().validate_filename()
	_on_rename_no_pressed()
	_refresh_worlds()
	_select_world_named(clean)
	show_status("")


func _on_rename_no_pressed() -> void:
	var panel := _worlds_panel()
	var rename := panel.get_node_or_null("Margin/VBox/Rename")
	if rename:
		rename.hide()


func _select_world_named(save_name: String) -> void:
	if save_name == "":
		return
	var list := _worlds_list()
	for i in list.item_count:
		if str(list.get_item_metadata(i)) == save_name:
			list.select(i)
			list.ensure_current_is_visible()
			return


func _on_delete_yes_pressed() -> void:
	var save_name := _selected_world()
	var err := str(MapSave.delete_save(save_name) if save_name != "" else "Select a world")
	_on_delete_no_pressed()
	_refresh_worlds()
	show_status("" if err == "" else err)


func _on_delete_no_pressed() -> void:
	var panel := _worlds_panel()
	panel.get_node("Margin/VBox/Confirm").hide()


func _on_worlds_back_pressed() -> void:
	menu.letter_keyboard.close()
	_on_delete_no_pressed()
	_on_rename_no_pressed()
