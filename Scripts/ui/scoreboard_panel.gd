class_name ScoreboardPanel
extends Control

const TAP_MS := 300
const MARGIN := 4.0
const ROWS_PER_COLUMN := 10

var _pressed_at := -1
var _last_tap := -1
var _pinned := false
var _panel: PanelContainer
var _points: Points
var _self_id := 0
var _columns: HBoxContainer
var _title: Label
var _campaign_label: Label
@onready var _sessions := get_node_or_null("../../PlayerSessions")
@onready var _button := get_node_or_null("../ScoreboardButton") as Button
@onready var _plate := get_node_or_null("../StatusPlate") as StatusPlateHud
@onready var _campaign := get_node_or_null("../../World/RuinCampaign") as RuinCampaign


func _ready() -> void:
	visible = false
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_filter = TEXTURE_FILTER_NEAREST
	z_index = 5
	_panel = PanelContainer.new()
	_panel.name = "Panel"
	_panel.mouse_filter = MOUSE_FILTER_IGNORE
	_panel.theme = load("res://art/ui/main_menu_theme.tres")
	add_child(_panel)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 6)
	margin.add_theme_constant_override("margin_right", 6)
	margin.add_theme_constant_override("margin_top", 3)
	margin.add_theme_constant_override("margin_bottom", 3)
	margin.mouse_filter = MOUSE_FILTER_IGNORE
	_panel.add_child(margin)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 2)
	vbox.mouse_filter = MOUSE_FILTER_IGNORE
	margin.add_child(vbox)
	_title = Label.new()
	_title.text = "Scores"
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_title)
	_campaign_label = Label.new()
	_campaign_label.name = "RuinCampaign"
	_campaign_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_campaign_label)
	if _campaign != null:
		_campaign.report_changed.connect(_refresh_campaign)
	_refresh_campaign()
	_columns = HBoxContainer.new()
	_columns.add_theme_constant_override("separation", 8)
	_columns.mouse_filter = MOUSE_FILTER_IGNORE
	vbox.add_child(_columns)
	_panel.minimum_size_changed.connect(follow_hud_row)
	if _button != null:
		_button.z_index = z_index + 1
		_button.button_down.connect(_begin_peek)
		_button.button_up.connect(func() -> void: _end_peek.call_deferred(false))
		_button.pressed.connect(_end_peek.bind(true))
		_button.visibility_changed.connect(_close_if_hidden)
	if _plate != null:
		_plate.item_rect_changed.connect(follow_hud_row)
	get_viewport().size_changed.connect(follow_hud_row)
	if _sessions != null:
		_sessions.names_changed.connect(_refresh)


func bind(points: Points, self_id: int) -> void:
	_points = points
	_self_id = self_id
	if _button != null:
		_button.visible = _is_multiplayer()
	if not points.total_changed.is_connected(_on_points_changed):
		points.total_changed.connect(_on_points_changed)
		points.totals_received.connect(_refresh)
	if not multiplayer.peer_connected.is_connected(_on_peer_connected):
		multiplayer.peer_connected.connect(_on_peer_connected)
	if not multiplayer.peer_disconnected.is_connected(_on_peer_disconnected):
		multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	_refresh()
	follow_hud_row()


func is_open() -> bool:
	return visible


func is_pinned() -> bool:
	return _pinned


func open() -> void:
	if HudLayoutVisual.blocks_hud_actions():
		return
	visible = true
	_refresh()
	follow_hud_row()


func close() -> void:
	hide()
	_pinned = false
	_pressed_at = -1
	_last_tap = -1


func _is_multiplayer() -> bool:
	var peer := multiplayer.multiplayer_peer
	return peer != null and not (peer is OfflineMultiplayerPeer)


func _close_if_hidden() -> void:
	if not _button.is_visible_in_tree():
		close()


func _begin_peek() -> void:
	if HudLayoutVisual.blocks_hud_actions():
		return
	_pressed_at = Time.get_ticks_msec()
	if not _pinned:
		open()


func _end_peek(released_on_button: bool) -> void:
	if _pressed_at < 0:
		return
	var now := Time.get_ticks_msec()
	var quick := released_on_button and now - _pressed_at <= TAP_MS
	_pressed_at = -1
	if _pinned:
		if quick:
			close()
	elif quick and _last_tap >= 0 and now - _last_tap <= TAP_MS:
		_pinned = true
		_last_tap = -1
	else:
		hide()
		_last_tap = now if quick else -1


func sorted_rows() -> Array:
	var rows: Array = []
	if _points == null:
		return rows
	for peer_id in _connected_peer_ids():
		rows.append([peer_id, _points.total_of(peer_id)])
	rows.sort_custom(
		func(a: Array, b: Array) -> bool:
			if a[1] != b[1]:
				return a[1] > b[1]
			return a[0] < b[0]
	)
	return rows


func display_lines() -> PackedStringArray:
	var lines := PackedStringArray()
	for peer_id in _join_order():
		lines.append(_row_text(peer_id, _points.total_of(peer_id)))
	return lines


