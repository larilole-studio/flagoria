extends Node2D
## Owner cloth and a pixel emblem shared by heroes and soldier formations.

const BADGE_NAME := "OwnerBadge"
const RED_ARMOUR := {
	preload("res://art/soldiers/soldier_sheet_armoured.png"):
	preload("res://art/soldiers/soldier_sheet_armoured_red.png"),
	preload("res://art/soldiers/squad_5_armoured.png"):
	preload("res://art/soldiers/squad_5_armoured_red.png"),
	preload("res://art/soldiers/company_20_armoured.png"):
	preload("res://art/soldiers/company_20_armoured_red.png"),
}

static var _cloth_textures: Dictionary[Texture2D, Dictionary] = {}
static var _badge_material: CanvasItemMaterial

var _owner: int
var _source_sprites: Dictionary[Sprite2D, Texture2D] = {}
var _source_dark: Color
var _source_base: Color
var _mask := 0
var _cloth: Color
var _ink: Color


func _ready() -> void:
	if _badge_material == null:
		_badge_material = CanvasItemMaterial.new()
		_badge_material.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = _badge_material


static func for_soldier(sprite: Sprite2D, owner: int, top: float) -> void:
	var badge := new()
	badge.name = BADGE_NAME
	badge.position.y = top - sprite.position.y - 11
	sprite.add_child(badge)
	var blue := PlayerAppearance.cloth("blue")
	badge.bind(owner, [sprite], blue[0], blue[1])


func bind(owner: int, sprites: Array[Sprite2D], source_dark: Color, source_base: Color) -> void:
	for sprite in sprites:
		_source_sprites[sprite] = sprite.texture
	_source_dark = source_dark
	_source_base = source_base
	var sessions := PlayerAppearance.sessions_for(self)
	if sessions != null:
		sessions.appearances_changed.connect(_refresh)
	set_owner_peer(owner)


func set_soldier_texture(sprite: Sprite2D, source: Texture2D) -> void:
	_source_sprites[sprite] = source
	_refresh()


func set_owner_peer(owner: int) -> void:
	_owner = owner
	_refresh()


func _refresh() -> void:
	var appearance := PlayerAppearance.for_node(self, _owner)
	var color: String = appearance.get("color", "red")
	for sprite in _source_sprites:
		sprite.texture = _cloth_texture(_source_sprites[sprite], color, _source_dark, _source_base)

	_mask = 0 if appearance.is_empty() else PlayerAppearance.emblem_mask(appearance["emblem"])
	visible = _mask > 0
	if not visible:
		return
	_cloth = PlayerAppearance.cloth(appearance["color"])[1]
	_ink = (
		Color("#252031") if _cloth.srgb_to_linear().get_luminance() > 0.30 else Color("#fff5db")
	)
	queue_redraw()


func _draw() -> void:
	var size_px := PlayerAppearance.GRID_SIZE
	var origin := Vector2(-4, 1)
	draw_rect(Rect2(origin, Vector2.ONE * (size_px + 2)), Color("#252031"))
	draw_rect(Rect2(origin + Vector2.ONE, Vector2.ONE * size_px), _cloth)
	for y in size_px:
		for x in size_px:
			if _mask & (1 << (y * size_px + x)):
				draw_rect(Rect2(origin + Vector2(x + 1, y + 1), Vector2.ONE), _ink)


static func _cloth_texture(
	source: Texture2D, color: String, source_dark: Color, source_base: Color
) -> Texture2D:
	if color == "red" and RED_ARMOUR.has(source):
		return RED_ARMOUR[source]
	var ramp := PlayerAppearance.cloth(color)
	if ramp[0] == source_dark and ramp[1] == source_base:
		return source
	if not _cloth_textures.has(source):
		_cloth_textures[source] = {}
	var variants := _cloth_textures[source]
	if not variants.has(color):
		var image := source.get_image()
		var replacements := {source_dark.to_rgba32(): ramp[0], source_base.to_rgba32(): ramp[1]}
		for y in image.get_height():
			for x in image.get_width():
				var pixel := image.get_pixel(x, y).to_rgba32()
				if replacements.has(pixel):
					image.set_pixel(x, y, replacements[pixel])
		variants[color] = ImageTexture.create_from_image(image)
	return variants[color]
