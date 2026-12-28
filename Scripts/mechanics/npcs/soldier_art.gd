extends RefCounted
## Existing formation sprites and the exact member count shown under them.

const BLUE := {
	1: preload("res://art/soldiers/soldier_sheet.png"),
	5: preload("res://art/soldiers/squad_5.png"),
	20: preload("res://art/soldiers/company_20.png"),
}
const ARMOURED := {
	1: preload("res://art/soldiers/soldier_sheet_armoured.png"),
	5: preload("res://art/soldiers/squad_5_armoured.png"),
	20: preload("res://art/soldiers/company_20_armoured.png"),
}
# Visible idle bounds relative to the formation origin, including the art offsets.
const STANDING_BODY_RECTS := {
	1: Rect2(-8, -14, 16, 15),
	SoldierFormations.SQUAD: Rect2(-13, -16, 26, 28),
	SoldierFormations.COMPANY: Rect2(-18, -30, 37, 40),
}


static func body_rect(members: int) -> Rect2:
	return STANDING_BODY_RECTS[_art_size(members)]


static func texture(members: int, armoured: bool) -> Texture2D:
	return (ARMOURED if armoured else BLUE)[_art_size(members)]


static func apply(
	unit: Node2D, sprite: Sprite2D, shadow: Node2D, members: int, armoured: bool
) -> void:
	var size := _art_size(members)
	var shadow_width := body_rect(members).size.x / 16.0
	shadow.scale = Vector2(shadow_width, minf(shadow_width, 1.7))
	sprite.texture = texture(members, armoured)
	sprite.frame_coords = Vector2i.ZERO
	sprite.hframes = 9 if size == 1 else 3
	sprite.vframes = 4 if size == 1 else 1
	match size:
		SoldierFormations.SQUAD:
			sprite.position.y = -2
		SoldierFormations.COMPANY:
			sprite.position.y = -8
		_:
			sprite.position.y = -7
	if size != members:
		# The stock squad and company frames have their counts painted into the bottom rows.
		var sheet_size := sprite.texture.get_size()
		var body_height := 21.0 if size == SoldierFormations.SQUAD else 33.0
		sprite.region_enabled = true
		sprite.region_rect = Rect2(0, 0, sheet_size.x, body_height)
		sprite.position.y -= (sheet_size.y - body_height) / 2.0
		unit.add_child(_badge(members, sprite.position.y + body_height / 2.0))


static func _art_size(members: int) -> int:
	if members == 1:
		return 1
	return SoldierFormations.SQUAD if members <= 10 else SoldierFormations.COMPANY


static func _badge(members: int, y: float) -> Label:
	var badge := Label.new()
	badge.text = str(members)
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_theme_font_override("font", RadialMenu.PIXEL_FONT)
	badge.add_theme_font_size_override("font_size", 8)
	badge.add_theme_color_override("font_color", RadialMenu.GOLD)
	badge.add_theme_color_override("font_outline_color", RadialMenu.INK)
	badge.add_theme_constant_override("outline_size", 3)
	badge.position = Vector2(-14, y)
	badge.size.x = 28
	return badge
