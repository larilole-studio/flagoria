extends Button
## One action, drawn at the gate's projected position with a padded touch target.

const FACE_HEIGHT := 24.0
const INK := Color("#141B1B")
const SHORT_COST := Color("#FF636E")  # Virtual joystick palette.
const PIXEL_FONT := preload("res://art/Sprites/NinjaAdventure/HUD/Font/NormalFont.ttf")

var _soldier := AtlasTexture.new()
var _wood: Texture2D
var _stone: Texture2D
var _price := Vector2i(-1, -1)
var _reason := ""
var _reason_line := ""


func _ready() -> void:
	focus_mode = Control.FOCUS_NONE
	add_to_group(&"precise_hud_hit")
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_soldier.atlas = Soldier.FORMATION_BLUE[1]
	_soldier.region = Rect2(0, 0, 16, 16)
	_wood = RoundHudStyle.texture("log")
	_stone = RoundHudStyle.texture("stone")
	_style("normal", Color("#5F7160"))
	_style("hover", Color("#718471"))
	_style("pressed", Color("#345A52"))
	_style("disabled", Color("#4E5050"))


func present(price: Vector2i, reason: String) -> void:
	if price == _price and reason == _reason:
		return
	_price = price
	_reason = reason
	disabled = not reason.is_empty()
	accessibility_name = "Train, %d wood, %d stone" % [price.x, price.y]
	accessibility_description = reason
	_reason_line = reason
	match reason:
		BuildCosts.NOT_ENOUGH_WOOD, BuildCosts.NOT_ENOUGH_STONE, BuildCosts.NOT_ENOUGH_WOOD_AND_STONE:
			_reason_line = ""
	var main_width := 28.0 + maxf(26.0, _price_width())
	var reason_width := 14.0 + _width(_reason_line, 8)
	custom_minimum_size = Vector2(maxf(main_width, reason_width), RoundHudStyle.HIT)
	reset_size()
	queue_redraw()


func place_at(gate: Vector2, hero_pos: Vector2) -> void:
	var viewport_size := get_viewport_rect().size
	var chip_size := size
	var right := maxf(gate.x + 34.0, hero_pos.x + 16.0)
	var left := minf(gate.x - 34.0, hero_pos.x - 16.0) - chip_size.x
	var x := right if right + chip_size.x <= viewport_size.x - 4.0 else left
	var position_above_gate := Vector2(x, gate.y - 24.0)
	position = (
		position_above_gate.clamp(Vector2(4, 4), viewport_size - chip_size - Vector2(4, 4)).round()
	)


static func unavailable_reason(
	inventory: Inventory, cost: Vector2i, full: bool, in_range: bool
) -> String:
	if full:
		return "barracks full"
	if inventory == null:
		return "unavailable"
	var shortage := BuildCosts.shortage(BuildCosts.balance(inventory), cost)
	if not shortage.is_empty():
		return shortage
	return "" if in_range else "step closer"


func _style(state: String, color: Color) -> void:
	var frame := StyleBoxFlat.new()
	frame.bg_color = color
	frame.border_color = INK
	frame.set_border_width_all(1)
	frame.border_width_bottom = 2
	frame.set_expand_margin_all(-2)
	frame.expand_margin_top = (FACE_HEIGHT - RoundHudStyle.HIT) / 2.0
	frame.expand_margin_bottom = frame.expand_margin_top
	frame.anti_aliasing = false
	add_theme_stylebox_override(state, frame)


func _draw() -> void:
	if _price.x < 0:
		return
	var color := Color("#D2D2D2") if disabled else Color("#F2EAF1")
	var icon_color := Color("#999999") if disabled else Color.WHITE
	draw_texture_rect(_soldier, Rect2(5, 8, 16, 16), false, icon_color)
	var show_reason := not _reason_line.is_empty()
	_label(Vector2(23, 13 if show_reason else 15), "Train", 10, color)
	var y := 20.0 if show_reason else 24.0
	var wood_short := _reason in [BuildCosts.NOT_ENOUGH_WOOD, BuildCosts.NOT_ENOUGH_WOOD_AND_STONE]
	var stone_short := (
		_reason in [BuildCosts.NOT_ENOUGH_STONE, BuildCosts.NOT_ENOUGH_WOOD_AND_STONE]
	)
	var x := _draw_price(
		_wood, _price.x, Vector2(23, y), SHORT_COST if wood_short else color, icon_color
	)
	_draw_price(
		_stone, _price.y, Vector2(x + 3, y), SHORT_COST if stone_short else color, icon_color
	)
	if show_reason:
		_label(Vector2(7, 26), _reason_line, 8, color)


func _draw_price(icon: Texture2D, amount: int, at: Vector2, color: Color, tint: Color) -> float:
	draw_texture_rect(icon, Rect2(at + Vector2(0, -6), Vector2(8, 8)), false, tint)
	var digits := str(amount)
	_label(at + Vector2(9, 0), digits, 9, color)
	return at.x + 9.0 + _width(digits, 9)


func _price_width() -> float:
	return 21.0 + _width(str(_price.x), 9) + _width(str(_price.y), 9)


func _width(value: String, font_size: int) -> float:
	return ceilf(PIXEL_FONT.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x)


func _label(at: Vector2, value: String, font_size: int, color: Color) -> void:
	PIXEL_FONT.draw_string_outline(
		get_canvas_item(), at, value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 1, INK
	)
	draw_string(PIXEL_FONT, at, value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
