class_name DefenseSurveyArt
extends RefCounted
## Pixel overlays shared by every defense. The stone shades come from the
## building trim and footing palette in StructureArt.

const STONE_DARK := Color("#565e72")
const STONE_LIGHT := Color("#b7b9c6")
const SILVER := Color("#e6e8ec")
const OUTLINE := Color("#363b50")
const SHAFT := Color("#a36b41")
const TICK_LENGTH := 3
const BOLT_HALF_SIZE := 10
const HEADING_STEP := TAU / 8.0

static var _rings: Dictionary[int, ImageTexture] = {}
static var _bolts: Dictionary[int, ImageTexture] = {}


static func draw_range(canvas: Node2D, centre: Vector2, radius: float) -> void:
	var pixels := roundi(radius)
	if pixels <= 0:
		return
	if not _rings.has(pixels):
		_rings[pixels] = ImageTexture.create_from_image(range_image(pixels))
	var centre_pixel := Vector2.ONE * (pixels + TICK_LENGTH)
	canvas.draw_texture(_rings[pixels], centre.round() - centre_pixel)


static func draw_bolt(canvas: Node2D, tip: Vector2, direction: Vector2) -> void:
	var heading := posmod(roundi(direction.angle() / HEADING_STEP), 8)
	if not _bolts.has(heading):
		_bolts[heading] = ImageTexture.create_from_image(bolt_image(heading))
	var centre_pixel := Vector2.ONE * BOLT_HALF_SIZE
	canvas.draw_texture(_bolts[heading], tip.round() - centre_pixel)


static func draw_impact(canvas: Node2D, tip: Vector2, progress: float) -> void:
	var centre := tip.round()
	var spread := 2.0 + floorf(progress * 5.0)
	for direction in [Vector2.UP, Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1), Vector2.LEFT]:
		var spark: Vector2 = centre + direction * spread
		canvas.draw_rect(Rect2(spark + Vector2(-1, 0), Vector2(3, 2)), OUTLINE)
		canvas.draw_rect(Rect2(spark, Vector2(1, 2)), SILVER)
	if progress < 0.5:
		canvas.draw_rect(Rect2(centre - Vector2.ONE, Vector2(3, 3)), SILVER)


static func range_image(radius: int) -> Image:
	var padding := radius + TICK_LENGTH
	var centre := Vector2i(padding, padding)
	var image := Image.create_empty(2 * padding + 1, 2 * padding + 1, false, Image.FORMAT_RGBA8)
	# The midpoint circle walks integer pixels and reflects each step into the
	# other octants. Alternating shades keep diagonal segments dithered too.
	var x := radius
	var y := 0
	var error := 1 - radius
	while x >= y:
		var shade := STONE_LIGHT if y % 2 == 0 else STONE_DARK
		for offset in [
			Vector2i(x, y),
			Vector2i(y, x),
			Vector2i(-y, x),
			Vector2i(-x, y),
			Vector2i(-x, -y),
			Vector2i(-y, -x),
			Vector2i(y, -x),
			Vector2i(x, -y),
		]:
			image.set_pixelv(centre + offset, shade)
		y += 1
		if error < 0:
			error += 2 * y + 1
		else:
			x -= 1
			error += 2 * (y - x) + 1
	for index in 8:
		var direction := Vector2.from_angle(index * HEADING_STEP)
		for step in range(-TICK_LENGTH, TICK_LENGTH + 1):
			var point := centre + Vector2i((direction * (radius + step)).round())
			image.set_pixelv(point, STONE_LIGHT if absi(step) < TICK_LENGTH else STONE_DARK)
	return image


static func bolt_image(heading: int) -> Image:
	var size := 2 * BOLT_HALF_SIZE + 1
	var image := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	var facing := Vector2.from_angle(heading * HEADING_STEP)
	var across := facing.orthogonal()
	var tip := Vector2i.ONE * BOLT_HALF_SIZE
	for distance in range(1, 9):
		var at := tip - Vector2i((facing * distance).round())
		for side in [-1, 1]:
			image.set_pixelv(at + Vector2i((across * side).round()), OUTLINE)
		image.set_pixelv(at, SHAFT if distance > 2 else STONE_LIGHT)
	for side in [-1, 1]:
		var shoulder := tip + Vector2i((across * side - facing).round())
		image.set_pixelv(shoulder, STONE_LIGHT)
	image.set_pixelv(tip, SILVER)
	return image
