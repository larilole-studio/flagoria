class_name BuildToolRow
extends RefCounted
## Build picker tools: icons, tips, footprint kinds and radial entries.

const FOOTPRINT_KIND := {
	BuildPlacement.Tool.TOWER: BuildCosts.TOWER,
	BuildPlacement.Tool.BALLISTA: BuildCosts.BALLISTA,
	BuildPlacement.Tool.CASTLE: BuildCosts.CASTLE,
	BuildPlacement.Tool.GUARD: BuildCosts.GUARD_POST,
	BuildPlacement.Tool.BARRACKS: BuildCosts.BARRACKS,
	BuildPlacement.Tool.MINE: BuildCosts.MINE,
	BuildPlacement.Tool.SAWMILL: BuildCosts.SAWMILL,
}
const TOOL_TIPS := {
	BuildPlacement.Tool.CUT: "Cut",
	BuildPlacement.Tool.PLANK: "Bridge",
	BuildPlacement.Tool.TOWER: "Tower",
	BuildPlacement.Tool.BALLISTA: "Ballista",
	BuildPlacement.Tool.CASTLE: "Castle",
	BuildPlacement.Tool.GUARD: "Guard post",
	BuildPlacement.Tool.BARRACKS: "Barracks",
	BuildPlacement.Tool.MINE: "Mine",
	BuildPlacement.Tool.SAWMILL: "Sawmill",
	BuildPlacement.Tool.WALL: "Wall",
	BuildPlacement.Tool.DEMOLISH: "Demolish",
	BuildPlacement.Tool.WALL_UPGRADE: "Stone wall",
}
const DESCRIPTIONS := {
	BuildPlacement.Tool.PLANK: "Span water with a wooden crossing.",
	BuildPlacement.Tool.WALL: "Place a starter, then extend the wall from its tip.",
	BuildPlacement.Tool.TOWER: "Fires at enemies within range.",
	BuildPlacement.Tool.BALLISTA: "A stone tower with longer range and heavier shots.",
	BuildPlacement.Tool.CASTLE: "Claim and defend nearby land.",
	BuildPlacement.Tool.GUARD: "Protect the surrounding area.",
	BuildPlacement.Tool.BARRACKS: "Train soldiers at the gate.",
	BuildPlacement.Tool.MINE: "Produces stone when placed next to a rock.",
	BuildPlacement.Tool.SAWMILL: "Produces wood when placed next to a tree.",
	BuildPlacement.Tool.WALL_UPGRADE: "Tap a wood wall you own to reinforce it with stone.",
	BuildPlacement.Tool.DEMOLISH: "Remove a construction you own and recover part of its cost.",
}


static func picker_tools() -> Array[BuildPlacement.Tool]:
	return [
		BuildPlacement.Tool.PLANK,
		BuildPlacement.Tool.WALL,
		BuildPlacement.Tool.TOWER,
		BuildPlacement.Tool.CASTLE,
		BuildPlacement.Tool.GUARD,
		BuildPlacement.Tool.BARRACKS,
		BuildPlacement.Tool.MINE,
		BuildPlacement.Tool.SAWMILL,
		BuildPlacement.Tool.BALLISTA,
		BuildPlacement.Tool.WALL_UPGRADE,
		BuildPlacement.Tool.DEMOLISH,
	]


static func tip(tool: BuildPlacement.Tool) -> String:
	return TOOL_TIPS[tool] as String


static func footprint_kind(tool: BuildPlacement.Tool) -> StringName:
	return FOOTPRINT_KIND.get(tool, &"")


static func is_footprint(tool: BuildPlacement.Tool) -> bool:
	return FOOTPRINT_KIND.has(tool)


static func can_rotate(tool: BuildPlacement.Tool) -> bool:
	return (
		is_footprint(tool) and FootprintOrientation.allowed_turns(footprint_kind(tool)).size() > 1
	)


static func tracks_pointer(tool: BuildPlacement.Tool) -> bool:
	return tool != BuildPlacement.Tool.CUT


static func placement_kind(tool: BuildPlacement.Tool) -> StringName:
	match tool:
		BuildPlacement.Tool.PLANK:
			return BuildCosts.PLANK
		BuildPlacement.Tool.WALL:
			return BuildCosts.WALL_BLOCK
		BuildPlacement.Tool.DEMOLISH:
			return &"demolish"
		BuildPlacement.Tool.WALL_UPGRADE:
			return BuildCosts.WALL_UPGRADE
	return footprint_kind(tool)


