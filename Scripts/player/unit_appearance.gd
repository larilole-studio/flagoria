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
var _username: Label
var _emblem_x := -4.0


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


func bind(
	owner: int, sprites: Array[Sprite2D], source_dark: Color, source_base: Color, player := false
) -> void:
	for sprite in sprites:
		_source_sprites[sprite] = sprite.texture
	_source_dark = source_dark
	_source_base = source_base
	var sessions := PlayerAppearance.sessions_for(self)
	if sessions != null:
		sessions.appearances_changed.connect(_refresh)
	if player:
		_username = Label.new()
		_username.name = "Username"
		_username.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_username.use_parent_material = true
		_username.add_theme_font_size_override("font_size", 9)
		_username.add_theme_color_override("font_outline_color", Color("#252031"))
		_username.add_theme_constant_override("outline_size", 4)
		add_child(_username)
		if sessions != null:
			sessions.names_changed.connect(_refresh_name)
	set_owner_peer(owner)


func _refresh_name() -> void:
	var sessions := PlayerAppearance.sessions_for(self)
	_username.text = sessions.name_for(_owner) if sessions != null else ""
	_username.visible = not _username.text.is_empty()
	var name_size := _username.get_minimum_size() if _username.visible else Vector2.ZERO
	var icon_width := PlayerAppearance.GRID_SIZE + 2.0
	var prefix := icon_width + 3.0 if _mask > 0 else 0.0
	var left := -ceilf((name_size.x + prefix) / 2.0)
	_emblem_x = left if _username.visible else -4.0
	_username.position = Vector2(left + prefix, -floorf(name_size.y / 2.0) + 1.0)
	visible = _mask > 0 or _username.visible
	queue_redraw()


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
	var ramp := PlayerAppearance.cloth(color)
	_cloth = ramp[1]
	_ink = (
		Color("#252031") if _cloth.srgb_to_linear().get_luminance() > 0.30 else Color("#fff5db")
	)
	if _username != null:
		_username.add_theme_color_override("font_color", ramp[2])
		_refresh_name()
	else:
		visible = _mask > 0
		queue_redraw()


func _draw() -> void:
	if _mask <= 0:
		return
	var size_px := PlayerAppearance.GRID_SIZE
	var origin := Vector2(_emblem_x, -3 if _username != null else 1)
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
