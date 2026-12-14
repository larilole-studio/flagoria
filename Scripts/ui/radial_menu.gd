class_name RadialMenu
extends CanvasLayer
## Shared B2 overlay. Add it after the match controls so it receives their input first.

signal confirmed(index: int)
signal dismissed
signal gesture(event: InputEvent)

const INPUT_CAPTURE_GROUP := &"radial_input_capture"
const INK := Color("#141B1B")
const SAGE := Color("#5F7160")
const GOLD := Color("#FFE18D")
const OFFWHITE := Color("#F1EAF1")
const SHORT_COST := Color("#FF636E")
const FACE := Color("#243C3A")
const SELECTED_FACE := Color("#684D24")
const SHADOW := Color(0.03, 0.06, 0.06, 0.42)
const OUTER := 106.0
const HUB := 18.5
const CONTENT := 67.5
const DOUBLE_TAP_MS := 350
const TAP_SLOP := 12.0
const NO_POINTER := -2
const MOUSE := -1
const PIXEL_FONT := preload("res://art/Sprites/NinjaAdventure/HUD/Font/NormalFont.ttf")


class Entry:
	var title: String
	var icon: Texture2D
	var description: String
	var cost: Vector2i

	func _init(label: String, art: Texture2D, detail := "", price := Vector2i.ZERO) -> void:
		title = label
		icon = art
		description = detail
		cost = price


var highlighted := -1
var _entries: Array[Entry] = []
var _side_entry: Entry
var _cost_inventory: Inventory
var _hint := ""
var _tap_mode := true
var _first_angle := 0.0
var _pointer := NO_POINTER
var _down_at := Vector2.ZERO
var _last_tap := -DOUBLE_TAP_MS
var _ink: Control
var _hint_ink: Control
var _hint_font: FontVariation


func _ready() -> void:
	layer = 8
	hide()
	var copy := BackBufferCopy.new()
	copy.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	add_child(copy)
	var backdrop := ColorRect.new()
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader := Shader.new()
	shader.code = """
shader_type canvas_item;
render_mode unshaded;
uniform sampler2D screen_image : hint_screen_texture, repeat_disable, filter_linear_mipmap;
void fragment() {
	vec3 color = textureLod(screen_image, SCREEN_UV, 4.5).rgb;
	COLOR = vec4(color * 0.52, 1.0);
}
"""
	var material := ShaderMaterial.new()
	material.shader = shader
	backdrop.material = material
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_ink = Control.new()
	_ink.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ink.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_ink)
	_ink.draw.connect(_draw_menu)
	_ink.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ink.resized.connect(_refresh)

	_hint_font = FontVariation.new()
	_hint_font.base_font = preload("res://art/ui/fonts/LilitaOne-Regular.ttf")
	# The HUD face has heavy strokes for counters. Lighten it for a full sentence.
	_hint_font.variation_embolden = -0.6
	_hint_font.spacing_space = 1

	_hint_ink = Control.new()
	_hint_ink.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_ink.texture_filter = RoundHudStyle.FILTER
	_ink.add_child(_hint_ink)
	_hint_ink.draw.connect(_draw_hint)


func open(
	entries: Array[Entry],
	hint: String,
	tap_mode := true,
	first_angle := 0.0,
	side_entry: Entry = null,
	cost_inventory: Inventory = null
) -> void:
	assert(entries.size() >= 2)
	_entries = entries
	_side_entry = side_entry
	_set_cost_inventory(cost_inventory)
	_hint = hint
	_tap_mode = tap_mode
	_first_angle = first_angle
	_pointer = NO_POINTER
	_last_tap = -DOUBLE_TAP_MS
	highlighted = -1
	add_to_group(INPUT_CAPTURE_GROUP)
	show()
	_refresh()


func dismiss() -> void:
	if visible:
		_close()
		dismissed.emit()


func _close() -> void:
	_set_cost_inventory(null)
	remove_from_group(INPUT_CAPTURE_GROUP)
	hide()


