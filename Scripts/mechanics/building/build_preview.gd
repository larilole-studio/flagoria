class_name BuildPreview
extends RefCounted

const StructureArt := preload("res://Scripts/mechanics/structures/structure_art.gd")

const VALID_TINT := Color(0.2, 0.85, 0.3, 0.42)
const INVALID_TINT := Color(0.92, 0.22, 0.18, 0.48)
const COST_COLOR := Color(0.98, 0.95, 0.88, 1.0)
const REASON_COLOR := Color(1.0, 0.75, 0.55, 1.0)


static func draw_cells(
	canvas: Node2D,
	interaction: Interaction,
	cells: Array[Vector2i],
	cell_ok: Array[bool],
	outlined := false
) -> void:
	var map: TileMap = interaction.world_map
	var half := Vector2(map.tile_set.tile_size) * map.global_scale / 2.0
	for i in cells.size():
		var center := canvas.to_local(interaction.cell_center(cells[i]))
		var rect := Rect2(center - half, half * 2.0)
		var tint := VALID_TINT if cell_ok[i] else INVALID_TINT
		canvas.draw_rect(rect, tint)
		if outlined:
			var edge := tint.lerp(Color.WHITE, 0.4)
			canvas.draw_rect(rect.grow(-0.5), Color(edge, 0.95), false, 1.0)


static func draw_label(canvas: Node2D, point: Vector2, text: String, refused: bool) -> void:
	if text.is_empty():
		return
	var font := ThemeDB.fallback_font
	const FONT_SIZE := 13
	var anchor := canvas.to_local(point) + Vector2(10, -8)
	var visible := (
		canvas.get_global_transform_with_canvas().affine_inverse() * canvas.get_viewport_rect()
	)
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
	anchor.x = clampf(
		anchor.x, visible.position.x + 4, maxf(visible.position.x + 4, visible.end.x - width - 4)
	)
	anchor.y = clampf(anchor.y, visible.position.y + FONT_SIZE, visible.end.y - 4)
	canvas.draw_string_outline(
		font, anchor, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, 3, Color(0.15, 0.10, 0.20)
	)
	canvas.draw_string(
		font,
		anchor,
		text,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		FONT_SIZE,
		REASON_COLOR if refused else COST_COLOR
	)


static func show_refusal(
	interaction: Interaction, kind: StringName, cell: Vector2i, reason: String
) -> void:
	var build := interaction.build
	if BuildToolRow.placement_kind(build.tool) != kind:
		return
	build.clear_preview()
	build.cells.assign([cell])
	build.cell_ok.assign([false])
	build.reasons.assign([reason])
	build.cost_viewport = interaction.get_canvas_transform() * interaction.cell_center(cell)


static func update_tap_target(
	interaction: Interaction, inventory: Inventory, remover: ConstructionRemover, cell: Vector2i
) -> void:
	var build := interaction.build
	var peer_id := interaction.multiplayer.get_unique_id()
	var why: String
	build.reasons.clear()
	if build.tool == BuildPlacement.Tool.WALL_UPGRADE:
		var state: Dictionary = interaction.world_map.wall_state(cell)
		why = BuildCosts.wall_upgrade_refusal(state, peer_id, BuildCosts.balance(inventory))
		if not interaction.in_reach(cell):
			why = "out of reach"
		build.cells.assign([cell])
		build.cell_ok.assign([why.is_empty()])
		build.price = BuildCosts.WALL_UPGRADE_PRICE
	else:
		var target := remover.target_at(cell, peer_id)
		build.cells = target["cells"]
		build.cell_ok.resize(build.cells.size())
		build.cell_ok.fill(false)
		why = target["reason"]
		if why.is_empty() and not interaction.in_reach(cell):
			why = "out of reach"
		build.price = target["refund"] if why.is_empty() else Vector2i.ZERO
	if not why.is_empty():
		build.reasons.append(why)


static func draw_footprint(
	canvas: Node2D,
	interaction: Interaction,
	top_left: Vector2i,
	anchor: Vector2i,
	tool: BuildPlacement.Tool,
	turns: int,
	placer: ConstructionPlacer
) -> void:
	var map: TileMap = interaction.world_map
	var transform := canvas.global_transform.affine_inverse() * map.global_transform
	var build_kind := BuildToolRow.footprint_kind(tool)
	var name := String(BuildCosts.NAMED_STRUCTURES.get(build_kind, ""))
	if DefenseStats.TYPES.has(name):
		var owner := interaction.multiplayer.get_unique_id()
		canvas.draw_set_transform_matrix(transform)
		canvas.draw_texture(
			StructureArt.tower_texture(owner),
			StructureArt.tower_position(map, top_left),
			Color(StructureArt.tower_tint(name), 0.55)
		)
		canvas.draw_set_transform_matrix(Transform2D.IDENTITY)
	var radius := firing_range(interaction)
	if radius > 0.0:
		var flag: Variant = placer.flag_for(build_kind, anchor, turns)
		if flag is Vector2i:
			TowerGuns.draw_range(canvas, canvas.to_local(interaction.cell_center(flag)), radius)
	var is_mine := tool == BuildPlacement.Tool.MINE
	if not is_mine and tool != BuildPlacement.Tool.SAWMILL:
		var mark := canvas.to_local(interaction.cell_center(anchor))
		FootprintOrientation.draw_at(canvas, mark, turns)
		return
	var position := (
		MineCart.footprint_position(map, top_left, turns)
		if is_mine
		else map.map_to_local(top_left + Vector2i.ONE)
	)
	transform = transform.translated_local(position)
	canvas.draw_set_transform_matrix(transform.rotated_local(FootprintOrientation.angle_rad(turns)))
	var still := MineCart.parked_texture() if is_mine else SawmillAnim.idle_texture()
	var center := MineCart.FOOTPRINT_CENTER if is_mine else SawmillAnim.FOOTPRINT_CENTER
	canvas.draw_texture(still, -center, Color(1, 1, 1, 0.8))
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)


static func firing_range(interaction: Interaction) -> float:
	if interaction.build.cells.is_empty():
		return 0.0
	var tool := interaction.build.tool
	var kind := BuildToolRow.footprint_kind(tool)
	if kind not in [BuildCosts.TOWER, BuildCosts.BALLISTA, BuildCosts.GUARD_POST]:
		return 0.0
	var guns := interaction.get_node_or_null("../TowerGuns") as TowerGuns
	return guns.firing_range(BuildCosts.NAMED_STRUCTURES[kind]) if guns != null else 0.0
