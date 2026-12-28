extends RefCounted
## Owner cloth textures, emblems and palette variants for structure sprites.

const CLOTH_SHADER := preload("res://art/structures/owner_cloth.gdshader")
const CASTLE_EMBLEM := Vector2(60, 73)

const BADGE_ROWS := [
	".IIIIIIII.",
	"ILLLLLLDDI",
	"ILLLLLLDDI",
	"ILLLLLLDDI",
	"ILLLLLLDDI",
	"ILLLLLLDDI",
	"ILLLLLLDDI",
	"ILLLLLLDDI",
	"ILI...IDDI",
	".I......I.",
]

static var _badge_textures: Dictionary[String, Texture2D] = {}
static var _cloth_materials: Dictionary[String, ShaderMaterial] = {}


class ClothEmblem:
	extends Node2D
	var mask: int
	var ink: Color

	func _draw() -> void:
		for y in PlayerAppearance.GRID_SIZE:
			for x in PlayerAppearance.GRID_SIZE:
				if mask & (1 << (y * PlayerAppearance.GRID_SIZE + x)):
					draw_rect(Rect2(x, y, 1, 1), ink)


static func update_badge(
	kind: String, appearance: Dictionary, sprite: Node2D, mount: Vector2, embedded := false
) -> void:
	var badge := sprite.get_node_or_null("TeamClothBadge") as Sprite2D
	var emblem := sprite.get_node_or_null("OwnerEmblem") as ClothEmblem
	if appearance.is_empty() or embedded:
		if badge != null:
			badge.hide()
	if appearance.is_empty():
		if emblem != null:
			emblem.hide()
		return
	if kind == "castle" or embedded:
		_update_emblem(sprite, CASTLE_EMBLEM if kind == "castle" else mount, appearance)
		return
	if emblem != null:
		emblem.hide()
	if badge == null:
		badge = Sprite2D.new()
		badge.name = "TeamClothBadge"
		badge.centered = false
		badge.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sprite.add_child(badge)
	badge.position = mount
	badge.texture = _badge_texture(appearance["color"])
	badge.show()
	_update_emblem(badge, Vector2.ONE, appearance)


static func _update_emblem(parent: Node2D, at: Vector2, appearance: Dictionary) -> void:
	var emblem := parent.get_node_or_null("OwnerEmblem") as ClothEmblem
	var mask := PlayerAppearance.emblem_mask(appearance["emblem"])
	if mask <= 0:
		if emblem != null:
			emblem.hide()
		return
	if emblem == null:
		emblem = ClothEmblem.new()
		emblem.name = "OwnerEmblem"
		emblem.position = at
		parent.add_child(emblem)
	emblem.mask = mask
	var ramp := PlayerAppearance.cloth(appearance["color"])
	var base: Color = ramp[1]
	emblem.ink = (
		Color("#252031") if base.srgb_to_linear().get_luminance() > 0.30 else Color("#fff5db")
	)
	emblem.show()
	emblem.queue_redraw()


static func _badge_texture(color: String) -> Texture2D:
	if not _badge_textures.has(color):
		var ramp := PlayerAppearance.cloth(color)
		var palette := {"I": Color("#2a2238"), "L": ramp[1], "D": ramp[0]}
		var image := Image.create_empty(10, BADGE_ROWS.size(), false, Image.FORMAT_RGBA8)
		for y in BADGE_ROWS.size():
			var row: String = BADGE_ROWS[y]
			for x in row.length():
				if row[x] in palette:
					image.set_pixel(x, y, palette[row[x]])
		_badge_textures[color] = ImageTexture.create_from_image(image)
	return _badge_textures[color]


static func material_for(color: String) -> ShaderMaterial:
	if color in ["blue", "red", ""]:
		return null
	if not _cloth_materials.has(color):
		var ramp := PlayerAppearance.cloth(color)
		var material := ShaderMaterial.new()
		material.shader = CLOTH_SHADER
		material.set_shader_parameter("cloth_dark", ramp[0])
		material.set_shader_parameter("cloth_base", ramp[1])
		_cloth_materials[color] = material
	return _cloth_materials[color]