func highlight(index: int) -> void:
	highlighted = index if index >= 0 and index < option_count() else -1
	_refresh()


func option_at_direction(direction: Vector2) -> int:
	if direction.is_zero_approx():
		return -1
	var sector_size := TAU / _entries.size()
	var angle := fposmod(direction.angle() - _first_angle + sector_size * 0.5, TAU)
	return mini(floori(angle / sector_size), _entries.size() - 1)


func option_count() -> int:
	return _entries.size() + int(_side_entry != null)


func option_entry(index: int) -> Entry:
	return _side_entry if index == _entries.size() else _entries[index]


func option_position(index: int) -> Vector2:
	if index == _entries.size() and _side_entry != null:
		return _side_rect().get_center()
	var angle := _first_angle + TAU * float(index) / _entries.size()
	return _ink.size * 0.5 + Vector2.from_angle(angle) * CONTENT * _ring_scale()


func explanation_cost_items() -> Array[Dictionary]:
	var items: Array[Dictionary] = []
	if not visible or not _tap_mode or highlighted < 0:
		return items
	var cost := option_entry(highlighted).cost
	for resource in [Inventory.WOOD, Inventory.STONE]:
		var amount := cost.x if resource == Inventory.WOOD else cost.y
		if amount <= 0:
			continue
		var icon := "log" if resource == Inventory.WOOD else "stone"
		var short := (
			is_instance_valid(_cost_inventory) and _cost_inventory.count_of(resource) < amount
		)
		items.append(
			{
				"icon": RoundHudStyle.texture(icon),
				"amount": amount,
				"color": SHORT_COST if short else OFFWHITE
			}
		)
	return items


func _set_cost_inventory(inventory: Inventory) -> void:
	if inventory == _cost_inventory:
		return
	var redraw := _refresh.unbind(2)
	if is_instance_valid(_cost_inventory):
		_cost_inventory.changed.disconnect(redraw)
	_cost_inventory = inventory
	if is_instance_valid(_cost_inventory):
		_cost_inventory.changed.connect(redraw)


