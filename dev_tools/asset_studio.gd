class_name AssetStudio
extends PanelContainer

signal close_requested

const ShadowEditor := preload("res://dev_tools/studio_shadows.gd")
const ProjectileStage := preload("res://dev_tools/studio_projectile_stage.gd")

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
var _source := ""
var _draft: Resource
var _shadow_editor: Control
var _tabs: TabBar
var _source_digests: Dictionary[String, String] = {}

@onready var save: Button = $Margin/Rows/Header/Save
@onready var save_status: Label = $Margin/Rows/SaveStatus
@onready var swing_duration: SpinBox = $Margin/Rows/Body/Preview/SwingDuration
@onready var filter: LineEdit = $Margin/Rows/Body/Browser/Filter
@onready var assets: ItemList = $Margin/Rows/Body/Browser/Assets
@onready var preview_title: Label = $Margin/Rows/Body/Preview/Name
@onready var preview: TextureRect = $Margin/Rows/Body/Preview/Stage/Sprite

@onready var stage: Panel = $Margin/Rows/Body/Preview/Stage
@onready var hero = $Margin/Rows/Body/Preview/Stage/Hero
@onready var directions: HBoxContainer = $Margin/Rows/Body/Preview/Directions
@onready var timeline = $Margin/Rows/Timeline
@onready var mob_controls = $Margin/Rows/Body/MobControls
@onready var projectile_stage: ProjectileStage = $Margin/Rows/Body/Preview/Stage/Projectile
@onready var projectile_controls = $Margin/Rows/Body/ProjectileControls


func _enter_tree() -> void:
	if StudioSourceSave.available():
		for path: String in StudioSourceSave.SOURCES:
			_source_digests[path] = FileAccess.get_sha256(path)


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
	_assets.append({"label": "Bomb throw", "image": BOMB_POT, "shot": ProjectileStage.Shot.BOMB})
	(
		_assets
		. append(
			{
				"label": "Spitter shot",
				"image":
				_frame(MobCatalog.sheet(MobCatalog.SPITTER), MobCatalog.frame("attack", 0, 0.0)),
				"shot": ProjectileStage.Shot.SPIT,
			}
		)
	)
	(
		_assets
		. append(
			{
				"label": "Tower bolt",
				"image": ImageTexture.create_from_image(DefenseSurveyArt.bolt_image(0)),
				"shot": ProjectileStage.Shot.BOLT,
			}
		)
	)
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
	projectile_controls.stage = projectile_stage
	projectile_controls.duration_changed.connect(timeline.configure)
	save.pressed.connect(_save_draft)
	swing_duration.value_changed.connect(_resize_swing)
	_populate("")
	if StudioSourceSave.available() and FileAccess.file_exists(ShadowEditor.ANCHORS):
		_tabs = TabBar.new()
		_tabs.name = "Tabs"
		_tabs.size_flags_horizontal = SIZE_EXPAND_FILL
		_tabs.add_tab("Animation")
		_tabs.add_tab("Shadows")
		var navigation := HBoxContainer.new()
		navigation.name = "Navigation"
		$Margin/Rows.add_child(navigation)
		$Margin/Rows.move_child(navigation, 1)
		navigation.add_child(_tabs)
		save_status.reparent(navigation)
		save_status.size_flags_horizontal = SIZE_EXPAND_FILL
		_tabs.tab_changed.connect(_switch_tab)


func focus_filter() -> void:
	if filter.is_visible_in_tree():
		filter.grab_focus()
	elif _tabs != null:
		_shadow_editor.reload_assets()
		_tabs.grab_focus()


func _switch_tab(index: int) -> void:
	var showing_shadows := index == 1
	if _shadow_editor == null and showing_shadows:
		_shadow_editor = ShadowEditor.new()
		_shadow_editor.name = "Shadows"
		_shadow_editor.size_flags_vertical = Control.SIZE_EXPAND_FILL
		$Margin/Rows.add_child(_shadow_editor)
	elif showing_shadows:
		_shadow_editor.reload_assets()
	if _shadow_editor != null:
		_shadow_editor.visible = showing_shadows
	$Margin/Rows/Body.visible = not showing_shadows
	timeline.visible = (
		not showing_shadows and (hero.visible or mob_controls.visible or projectile_stage.visible)
	)
	save.visible = not showing_shadows and _draft != null
	save_status.hide()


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
	_show_preview(asset.get("sword", false), asset.get("mob", ""), asset.get("shot", -1))


func _show_preview(sword: bool, mob: String, shot := -1) -> void:
	var animated_mob := not mob.is_empty() and mob != MobCatalog.TRADER
	hero.visible = sword
	directions.visible = sword
	mob_controls.visible = animated_mob
	var projectile := shot >= 0
	projectile_stage.visible = projectile
	projectile_controls.visible = projectile
	timeline.visible = sword or animated_mob or projectile
	preview.visible = not sword and not projectile
	preview.modulate = Color.WHITE
	swing_duration.visible = sword
	_set_source("", null)
	if sword:
		_preview_direction(_direction)
		_set_source(hero.source_path(), hero.draft)
	elif animated_mob:
		_mob_frame.atlas = MobCatalog.sheet(mob)
		preview.texture = _mob_frame
		mob_controls.show_mob(mob)
		_set_source(MobCatalog.TIMING.resource_path, mob_controls.draft)
	elif projectile:
		projectile_controls.show_shot(shot)
		_set_source(projectile_controls.source_path, projectile_controls.draft)


func _scrub(seconds: float) -> void:
	if hero.visible:
		hero.scrub(seconds)
	elif mob_controls.visible:
		mob_controls.scrub(seconds)
	elif projectile_stage.visible:
		projectile_stage.scrub(seconds)


func _set_mob_frame(cell: Vector2i, tint: Color) -> void:
	var extent := Vector2i.ONE * MobCatalog.FRAME_SIZE
	_mob_frame.region = Rect2i(cell * extent, extent)
	preview.modulate = tint


func _preview_direction(index: int) -> void:
	_direction = index
	var duration: float = hero.select_direction(index)
	swing_duration.set_value_no_signal(duration)
	timeline.configure(duration)


func _resize_swing(duration: float) -> void:
	hero.resize_swing(duration)
	_preview_direction(_direction)


func _set_source(path: String, draft: Resource) -> void:
	_source = path
	_draft = draft
	save.visible = draft != null and StudioSourceSave.available()
	save_status.hide()


func _save_draft() -> void:
	var error := StudioSourceSave.save(_source, _draft, _source_digests[_source])
	if not error.is_empty():
		save_status.text = error
		save_status.show()
		return
	var restored := ResourceLoader.load(_source, "", ResourceLoader.CACHE_MODE_IGNORE)
	if restored == null:
		save_status.text = "Source saved. Reload failed."
		save_status.show()
		return
	_draft = restored
	_source_digests[_source] = FileAccess.get_sha256(_source)
	if restored is AnimationLibrary:
		hero.reload_draft(restored)
		_preview_direction(_direction)
	elif restored is MobTiming:
		mob_controls.reload_draft(restored)
	else:
		projectile_controls.reload_draft(restored)
	save_status.text = "Saved and reloaded " + _source.get_file()
	save_status.show()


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
