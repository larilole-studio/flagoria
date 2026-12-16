class_name AssetStudio
extends PanelContainer

signal close_requested

const HERO_SHEET := preload("res://art/hero/sheets/flagbearer_sheet.png")
const BOMB_POT := preload("res://art/items/bomb/pot_idle.png")
const SWORD_PREVIEW_DIAMETER := 68.0
const MOB_LABELS := {
	MobCatalog.SLIME: "Slime",
	MobCatalog.CRAB: "Crab",
	MobCatalog.PIGLET: "Piglet",
	MobCatalog.SPITTER: "Spitter",
	MobCatalog.SOLDIER: "Soldier",
	MobCatalog.TRADER: "Trader",
}

var _assets: Array[Dictionary] = []
var _direction := 0
var _mob_frame := AtlasTexture.new()

@onready var filter: LineEdit = $Margin/Rows/Body/Browser/Filter
@onready var assets: ItemList = $Margin/Rows/Body/Browser/Assets
@onready var preview_title: Label = $Margin/Rows/Body/Preview/Name
@onready var preview: TextureRect = $Margin/Rows/Body/Preview/Stage/Sprite

@onready var stage: Panel = $Margin/Rows/Body/Preview/Stage
@onready var hero = $Margin/Rows/Body/Preview/Stage/Hero
@onready var directions: HBoxContainer = $Margin/Rows/Body/Preview/Directions
@onready var timeline = $Margin/Rows/Timeline
@onready var mob_controls = $Margin/Rows/Body/MobControls


func _ready() -> void:
	_assets.append(
		{"label": "Hero sword", "image": _frame(HERO_SHEET, Vector2i.ZERO), "sword": true}
	)
	for mob: String in MOB_LABELS:
		var sheet := MobCatalog.sheet(mob)
		var image := (
			sheet
			if mob == MobCatalog.TRADER
			else _frame(sheet, MobCatalog.frame("idle", MobCatalog.DOWN, 0.0))
		)
		_assets.append({"label": MOB_LABELS[mob], "image": image, "mob": mob})
	_assets.append({"label": "Bomb throw", "image": BOMB_POT})
	filter.text_changed.connect(_populate)
	assets.item_selected.connect(_select)
	$Margin/Rows/Header/Back.pressed.connect(func() -> void: close_requested.emit())

	stage.resized.connect(_fit_sword_preview)
	for index in directions.get_child_count():
		var button := directions.get_child(index) as Button
		button.pressed.connect(_preview_direction.bind(index))
	timeline.scrubbed.connect(_scrub)
	mob_controls.duration_changed.connect(timeline.configure)
	mob_controls.pose_changed.connect(_set_mob_frame)
	_populate("")


func focus_filter() -> void:
	filter.grab_focus()


func _populate(query: String) -> void:
	assets.clear()
	var search := query.strip_edges()
	for asset in _assets:
		var label: String = asset.label
		if not search.is_empty() and not label.containsn(search):
			continue
		var index := assets.add_item(label, asset.image)
		assets.set_item_metadata(index, asset)
	if assets.item_count == 0:
		preview_title.text = "No matching assets"
		preview.texture = null
		_show_preview(false, "")
		return
	assets.select(0)
	_select(0)


func _select(index: int) -> void:
	preview_title.text = assets.get_item_text(index)
	var asset: Dictionary = assets.get_item_metadata(index)
	preview.texture = asset.image
	_show_preview(asset.get("sword", false), asset.get("mob", ""))


func _show_preview(sword: bool, mob: String) -> void:
	var animated_mob := not mob.is_empty() and mob != MobCatalog.TRADER
	hero.visible = sword
	directions.visible = sword
	mob_controls.visible = animated_mob
	timeline.visible = sword or animated_mob
	preview.visible = not sword
	preview.modulate = Color.WHITE
	if sword:
		_preview_direction(_direction)
	elif animated_mob:
		_mob_frame.atlas = MobCatalog.sheet(mob)
		preview.texture = _mob_frame
		mob_controls.show_mob(mob)


func _scrub(seconds: float) -> void:
	if hero.visible:
		hero.scrub(seconds)
	elif mob_controls.visible:
		mob_controls.scrub(seconds)


func _set_mob_frame(cell: Vector2i, tint: Color) -> void:
	var extent := Vector2i.ONE * MobCatalog.FRAME_SIZE
	_mob_frame.region = Rect2i(cell * extent, extent)
	preview.modulate = tint


func _preview_direction(index: int) -> void:
	_direction = index
	timeline.configure(hero.select_direction(index))


func _fit_sword_preview() -> void:
	hero.position = stage.size * 0.5
	var available := minf(stage.size.x, stage.size.y)
	hero.scale = Vector2.ONE * minf(4.0, available / SWORD_PREVIEW_DIAMETER)


func _frame(sheet: Texture2D, cell: Vector2i) -> AtlasTexture:
	var atlas := AtlasTexture.new()
	atlas.atlas = sheet
	var frame_size := Vector2i.ONE * MobCatalog.FRAME_SIZE
	atlas.region = Rect2i(cell * frame_size, frame_size)
	return atlas