func _input(event: InputEvent) -> void:
	if not visible:
		return
	get_viewport().set_input_as_handled()
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		dismiss()
		return
	if not _tap_mode:
		gesture.emit(event)
		return
	if event is InputEventScreenTouch and event.device != InputEvent.DEVICE_ID_EMULATION:
		if event.canceled:
			if _pointer == event.index:
				_pointer = NO_POINTER
			return
		_tap(event.index, event.pressed, event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_tap(MOUSE, event.pressed, event.position)


func _tap(pointer: int, pressed: bool, at: Vector2) -> void:
	if pressed:
		if _pointer == NO_POINTER:
			_pointer = pointer
			_down_at = at
		return
	if pointer != _pointer:
		return
	_pointer = NO_POINTER
	if at.distance_to(_down_at) > TAP_SLOP:
		return
	var index := _hit_option(at)
	if index == -1:
		dismiss()
		return
	if index == -2:
		return
	var now := Time.get_ticks_msec()
	if index == _entries.size() or (index == highlighted and now - _last_tap <= DOUBLE_TAP_MS):
		_close()
		confirmed.emit(index)
	else:
		_last_tap = now
		highlight(index)


func _hit_option(at: Vector2) -> int:
	if _side_entry != null and _side_rect().has_point(at):
		return _entries.size()
	var scale := _ring_scale()
	if scale <= 0.0:
		return -2
	var delta := (at - _ink.size * 0.5) / scale
	var distance := delta.length()
	if distance < HUB or distance > OUTER:
		return -1
	var index := option_at_direction(delta)
	var bearing := _first_angle + TAU * float(index) / _entries.size()
	if delta.rotated(-bearing).abs().angle() > TAU / _entries.size() * 0.5 - asin(1.75 / distance):
		return -2
	return index


func _side_rect() -> Rect2:
	var scale := _ring_scale()
	var size := Vector2(68.0, 32.0) * scale
	var x := _ink.size.x * 0.75 + (OUTER * scale - size.x) * 0.5
	return Rect2(Vector2(x, (_ink.size.y - size.y) * 0.5), size)


func _ring_scale() -> float:
	var view := _ink.size
	return minf(view.y / 270.0, view.x / (438.0 if _tap_mode else 270.0))


func _draw_menu() -> void:
	if _entries.is_empty():
		return
	var center := _ink.size * 0.5
	var scale := _ring_scale()
	if scale <= 0.0:
		return
	var span := TAU / _entries.size()
	for i in _entries.size():
		var selected := i == highlighted
		var angle := _first_angle + span * i
		_sector(center + Vector2(1, 2.25) * scale, scale, HUB, OUTER, angle, span, 1.75, SHADOW)
		_sector(center, scale, HUB, OUTER, angle, span, 1.75, INK)
		_sector(
			center, scale, HUB + 1.25, OUTER - 1.25, angle, span, 3.0, GOLD if selected else SAGE
		)
		var edge := 4.0 if selected else 2.25
		_sector(
			center,
			scale,
			HUB + 2.25,
			OUTER - edge,
			angle,
			span,
			4.0,
			SELECTED_FACE if selected else FACE
		)
		var density := 0.84 if _entries.size() > 6 else 1.0
		_draw_option(_entries[i], option_position(i), scale * density, selected)

	if _side_entry != null:
		var frame := _side_rect()
		var selected := highlighted == _entries.size()
		_ink.draw_rect(frame.grow(scale), INK)
		_ink.draw_rect(frame, SELECTED_FACE if selected else FACE)
		_ink.draw_rect(frame, GOLD if selected else SAGE, false, scale)
		var at := frame.get_center()
		if _side_entry.icon != null:
			var icon_rect := Rect2(at - Vector2(31, 9) * scale, Vector2(18, 18) * scale)
			_ink.draw_texture_rect(_side_entry.icon, icon_rect, false)
			at.x += 10.0 * scale
		_text(at, _side_entry.title, 8.0 * scale, GOLD if selected else OFFWHITE)

	if _tap_mode and highlighted >= 0:
		_draw_explanation(center, scale)


func _draw_hint() -> void:
	var scale := _ring_scale()
	if _entries.is_empty() or scale <= 0.0:
		return
	var font := _hint_font
	var px := maxi(1, roundi(9.0 * scale))
	var half_width := font.get_string_size(_hint, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x * 0.5
	var hint_at := _ink.size * 0.5 - Vector2(0, 118.0 * scale)
	var half_frame := Vector2(half_width + 5.0 * scale, 6.5 * scale)
	var frame := Rect2(hint_at - half_frame, half_frame * 2.0)
	_hint_ink.draw_rect(frame.grow(scale), INK)
	_hint_ink.draw_rect(frame, SAGE, false, maxf(0.7 * scale, 0.5))
	var baseline := (font.get_ascent(px) - font.get_descent(px)) * 0.5
	_hint_ink.draw_string(
		font,
		hint_at + Vector2(-half_width, baseline),
		_hint,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		px,
		GOLD
	)


func _draw_option(entry: Entry, at: Vector2, scale: float, selected: bool) -> void:
	if entry.icon != null:
		var icon_size := Vector2.ONE * 28.0 * scale
		var rect := Rect2(at - icon_size * 0.5 - Vector2(0, 9) * scale, icon_size)
		_ink.draw_texture_rect(entry.icon, rect, false)
		if selected:
			_ink.draw_arc(rect.get_center(), 11.5 * scale, 0.0, TAU, 64, GOLD, scale)
	_text(at + Vector2(0, 11) * scale, entry.title, 11.0 * scale, GOLD if selected else OFFWHITE)


func _sector(
	center: Vector2,
	scale: float,
	inside: float,
	outside: float,
	angle: float,
	span: float,
	gap: float,
	color: Color
) -> void:
	var points := PackedVector2Array()
	for radius: float in [outside, inside]:
		var trim := asin(gap / radius)
		var start := angle - span * 0.5 + trim
		var end := angle + span * 0.5 - trim
		var samples := maxi(2, ceili(rad_to_deg(end - start) / 2.0))
		for i in range(samples + 1):
			var t := float(i) / samples
			if radius == inside:
				t = 1.0 - t
			points.append(center + Vector2.from_angle(lerpf(start, end, t)) * radius * scale)
	_ink.draw_colored_polygon(points, color)


func _text(center: Vector2, value: String, size: float, color: Color) -> void:
	var px := maxi(1, roundi(size))
	var width := PIXEL_FONT.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var baseline := (PIXEL_FONT.get_ascent(px) - PIXEL_FONT.get_descent(px)) * 0.5
	_ink.draw_string(
		PIXEL_FONT,
		center + Vector2(-width * 0.5, baseline),
		value,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		px,
		color
	)


func _draw_explanation(center: Vector2, scale: float) -> void:
	var entry := option_entry(highlighted)
	var width := minf(104.0 * scale, center.x - 115.0 * scale)
	var panel_at := Vector2((center.x - OUTER * scale - width) * 0.5, center.y - 30.0 * scale)
	var inset := 8.0 * scale
	var text_width := width - inset * 2.0
	var title_px := maxi(1, roundi(11.0 * scale))
	var body_px := maxi(1, roundi(8.0 * scale))
	var body_height := (
		PIXEL_FONT
		. get_multiline_string_size(
			entry.description, HORIZONTAL_ALIGNMENT_LEFT, text_width, body_px
		)
		. y
	)
	var cost_items := explanation_cost_items()
	var cost_height := (
		0.0 if cost_items.is_empty() else PIXEL_FONT.get_height(body_px) + 2.0 * scale
	)
	var height := (
		inset * 2.0 + PIXEL_FONT.get_height(title_px) + 3.0 * scale + cost_height + body_height
	)
	var frame := Rect2(panel_at, Vector2(width, height))
	_ink.draw_rect(Rect2(panel_at + Vector2(2, 3) * scale, frame.size), SHADOW)
	_ink.draw_rect(frame, INK)
	_ink.draw_rect(frame.grow(-scale), SAGE, false, maxf(0.7 * scale, 0.5))
	_ink.draw_rect(
		Rect2(panel_at + Vector2.ONE * scale, Vector2(1.5 * scale, height - 2.0 * scale)),
		Color("#B58842")
	)
	var text_at := panel_at + Vector2.ONE * inset
	_ink.draw_string(
		PIXEL_FONT,
		text_at + Vector2(0, PIXEL_FONT.get_ascent(title_px)),
		entry.title,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		title_px,
		GOLD
	)
	text_at.y += PIXEL_FONT.get_height(title_px) + 3.0 * scale
	text_at.y += PIXEL_FONT.get_ascent(body_px)
	if cost_height > 0.0:
		_draw_cost_items(cost_items, text_at, body_px, scale)
		text_at.y += cost_height
	_ink.draw_multiline_string(
		PIXEL_FONT,
		text_at,
		entry.description,
		HORIZONTAL_ALIGNMENT_LEFT,
		text_width,
		body_px,
		-1,
		OFFWHITE
	)


func _draw_cost_items(items: Array[Dictionary], baseline: Vector2, px: int, scale: float) -> void:
	var icon_size := 9.0 * scale
	var icon_y := (
		baseline.y - PIXEL_FONT.get_ascent(px) + (PIXEL_FONT.get_height(px) - icon_size) * 0.5
	)
	for item in items:
		_ink.draw_texture_rect(item.icon, Rect2(baseline.x, icon_y, icon_size, icon_size), false)
		baseline.x += icon_size + 2.0 * scale
		var amount := str(item.amount)
		_ink.draw_string(
			PIXEL_FONT, baseline, amount, HORIZONTAL_ALIGNMENT_LEFT, -1, px, item.color
		)
		baseline.x += (
			PIXEL_FONT.get_string_size(amount, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + 6.0 * scale
		)


func _refresh() -> void:
	if _hint_ink != null and visible:
		_ink.queue_redraw()
		_hint_ink.queue_redraw()