static func radial_entry(tool: BuildPlacement.Tool) -> RadialMenu.Entry:
	var title := "Guard" if tool == BuildPlacement.Tool.GUARD else tip(tool)
	var icon := title.to_lower()
	if tool == BuildPlacement.Tool.BALLISTA:
		icon = "tower"
	elif tool == BuildPlacement.Tool.PLANK:
		icon = "plank"  # the picker art keeps its pick_plank_* file names
	elif tool == BuildPlacement.Tool.WALL_UPGRADE:
		icon = "wall"
	var art := RoundHudStyle.texture("pick_" + icon + "_normal")
	var kind := placement_kind(tool)
	var cost := BuildCosts.price(kind) if BuildCosts.has_price(kind) else Vector2i.ZERO
	if tool == BuildPlacement.Tool.WALL_UPGRADE:
		cost = BuildCosts.WALL_UPGRADE_PRICE
	return RadialMenu.Entry.new(title, art, DESCRIPTIONS[tool], cost)


static func open_picker(picker: RadialMenu, inventory: Inventory) -> void:
	var entries: Array[RadialMenu.Entry] = []
	for value in picker_tools():
		if value != BuildPlacement.Tool.DEMOLISH:
			entries.append(radial_entry(value))
	picker.open(
		entries,
		"Double-tap a wedge to select · Tap Demolish once",
		true,
		-PI * 0.75,
		radial_entry(BuildPlacement.Tool.DEMOLISH),
		inventory
	)


static func make_demolish_prompt(
	hud: CanvasLayer, theme: Theme, on_cancel: Callable
) -> PanelContainer:
	var prompt := PanelContainer.new()
	prompt.name = "DemolishPrompt"
	prompt.theme = theme
	prompt.theme_type_variation = &"KeyboardPanel"
	prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt.hide()
	hud.add_child(prompt)
	prompt.set_anchors_and_offsets_preset(
		Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 4
	)
	prompt.grow_horizontal = Control.GROW_DIRECTION_BOTH
	prompt.grow_vertical = Control.GROW_DIRECTION_BEGIN

	var row := HBoxContainer.new()
	row.name = "Actions"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt.add_child(row)
	var hint := Label.new()
	hint.text = "Tap an owned building to demolish"
	hint.add_theme_font_size_override("font_size", 11)
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(hint)
	var cancel := Button.new()
	cancel.name = "Cancel"
	cancel.add_to_group(&"precise_hud_hit")
	cancel.text = "Cancel"
	cancel.focus_mode = Control.FOCUS_NONE
	cancel.add_theme_font_size_override("font_size", 11)
	cancel.custom_minimum_size.y = 24
	cancel.pressed.connect(on_cancel)
	row.add_child(cancel)
	return prompt


static func snap_run(from_cell: Vector2i, to_cell: Vector2i) -> Array[Vector2i]:
	## Contiguous horizontal or vertical cells from `from_cell` to `to_cell`,
	## snapping to the dominant axis (ties go horizontal).
	var delta := to_cell - from_cell
	var horizontal := absi(delta.x) >= absi(delta.y)
	var end := Vector2i(to_cell.x, from_cell.y) if horizontal else Vector2i(from_cell.x, to_cell.y)
	var step := Vector2i(
		0 if end.x == from_cell.x else (1 if end.x > from_cell.x else -1),
		0 if end.y == from_cell.y else (1 if end.y > from_cell.y else -1),
	)
	var out: Array[Vector2i] = [from_cell]
	var cur := from_cell
	while cur != end:
		cur += step
		out.append(cur)
	return out


static func wall_segment(tip: Vector2i, from_cell: Vector2i, to_cell: Vector2i) -> Array[Vector2i]:
	var empty: Array[Vector2i] = []
	var delta := to_cell - tip
	if delta == Vector2i.ZERO:
		return empty
	var neighbours := {
		tip + Vector2i.LEFT: true,
		tip + Vector2i.RIGHT: true,
		tip + Vector2i.UP: true,
		tip + Vector2i.DOWN: true,
	}
	if from_cell == to_cell:
		if not neighbours.has(to_cell):
			return empty
		return [to_cell]
	var horizontal := absi(delta.x) >= absi(delta.y)
	if horizontal and delta.x == 0:
		return empty
	if not horizontal and delta.y == 0:
		return empty
	var step := Vector2i(
		(1 if delta.x > 0 else -1) if horizontal else 0,
		0 if horizontal else (1 if delta.y > 0 else -1),
	)
	var start := tip + step
	var end := Vector2i(to_cell.x, tip.y) if horizontal else Vector2i(tip.x, to_cell.y)
	if start == tip:
		return empty
	return snap_run(start, end)
