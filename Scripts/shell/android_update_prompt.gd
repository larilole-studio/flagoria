extends CanvasLayer

const Release := preload("res://Scripts/shell/android_test_release.gd")
const RELEASES_URL := "https://api.github.com/repos/larilole-studio/flagoria/releases"
const BUILD_VERSION := "application/config/version"

## The offline desktop drive supplies a URL handler before loading the main scene.
static var preview_open_url := Callable()
static var _checked := false

var _open_url := Callable(OS, "shell_open")
var _download_url: String

@onready var _panel: Control = $Dim
@onready var _title: Label = $Dim/Panel/Margin/VBox/Title
@onready var _later: Button = $Dim/Panel/Margin/VBox/Buttons/Later
@onready var _update: Button = $Dim/Panel/Margin/VBox/Buttons/Update


func _ready() -> void:
	_later.pressed.connect(_panel.hide)
	_update.pressed.connect(_download)
	if DisplayServer.get_name() == "headless":
		return
	if OS.has_feature("editor") and not OS.has_feature("android") and preview_open_url.is_valid():
		_open_url = preview_open_url
		_show_update("v99.0.0", Release.APK_URL_PREFIX + "v99.0.0/preview.apk")
		return
	if (
		_checked
		or not OS.has_feature("android")
		or OS.has_feature("editor")
		or OS.has_environment("CI")
	):
		return
	var current_tag: String = ProjectSettings.get_setting(BUILD_VERSION, "dev")
	var channel := Release.channel(current_tag)
	if channel.is_empty():
		return
	_checked = true
	var request := HTTPRequest.new()
	request.use_threads = true
	request.timeout = 4.0
	request.body_size_limit = 4 * 1024 * 1024
	add_child(request)
	request.request_completed.connect(
		_receive_releases.bind(request, current_tag), CONNECT_ONE_SHOT
	)
	var feed := RELEASES_URL + ("/latest" if channel == "stable" else "?per_page=100")
	if request.request(feed, ["Accept: application/vnd.github+json"]) != OK:
		request.queue_free()


func _receive_releases(
	result: int,
	code: int,
	_headers: PackedStringArray,
	body: PackedByteArray,
	request: HTTPRequest,
	current_tag: String
) -> void:
	request.queue_free()
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		return
	var update := Release.pick_update(body.get_string_from_utf8(), current_tag)
	if not update.is_empty():
		_show_update(update.tag, update.url)


func _show_update(tag: String, url: String) -> void:
	_title.text = "New version available (%s). Update?" % tag
	_download_url = url
	_panel.show()
	_later.grab_focus()


func _download() -> void:
	_open_url.call(_download_url)
	_panel.hide()
