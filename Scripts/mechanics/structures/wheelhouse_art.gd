extends RefCounted

const FRAME_SIZE := Vector2i(80, 56)
const PAD := Vector2(4, 16)

static var _frames: Dictionary[String, SpriteFrames] = {}


static func remember_base(path: String, frames: SpriteFrames) -> void:
	_frames[path] = frames


static func apply_tier(kind: String, sprite: AnimatedSprite2D, tier: int) -> String:
	var mine := kind == "mine"
	var source := MineCart.SHEET if mine else SawmillAnim.SHEET
	var path := source.resource_path
	if tier > 1:
		path = "res://art/structures/%s_wheelhouse_%d.png" % [kind, tier]
		if not _frames.has(path):
			var sheet := load(path) as Texture2D
			var frames := SpriteFrames.new()
			for index in sprite.sprite_frames.get_frame_count(&"default"):
				var cell := AtlasTexture.new()
				cell.atlas = sheet
				cell.region = Rect2i(Vector2i(FRAME_SIZE.x * index, 0), FRAME_SIZE)
				frames.add_frame(&"default", cell)
			_frames[path] = frames
	var frames := _frames[path]
	frames.set_animation_speed(&"default", sprite.sprite_frames.get_animation_speed(&"default"))
	var frame := sprite.frame
	var progress := sprite.frame_progress
	var playing := sprite.is_playing()
	sprite.sprite_frames = frames
	if playing:
		sprite.play()
	sprite.set_frame_and_progress(frame, progress)
	var origin := MineCart.FOOTPRINT_CENTER if mine else SawmillAnim.FOOTPRINT_CENTER
	sprite.offset = -origin if tier == 1 else -origin - PAD
	return path
