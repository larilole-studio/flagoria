extends MarginContainer
## Saved-server selection and confirmation on the Multiplayer screen.

const SavedServers = preload("res://Scripts/shell/saved_servers.gd")
const JoinAddress = preload("res://Scripts/net/join_address.gd")
const ServerStatusQuery = preload("res://Scripts/net/server_status_query.gd")
const STATUS_REFRESH_MS := 10000

var _selected := ""
var _custom_draft := ""
var _invite_address := ""
var _invite_required: Dictionary[String, bool] = {}
var _status_rows: Dictionary[Button, Dictionary] = {}
var _status_queries: Dictionary[Button, ServerStatusQuery] = {}
var _status_refresh_at := 0

@onready var _built_in: HBoxContainer = $VBoxContainer/BuiltInServers
@onready var _scroll: ScrollContainer = $VBoxContainer/SavedScroll
@onready var _list: VBoxContainer = $VBoxContainer/SavedScroll/SavedServers
@onready var _address: LineEdit = $VBoxContainer/Actions/AddressEntry
@onready var _invite: LineEdit = $VBoxContainer/AccessCredentials/JoinInviteCode
@onready var _status: Label = $VBoxContainer/JoinStatus
@onready var _delete: Button = $VBoxContainer/Actions/DeleteButton
@onready var _confirm: HBoxContainer = $VBoxContainer/Confirm
@onready var _ask: Label = $VBoxContainer/Confirm/Ask
@onready var _empty: Label = $VBoxContainer/SavedScroll/SavedServersEmpty


func _ready() -> void:
	for server in SavedServers.BUILT_IN:
		var button := Button.new()
		button.text = server["name"]
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(_select_builtin.bind(server["address"]))
		_built_in.add_child(button)
		_track_status(button, server["address"])
	_address.text = SavedServers.last_custom_address()
	_address.text_changed.connect(_edit_address)
	_address.focus_exited.connect(remember_custom_address)
	_delete.pressed.connect(_ask_to_delete)
	_confirm.get_node("Yes").pressed.connect(_delete_selected)
	_confirm.get_node("No").pressed.connect(_confirm.hide)
	visibility_changed.connect(_status_visibility_changed)
	_status_visibility_changed()


func refresh_servers() -> void:
	_selected = ""
	_delete.disabled = true
	_confirm.hide()
	_cancel_queries()
	_status_refresh_at = 0
	for row in _list.get_children():
		_status_rows.erase(row)
		_list.remove_child(row)
		row.queue_free()
	var group := ButtonGroup.new()
	for address in SavedServers.addresses():
		if not _builtin_for(_endpoint(address)).is_empty():
			continue
		var row := Button.new()
		row.text = address
		# Let a touch drag starting on a row reach the ScrollContainer.
		row.mouse_filter = Control.MOUSE_FILTER_PASS
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		row.toggle_mode = true
		row.button_group = group
		row.pressed.connect(_select_server.bind(address))
		_list.add_child(row)
		_track_status(row, address)
	_empty.visible = _list.get_child_count() == 0
	_scroll.scroll_vertical = 0


func _track_status(row: Button, address: String) -> void:
	var parsed := JoinAddress.parse(address)
	var url: String = parsed.get("websocket_url", "")
	if not url.is_empty():
		_status_rows[row] = {"title": row.text, "url": url}


func _status_visibility_changed() -> void:
	set_process(is_visible_in_tree())
	_status_refresh_at = 0
	if not is_processing():
		_cancel_queries()


func _cancel_queries() -> void:
	for query: ServerStatusQuery in _status_queries.values():
		query.cancel()
	_status_queries.clear()


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if now >= _status_refresh_at:
		_status_refresh_at = now + STATUS_REFRESH_MS
		for row: Button in _status_rows:
			if row.is_visible_in_tree():
				_status_queries[row] = ServerStatusQuery.new(_status_rows[row]["url"], now)
	for row: Button in _status_queries.keys():
		var reply: Variant = _status_queries[row].poll(now)
		if reply != null:
			_status_queries.erase(row)
			var label := "Offline"
			if not reply.is_empty():
				label = "%d/%d" % [reply["online"], reply["limit"]]
				if reply["online"] >= reply["limit"]:
					label += " Full"
			var title: String = _status_rows[row]["title"]
			row.text = (
				"%s  ·  %s" % [label, title]
				if row.get_parent() == _list
				else "%s  ·  %s" % [title, label]
			)


func _select_server(address: String) -> void:
	_select_address(address)
	_selected = address
	_delete.disabled = false


func _select_builtin(address: String) -> void:
	_select_address(address)
	for row: Button in _list.get_children():
		row.set_pressed_no_signal(false)


func _select_address(address: String) -> void:
	remember_custom_address()
	_address.text = address
	refresh_invite()
	_status.hide()
	_confirm.hide()
	_selected = ""
	_delete.disabled = true


func _edit_address(address: String) -> void:
	_custom_draft = address.strip_edges()
	refresh_invite()


func remember_custom_address() -> void:
	if not _custom_draft.is_empty():
		var endpoint := _endpoint(_custom_draft)
		if not endpoint.is_empty() and _builtin_for(endpoint).is_empty():
			SavedServers.remember_custom_address(_custom_draft)
	_custom_draft = ""


func require_invite_for_address() -> void:
	_invite_required[_endpoint(_address.text)] = true


func refresh_invite() -> void:
	var endpoint := _endpoint(_address.text)
	if endpoint != _invite_address:
		_invite.clear()
		_invite_address = endpoint
	_invite.visible = (
		_address.visible
		and (_invite_required.has(endpoint) or _builtin_for(endpoint).get("invite_only", false))
	)


static func _endpoint(address: String) -> String:
	if address.strip_edges().is_empty():
		return ""
	var parsed := JoinAddress.parse(address)
	return str(parsed.get("endpoint", "")) if parsed["ok"] else ""


static func _builtin_for(endpoint: String) -> Dictionary:
	for server in SavedServers.BUILT_IN:
		var host: String = server["address"]
		var aliases := [
			host,
			"%s:%d" % [host, JoinAddress.DEFAULT_PORT],
			"wss://" + host,
			"wss://" + host + ":443"
		]
		if endpoint.to_lower() in aliases:
			return server
	return {}


func _ask_to_delete() -> void:
	_ask.text = "Delete this server?"
	_confirm.show()


func _delete_selected() -> void:
	if SavedServers.remove(_selected) == OK:
		refresh_servers()
	else:
		_ask.text = "Could not delete this server."
