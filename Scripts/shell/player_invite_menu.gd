extends VBoxContainer

signal closed

var _backend: Node
var _invites: Dictionary[String, Dictionary] = {}
var _issued_for := ""

@onready var _players: ItemList = $Players
@onready var _username: LineEdit = $Invite/Username
@onready var _expiry: OptionButton = $Invite/Expiry
@onready var _issue: Button = $Actions/Issue
@onready var _revoke: Button = $Actions/Revoke
@onready var _result: HBoxContainer = $Result
@onready var _code: LineEdit = $Result/Code
@onready var _status: Label = $Status
@onready var _back: Button = $Back
@onready var _keyboard: NumberPad = $LetterKeyboard


func _ready() -> void:
	_expiry.add_item("No expiry", 0)
	_expiry.add_item("1 hour", 3600)
	_expiry.add_item("1 day", 86400)
	_expiry.add_item("7 days", 604800)
	if not OS.has_feature("android"):
		_keyboard.attach_text(_username)
	_players.item_selected.connect(_select_player)
	_username.text_changed.connect(_refresh_actions.unbind(1))
	_issue.pressed.connect(_issue_invite)
	_revoke.pressed.connect(_revoke_invite)
	$Result/Copy.pressed.connect(_copy_code)
	_back.pressed.connect(closed.emit)


func bind_invites(backend: Node) -> void:
	_backend = backend
	_backend.invite_rows_changed.connect(_refresh_rows)
	_backend.invite_issued.connect(_show_code)
	_backend.invite_error.connect(_show_error)


func open() -> void:
	_refresh_rows()
	_backend.request_invite_rows()
	_back.grab_focus()


func reset() -> void:
	_keyboard.close()
	_username.clear()
	_expiry.select(0)
	_status.text = ""
	_clear_code()


func close_keyboard() -> bool:
	if not _keyboard.visible:
		return false
	_keyboard.close()
	return true


func _refresh_rows() -> void:
	if not is_visible_in_tree():
		return
	_players.clear()
	_invites.clear()
	var rows: Array[Dictionary] = _backend.invite_rows()
	rows.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			return str(a.username).nocasecmp_to(str(b.username)) < 0
	)
	var selected := _username.text.strip_edges().to_lower()
	for row in rows:
		var username: String = row.username
		var key := username.to_lower()
		_invites[key] = row
		var state := "Online" if row.online else "Offline"
		if row.has_invite:
			state += " · Invite pending"
		var index := _players.add_item("%s — %s" % [username, state])
		_players.set_item_metadata(index, username)
		if key == selected:
			_players.select(index)
	if rows.is_empty():
		_players.add_item("No players or invites yet", null, false)
	_refresh_actions()


func _select_player(index: int) -> void:
	_username.text = _players.get_item_metadata(index)
	_refresh_actions()


func _refresh_actions() -> void:
	var username := _username.text.strip_edges().to_lower()
	for index in _players.get_selected_items():
		if str(_players.get_item_metadata(index)).to_lower() != username:
			_players.deselect(index)
	var row: Dictionary = _invites.get(username, {})
	var pending: bool = row.get("has_invite", false)
	_issue.disabled = username.is_empty()
	_issue.text = "Re-issue invite" if pending or row.get("bound", false) else "Create invite"
	_revoke.disabled = not pending
	if _issued_for != username:
		_clear_code()
	var expiry: int = row.get("expires_at", 0)
	_status.text = ""
	if pending and expiry > 0:
		var expires := Time.get_datetime_string_from_unix_time(expiry, true)
		_status.text = "Expires %s UTC" % expires.left(-3)


func _issue_invite() -> void:
	_clear_code()
	_backend.request_issue_invite(_username.text.strip_edges(), _expiry.get_selected_id())


func _revoke_invite() -> void:
	_clear_code()
	_backend.request_revoke_invite(_username.text.strip_edges())


func _show_code(username: String, code: String) -> void:
	if not is_visible_in_tree() or _username.text.strip_edges().nocasecmp_to(username) != 0:
		return
	_issued_for = username.to_lower()
	_code.text = code
	_result.show()


func _clear_code() -> void:
	_issued_for = ""
	_code.clear()
	_result.hide()


func _show_error(message: String) -> void:
	if is_visible_in_tree():
		_status.text = message


func _copy_code() -> void:
	DisplayServer.clipboard_set(_code.text)
	_status.text = "Invite code copied."
