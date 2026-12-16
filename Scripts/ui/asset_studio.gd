class_name AssetStudio
extends PanelContainer

signal close_requested

const HERO_SHEET := preload("res://art/hero/sheets/flagbearer_sheet.png")
const BOMB_POT := preload("res://art/items/bomb/pot_idle.png")
const MOB_LABELS := {
	MobCatalog.SLIME: "Slime",
	MobCatalog.CRAB: "Crab",
	MobCatalog.PIGLET: "Piglet",
	MobCatalog.SPITTER: "Spitter",
	MobCatalog.SOLDIER: "Soldier",
	MobCatalog.TRADER: "Trader",
}

var _assets: Array[Dictionary] = []

@onready var filter: LineEdit = $Margin/Rows/Body/Browser/Filter
@onready var assets: ItemList = $Margin/Rows/Body/Browser/Assets
@onready var preview_title: Label = $Margin/Rows/Body/Preview/Name
@onready var preview: TextureRect = $Margin/Rows/Body/Preview/Stage/Sprite


func _ready() -> void:
	_assets.append({"label": "Hero sword", "image": _frame(HERO_SHEET, Vector2i.ZERO)})
	for mob: String in MOB_LABELS:
		var sheet := MobCatalog.sheet(mob)
		var image := (
			sheet
			if mob == MobCatalog.TRADER
			else _frame(sheet, MobCatalog.frame("idle", MobCatalog.DOWN, 0.0))
		)
		_assets.append({"label": MOB_LABELS[mob], "image": image})
	_assets.append({"label": "Bomb throw", "image": BOMB_POT})
	filter.text_changed.connect(_populate)
	assets.item_selected.connect(_select)
	$Margin/Rows/Header/Back.pressed.connect(func() -> void: close_requested.emit())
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
		assets.set_item_metadata(index, asset.image)
	if assets.item_count == 0:
		preview_title.text = "No matching assets"
		preview.texture = null
		return
	assets.select(0)
	_select(0)


func _select(index: int) -> void:
	preview_title.text = assets.get_item_text(index)
	preview.texture = assets.get_item_metadata(index)


func _frame(sheet: Texture2D, cell: Vector2i) -> AtlasTexture:
	var atlas := AtlasTexture.new()
	atlas.atlas = sheet
	var frame_size := Vector2i.ONE * MobCatalog.FRAME_SIZE
	atlas.region = Rect2i(cell * frame_size, frame_size)
	return atlas
