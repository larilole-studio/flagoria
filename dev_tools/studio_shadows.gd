extends VBoxContainer

const ANCHORS := "res://data/shadows/anchors.json"
const SUN := "res://data/shadows/sun.json"
const HELPER := "res://tools/art/studio_shadows.py"
const GROUND := [Color("658565"), Color("4e6378")]
const LINE := Color("ffe78e")

var stage := Control.new()
var row := 0
var _assets := OptionButton.new()
var _save := Button.new()
var _status := Label.new()
var _sprite: ImageTexture
var _shadow: ImageTexture
var _night := 1.0
var _saved_row := 0
var _digest := ""
var _has_error := false
var _dragging := false
var _worker := Thread.new()
var _preview_dir := ""


func _ready() -> void:
	var actions := HBoxContainer.new()
	actions.name = "Actions"
	add_child(actions)
	_assets.name = "Assets"
	_assets.accessibility_name = "Shadow caster"
	_assets.size_flags_horizontal = SIZE_EXPAND_FILL
	_assets.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	actions.add_child(_assets)
	_save.name = "Save"
	_save.text = "Save to checkout"
	_save.disabled = true
	actions.add_child(_save)
	_status.name = "Status"
	_status.text = "Drag the anchor line"
	add_child(_status)
	stage.name = "Stage"
	stage.size_flags_vertical = SIZE_EXPAND_FILL
	stage.texture_filter = TEXTURE_FILTER_NEAREST
	stage.clip_contents = true
	add_child(stage)
	stage.draw.connect(_draw_stage)
	stage.gui_input.connect(_drag)
	_assets.item_selected.connect(_select)
	_save.pressed.connect(_render.bind(true))
	_preview_dir = ProjectSettings.globalize_path("user://shadow-studio-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(_preview_dir)
	var sun: Variant = JSON.parse_string(FileAccess.get_file_as_string(SUN))
	if sun is Dictionary:
		_night = sun.get("night_multiplier", 1.0)
	reload_assets()


func reload_assets() -> void:
	if _worker.is_started():
		return
	var digest := FileAccess.get_sha256(ANCHORS)
	if not _has_error and digest == _digest:
		return
	var anchors: Variant = JSON.parse_string(FileAccess.get_file_as_string(ANCHORS))
	if not anchors is Dictionary:
		_status.text = "Could not read the shadow anchor spec."
		return
	_digest = digest
	var last := _assets.get_selected_id()
	_assets.clear()
	for group: String in ["sprites", "tiles"]:
		for key: String in anchors[group]:
			var spec: Variant = anchors[group][key]
			if spec == null:
				continue
			var label := key.get_file().get_basename().replace("_", " ").capitalize()
			_assets.add_item(label)
			_assets.set_item_metadata(_assets.item_count - 1, [key, int(spec.row)])
	_assets.select(clampi(last, 0, _assets.item_count - 1))
	_select(_assets.selected)


func _select(index: int) -> void:
	_saved_row = _assets.get_item_metadata(index)[1]
	row = _saved_row
	_sprite = null
	stage.queue_redraw()
	_render()


func _render(save := false) -> void:
	_save.disabled = true
	if _worker.is_started():
		return
	_assets.disabled = save
	var key: String = _assets.get_selected_metadata()[0]
	var request := [key, row, _digest if save else "", _preview_dir]
	_worker.start(_generate.bind(request))


static func _generate(request: Array) -> Array:
	var executable := "python" if OS.get_name() == "Windows" else "python3"
	var args := PackedStringArray(
		[ProjectSettings.globalize_path(HELPER), request[0], str(request[1]), request[3]]
	)
	if not request[2].is_empty():
		args.append_array(["--save", request[2]])
	var output: Array = []
	var code := OS.execute(executable, args, output, true)
	var error := (
		"Could not run Python with Pillow." if output.is_empty() else str(output[0]).strip_edges()
	)
	return [request, "" if code == 0 else error]


func _process(_delta: float) -> void:
	if not _worker.is_started() or _worker.is_alive():
		return
	var result: Array = _worker.wait_to_finish()
	_assets.disabled = false
	var request: Array = result[0]
	_has_error = not String(result[1]).is_empty()
	if _has_error:
		_status.text = "Shadow generator: " + String(result[1]).get_slice("\n", 0)
	elif request[0] == _assets.get_selected_metadata()[0]:
		_sprite = ImageTexture.create_from_image(
			Image.load_from_file(_preview_dir.path_join("sprite.png"))
		)
		_shadow = ImageTexture.create_from_image(
			Image.load_from_file(_preview_dir.path_join("shadow.png"))
		)
		if not request[2].is_empty():
			_saved_row = request[1]
			_assets.set_item_metadata(_assets.selected, [request[0], _saved_row])
			_digest = FileAccess.get_sha256(ANCHORS)
		_status.text = (
			("Drag the anchor line · Row %d" if request[2].is_empty() else "Saved anchor row %d")
			% (row if request[2].is_empty() else _saved_row)
		)
		stage.queue_redraw()
	if request[0] != _assets.get_selected_metadata()[0] or request[1] != row:
		_render()
	else:
		_save.disabled = _has_error or _sprite == null or row == _saved_row


func _exit_tree() -> void:
	if _worker.is_started():
		_worker.wait_to_finish()
	for filename in ["sprite.png", "shadow.png", ""]:
		DirAccess.remove_absolute(_preview_dir.path_join(filename))


func _scale() -> float:
	return minf(
		(stage.size.x * 0.5 - 24.0) / (1.45 * _sprite.get_width()),
		(stage.size.y - 40.0) / (1.28 * _sprite.get_height())
	)


func anchor_position() -> Vector2:
	if _sprite == null:
		return Vector2.ZERO
	return Vector2(stage.size.x * 0.25, 30.0 + (row + 0.5) * _scale())


func _draw_stage() -> void:
	var panel_size := stage.size * Vector2(0.5, 1.0)
	for index in 2:
		var panel := Vector2(index * panel_size.x, 0)
		stage.draw_rect(Rect2(panel + Vector2(3, 0), panel_size - Vector2(6, 0)), GROUND[index])
		stage.draw_string(
			get_theme_default_font(), panel + Vector2(12, 19), ["Day", "Night"][index]
		)
		if _sprite == null or _scale() <= 0.0:
			continue
		var scale := _scale()
		var width := _sprite.get_width() * scale
		var origin := panel + Vector2((panel_size.x - width) * 0.5, 30.0)
		stage.draw_texture_rect(
			_shadow,
			Rect2(origin, _shadow.get_size() * scale),
			false,
			Color(1, 1, 1, 1.0 if index == 0 else _night)
		)
		stage.draw_texture_rect(
			_sprite,
			Rect2(origin, _sprite.get_size() * scale),
			false,
			Color.WHITE if index == 0 else Color("a0a9c5")
		)
		var line_y := anchor_position().y
		stage.draw_line(
			Vector2(origin.x - 6, line_y), Vector2(origin.x + width + 6, line_y), LINE, 1.0
		)


func _drag(event: InputEvent) -> void:
	if _assets.disabled or _sprite == null or _scale() <= 0.0:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = event.pressed and absf(event.position.y - anchor_position().y) <= 8.0
	if _dragging and event is InputEventMouseMotion:
		var selected_row := clampi(
			floori((event.position.y - 30.0) / _scale()), 0, _sprite.get_height() - 1
		)
		if selected_row != row:
			row = selected_row
			stage.queue_redraw()
			_render()
