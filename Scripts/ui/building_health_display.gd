extends Node2D
## Draws damage from the placement health projection.

const CRACKS := preload("res://art/soldiers/cracks_sheet.png")
const StructureArt := preload("res://Scripts/mechanics/structures/structure_art.gd")
const CRACK_CELL := Vector2(16, 16)
const BAR_SIZE := Vector2(24, 3)
const BAR_INK := Color("#2a2238")
const BAR_TRACK := Color("#3d3a5c")
const BAR_BLUE := Color("#3b6fe0")
const BAR_RED := Color("#e04a4a")
const BAR_NEUTRAL := Color("#8e97a3")

@onready var _map: TileMap = $"../../worldMap"
@onready var _health := get_parent() as BuildingHealth


func _ready() -> void:
	texture_filter = TEXTURE_FILTER_NEAREST
	_map._structures.health_display_changed.connect(queue_redraw)
	_map.ground_changed.connect(func(_bounds: Rect2i) -> void: queue_redraw())
	Tuning.events.changed.connect(_on_tuning_changed)


func _on_tuning_changed(key: StringName) -> void:
	if key.begins_with("building_hp."):
		queue_redraw()


func _draw() -> void:
	for entry in _health.damage_display_entries():
		_draw_damage(entry, entry["fraction"])


func _draw_damage(entry: Dictionary, fraction: float) -> void:
	var anchor: Vector2i = entry["anchor"]
	var bounds := Rect2i(anchor, Vector2i.ONE)
	var cells: Array[Vector2i] = entry["cells"]
	for cell in cells:
		bounds = bounds.merge(Rect2i(cell, Vector2i.ONE))
	var is_roofed_tower: bool = entry["name"] == StructureArt.TOWER
	if fraction <= 0.5:
		for cell in cells:
			# Place the cracks across the stone facade at the foot of the tower.
			if is_roofed_tower and (cell.y != bounds.end.y - 1 or cell.x == bounds.end.x - 1):
				continue
			if _map.get_cell_source_id(1, cell) != -1:
				_draw_crack(cell, bounds.position, fraction <= 0.25)
	var top := _centre(bounds.position) + _centre(Vector2i(bounds.end.x - 1, bounds.position.y))
	var at := (top / 2.0 - Vector2(BAR_SIZE.x / 2.0, 12.0)).round()
	if is_roofed_tower:
		at.y -= StructureArt.TOWER_ELEVATION + 2.0
	var owner: int = entry["owner"]
	var colour := BAR_BLUE if owner == 1 else BAR_RED
	if owner <= StructurePlacer.OWNER_NEUTRAL:
		colour = BAR_NEUTRAL
	draw_rect(Rect2(at, BAR_SIZE), BAR_INK)
	draw_rect(Rect2(at + Vector2.ONE, Vector2(22, 1)), BAR_TRACK)
	draw_rect(Rect2(at + Vector2.ONE, Vector2(floorf(22 * fraction), 1)), colour)


func _draw_crack(cell: Vector2i, top_left: Vector2i, heavy: bool) -> void:
	var offset := cell - top_left
	var frame_offset := 48.0 if heavy else 0.0
	var source := Vector2((offset.x % 3) * 16.0 + frame_offset, (offset.y % 2) * 16.0)
	var at := (_centre(cell) - CRACK_CELL * 0.5).round()
	draw_texture_rect_region(CRACKS, Rect2(at, CRACK_CELL), Rect2(source, CRACK_CELL))


func _centre(cell: Vector2i) -> Vector2:
	return to_local(_map.to_global(_map.map_to_local(cell)))
