class_name BuildPreview
extends RefCounted

const ResourceAmounts := preload("res://Scripts/ui/resource_amounts.gd")
const StructureArt := preload("res://Scripts/mechanics/structures/structure_art.gd")

const VALID_TINT := Color(0.2, 0.85, 0.3, 0.42)
const INVALID_TINT := Color(0.92, 0.22, 0.18, 0.48)
var popup: WorldTooltip
var action: Button
var _title: Label
var _details: RichTextLabel


func setup(
	hud: CanvasLayer,
	popup_name: String,
	action_name: String,
	action_text: String,
	pressed: Callable
) -> void:
	popup = WorldTooltip.new()
	popup.name = popup_name
	popup.hide()
	hud.add_child(popup)
	popup.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var rows := VBoxContainer.new()
	rows.name = "Actions"
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	popup.add_child(rows)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 13)
	rows.add_child(_title)
	var separator := HSeparator.new()
	separator.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_child(separator)
	_details = ResourceAmounts.resource_line(10)
	_details.name = "Details"
	_details.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_details.custom_minimum_size.x = 124
	rows.add_child(_details)
	action = Button.new()
	action.name = action_name
	action.text = action_text
	action.focus_mode = Control.FOCUS_NONE
	action.custom_minimum_size.y = RoundHudStyle.HIT
	action.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	action.add_to_group(&"precise_hud_hit")
	action.pressed.connect(pressed)
	rows.add_child(action)
	popup.register_action(action)


func present(title: String, parts: Array, target: Vector2, refused := false) -> void:
	_title.text = title
	_details.visible = not parts.is_empty()
	if _details.visible:
		var color := WorldTooltip.SHORTAGE if refused else WorldTooltip.ACCENT
		if _details.get_theme_color("default_color") != color:
			_details.add_theme_color_override("default_color", color)
		ResourceAmounts.set_resource_line(_details, parts)
	popup.place_at(target)


func show_placement(build: BuildPlacement, interaction: Interaction) -> void:
	var canvas := interaction.get_canvas_transform()
	var target := canvas * interaction.cell_center(build.cost_cell)
	var refused := not build.reasons.is_empty()
	var tool := build.tool
	if (
		BuildToolRow.is_footprint(tool)
		and not BuildToolRow.can_rotate(tool)
		and not build.cells.is_empty()
	):
		var map := interaction.world_map
		var local_anchor := map.map_to_local(build.cost_cell)
		var top_left: Vector2i = build.cells[0]
		local_anchor.y = (
			StructureArt.castle_position(map, top_left).y
			if tool == BuildPlacement.Tool.CASTLE
			else map.map_to_local(top_left).y - map.tile_set.tile_size.y / 2.0
		)
		target = canvas * map.to_global(local_anchor)
	var verb := "Can't place" if refused else "Place"
	var title := "%s %s" % [verb, BuildToolRow.tip(tool).to_lower()]
	present(title, label_parts(build), target, refused)


func show_demolition(build: BuildPlacement, interaction: Interaction, has_target: bool) -> void:
	var canvas := interaction.get_canvas_transform()
	if has_target:
		var refused := not build.reasons.is_empty()
		var title := "Can't demolish" if refused else "Refund"
		present(
			title, label_parts(build), canvas * interaction.cell_center(build.cost_cell), refused
		)
	else:
		present("Demolish", ["Tap an owned building"], canvas * interaction.player.global_position)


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


static func label_parts(build: BuildPlacement) -> Array:
	if build.tool == BuildPlacement.Tool.WALL and not build.wall.refusal.is_empty():
		return _refusal_label(build, build.wall.refusal)
	if build.tool == BuildPlacement.Tool.DEMOLISH and build.reasons.is_empty():
		return ResourceAmounts.resource_price(build.price, "+")
	var parts := ResourceAmounts.resource_price(build.price) if build.price != Vector2i.ZERO else []
	if not parts.is_empty() and not build.reasons.is_empty():
		parts.append(" — ")
	for i in build.reasons.size():
		if i > 0:
			parts.append(", ")
		parts.append_array(_refusal_label(build, build.reasons[i]))
	return parts


static func _refusal_label(build: BuildPlacement, reason: String) -> Array:
	match reason:
		BuildCosts.NOT_ENOUGH_WOOD, BuildCosts.NOT_ENOUGH_STONE, BuildCosts.NOT_ENOUGH_WOOD_AND_STONE:
			if build.shortfall != Vector2i.ZERO:
				return ["Short "] + ResourceAmounts.resource_price(build.shortfall)
			var unit := (
				BuildCosts.WALL_UPGRADE_PRICE
				if build.tool == BuildPlacement.Tool.WALL_UPGRADE
				else BuildCosts.price(BuildToolRow.placement_kind(build.tool))
			)
			if reason == BuildCosts.NOT_ENOUGH_WOOD:
				unit.y = 0
			elif reason == BuildCosts.NOT_ENOUGH_STONE:
				unit.x = 0
			return ["Need at least "] + ResourceAmounts.resource_price(unit)
	return [reason]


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
	build.set_cost_cell(cell)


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
	if build_kind == BuildCosts.CASTLE:
		canvas.draw_set_transform_matrix(transform)
		canvas.draw_texture(
			StructureArt.castle_texture(interaction.multiplayer.get_unique_id()),
			StructureArt.castle_position(map, top_left),
			Color(1, 1, 1, 0.55)
		)
		canvas.draw_set_transform_matrix(Transform2D.IDENTITY)
		return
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
