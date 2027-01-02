class_name WorldTooltip
extends PanelContainer
## Style C card in a HUD canvas. Call place_at() with the target in viewport coordinates.

const PAPER := Color("#f2eaf1")
const INK := Color("#141b1b")
const ACCENT := Color("#325651")
const SHORTAGE := Color("#8a3650")
const EDGE := 4.0
const TAIL_DEPTH := 8.0
const TAIL_HALF_WIDTH := 5.0
const TARGET_GAP := 4.0

static var _popup_theme: Theme

var _tail := PackedVector2Array()


func _ready() -> void:
	if _popup_theme == null:
		_popup_theme = _make_theme()
	theme = _popup_theme
	z_index = 5
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_to_group(&"world_tooltips")


func register_action(button: BaseButton) -> void:
	button.add_to_group(&"world_tooltip_actions")


func add_guide_action(heading: Container, open_guide: Callable) -> void:
	var help := Button.new()
	help.name = "GuideHelp"
	help.text = "?"
	help.accessibility_name = "Open Player Guide"
	help.custom_minimum_size = Vector2(24, 24)
	help.pressed.connect(open_guide)
	heading.add_child(help)
	register_action(help)


func place_at(target: Vector2, beside := false, avoid := Rect2()) -> void:
	if not is_inside_tree():
		return
	size = get_combined_minimum_size()
	var canvas_to_viewport := get_global_transform_with_canvas() * get_transform().affine_inverse()
	var viewport := get_viewport_rect()
	var viewport_to_canvas := canvas_to_viewport.affine_inverse()
	var area := (viewport_to_canvas * viewport).abs().grow(-EDGE)
	var anchor := (viewport_to_canvas * target).clamp(area.position, area.end)
	if beside and _place_beside(anchor, area):
		return
	var above := anchor.y - size.y - TAIL_DEPTH - TARGET_GAP
	var below := anchor.y + TAIL_DEPTH + TARGET_GAP
	var tail_down := above >= area.position.y or below + size.y > area.end.y
	var y := clampf(
		above if tail_down else below,
		area.position.y + (0.0 if tail_down else TAIL_DEPTH),
		area.end.y - size.y - (TAIL_DEPTH if tail_down else 0.0)
	)
	var x := clampf(anchor.x - size.x * 0.5, area.position.x, area.end.x - size.x)
	var alternate := below if tail_down else above
	if (
		avoid.has_area()
		and alternate >= area.position.y
		and alternate + size.y <= area.end.y
		and Rect2(Vector2(x, y), size).intersects(avoid)
		and not Rect2(Vector2(x, alternate), size).intersects(avoid)
	):
		tail_down = not tail_down
		y = alternate
	position = Vector2(x, y).round()
	var tip_x := anchor.x - position.x
	var base_x := clampf(tip_x, TAIL_HALF_WIDTH + 3.0, size.x - TAIL_HALF_WIDTH - 3.0)
	var base_y := size.y - 1.0 if tail_down else 1.0
	var tip_y := base_y + TAIL_DEPTH * (1.0 if tail_down else -1.0)
	var tail := PackedVector2Array(
		[
			Vector2(base_x - TAIL_HALF_WIDTH, base_y),
			Vector2(tip_x, tip_y),
			Vector2(base_x + TAIL_HALF_WIDTH, base_y)
		]
	)
	_set_tail(tail)


func _place_beside(anchor: Vector2, area: Rect2) -> bool:
	var gap := TAIL_DEPTH + TARGET_GAP + 10.0
	var right := anchor.x + gap
	var left := anchor.x - gap - size.x
	var on_right := right + size.x <= area.end.x
	if not on_right and left < area.position.x:
		return false
	position = (
		Vector2(
			right if on_right else left,
			clampf(anchor.y - size.y * 0.65, area.position.y, area.end.y - size.y)
		)
		. round()
	)
	var tip_y := anchor.y - position.y
	var base_y := clampf(tip_y, TAIL_HALF_WIDTH + 3.0, size.y - TAIL_HALF_WIDTH - 3.0)
	var base_x := 1.0 if on_right else size.x - 1.0
	var tip_x := base_x + TAIL_DEPTH * (-1.0 if on_right else 1.0)
	_set_tail(
		PackedVector2Array(
			[
				Vector2(base_x, base_y - TAIL_HALF_WIDTH),
				Vector2(tip_x, tip_y),
				Vector2(base_x, base_y + TAIL_HALF_WIDTH)
			]
		)
	)
	return true


func _set_tail(tail: PackedVector2Array) -> void:
	if _tail != tail:
		_tail = tail
		queue_redraw()


func _draw() -> void:
	if _tail.is_empty():
		return
	draw_colored_polygon(_tail, PAPER)
	draw_polyline(_tail, INK, 1.0)


static func _make_theme() -> Theme:
	var shared := Theme.new()
	const Menu := preload("res://art/ui/main_menu_theme.tres")
	shared.default_font = Menu.default_font
	shared.default_font_size = 10
	shared.set_stylebox("panel", "PanelContainer", _box(PAPER, 7, 6, 4))
	shared.set_color("font_color", "Label", INK)
	shared.set_color("default_color", "RichTextLabel", ACCENT)
	var separator := StyleBoxLine.new()
	separator.color = Color("#8d977f")
	shared.set_stylebox("separator", "HSeparator", separator)
	shared.set_constant("separation", "VBoxContainer", 3)
	shared.set_constant("separation", "HBoxContainer", 6)
	shared.set_font_size("font_size", "Button", 12)
	shared.set_stylebox("normal", "Button", _box(ACCENT, 6, 3))
	shared.set_stylebox("hover", "Button", _box(Color("#407168"), 6, 3))
	shared.set_stylebox("pressed", "Button", _box(INK, 6, 3))
	shared.set_stylebox("disabled", "Button", _box(Color("#8f8178"), 6, 3))
	shared.set_color("font_color", "Button", PAPER)
	shared.set_color("font_disabled_color", "Button", Color("#e5dcda"))
	return shared


static func _box(color: Color, inset_x: float, inset_y: float, corner := 0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = INK
	style.set_border_width_all(1)
	style.set_corner_radius_all(corner)
	style.anti_aliasing = false
	style.content_margin_left = inset_x
	style.content_margin_right = inset_x
	style.content_margin_top = inset_y
	style.content_margin_bottom = inset_y
	return style