func follow_hud_row() -> void:
	if _plate == null or _panel == null:
		return
	var plate_rect := _plate.get_rect()
	var top := plate_rect.end.y
	if _button != null and _button.visible:
		_button.position = Vector2(plate_rect.end.x + MARGIN, plate_rect.position.y)
		top = maxf(top, _button.get_rect().end.y)
	position = Vector2(plate_rect.position.x, top + MARGIN)
	var panel_size := _panel.get_combined_minimum_size()
	var room := get_viewport_rect().end - position - Vector2.ONE * StatusPlateHud.MARGIN
	var fit := minf(1.0, minf(room.x / panel_size.x, room.y / panel_size.y))
	scale = Vector2.ONE * maxf(fit, 0.01)
	_panel.size = panel_size
	size = panel_size


func _on_points_changed(_peer_id: int, _total: int, _amount: int, _reason: String) -> void:
	_refresh()


func _on_peer_connected(_peer_id: int) -> void:
	_refresh()


func _on_peer_disconnected(_peer_id: int) -> void:
	_refresh()


func _refresh() -> void:
	if _points == null or not visible:
		return
	for child in _columns.get_children():
		_columns.remove_child(child)
		child.queue_free()
	var online := sorted_rows()
	var networked := _is_multiplayer()
	_title.text = "Players · %d online" % online.size() if networked else "Scores"
	var rows: Array[Control] = []
	for row in online:
		rows.append(
			_make_row(
				_row_text(row[0], row[1]),
				PlayerAppearance.for_node(self, row[0]),
				"Online" if networked else ""
			)
		)
	if networked and _sessions != null:
		var offline: Array[Dictionary] = _sessions.presence.offline_players
		for i in range(offline.size() - 1, -1, -1):
			var entry := offline[i]
			var player_name: String = entry.name if not entry.name.is_empty() else "Guest"
			var seen := Time.get_datetime_string_from_unix_time(entry.last_seen, true)
			rows.append(
				_make_row(
					"%s  %d" % [player_name, entry.score],
					entry.appearance,
					"Offline · %s UTC" % seen.substr(5, 11)
				)
			)
	var column: VBoxContainer
	for i in rows.size():
		if i % ROWS_PER_COLUMN == 0:
			column = VBoxContainer.new()
			column.mouse_filter = MOUSE_FILTER_IGNORE
			column.add_theme_constant_override("separation", 2)
			_columns.add_child(column)
		column.add_child(rows[i])
	follow_hud_row()


func _refresh_campaign() -> void:
	if _campaign == null:
		_campaign_label.hide()
		return
	var state := _campaign.report()
	_campaign_label.visible = state[0] >= 0
	if state[0] < 0:
		_campaign_label.text = ""
	elif state[0] < RuinCampaign.CHECKPOINTS:
		var progress := "Campaign · Day %d of 3 · %d points" % [state[0] + 1, state[1]]
		_campaign_label.text = progress + "\nHold a ruin and a separate city at dawn"
	else:
		var result := "Goal met" if state[1] == RuinCampaign.CHECKPOINTS else "Goal missed"
		_campaign_label.text = "Campaign complete · %d of 3 points\n%s" % [state[1], result]
	_refresh()


func _make_row(text: String, appearance: Dictionary, status: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 4)
	var badge := PlayerAppearance.Badge.new()
	badge.custom_minimum_size = Vector2(18, 18)
	badge.mouse_filter = MOUSE_FILTER_IGNORE
	badge.show_appearance(appearance)
	row.add_child(badge)
	var lines := VBoxContainer.new()
	lines.mouse_filter = MOUSE_FILTER_IGNORE
	lines.add_theme_constant_override("separation", 0)
	row.add_child(lines)
	var label := Label.new()
	label.text = text
	label.mouse_filter = MOUSE_FILTER_IGNORE
	lines.add_child(label)
	if not status.is_empty():
		var marker := Label.new()
		marker.text = status
		marker.modulate = Color(0.7, 0.7, 0.7)
		marker.mouse_filter = MOUSE_FILTER_IGNORE
		lines.add_child(marker)
	return row


func _row_text(peer_id: int, total: int) -> String:
	return "%s  %d" % [_player_name(peer_id), total]


func _player_name(peer_id: int) -> String:
	var username := str(_sessions.name_for(peer_id)) if _sessions != null else ""
	if not username.is_empty():
		return "%s (You)" % username if peer_id == _self_id else username
	if peer_id == _self_id:
		return "You"
	var custom := _display_name_of(peer_id)
	if custom != "":
		return custom
	return "Player %d" % _join_index(peer_id)


func _display_name_of(peer_id: int) -> String:
	var world := get_node_or_null("/root/Flagoria/World")
	if world == null:
		return ""
	var body := world.get_node_or_null(str(peer_id))
	if body == null:
		return ""
	if body.has_method("get_display_name"):
		var name_text: String = body.get_display_name()
		return name_text.strip_edges()
	return ""


func _join_order() -> Array:
	var ids := _connected_peer_ids()
	ids.sort()
	return ids


func _join_index(peer_id: int) -> int:
	return _join_order().find(peer_id) + 1


func _connected_peer_ids() -> Array:
	if _sessions != null and _is_multiplayer():
		return Array(_sessions.presence.online_players)
	var ids: Array = []
	if multiplayer.multiplayer_peer == null:
		ids.append(1)
		return ids
	var self_id: int = multiplayer.get_unique_id()
	ids.append(self_id)
	for peer_id in multiplayer.get_peers():
		if peer_id not in ids:
			ids.append(peer_id)
	return ids
