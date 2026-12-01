class_name BuildPlacement
extends RefCounted
## Tracks Buildings tools, placement previews, wall tips, and demolition taps.

enum Tool { CUT, PLANK, TOWER, CASTLE, GUARD, WALL, BARRACKS, DEMOLISH, MINE, SAWMILL }

const RADIAL_PATH := "BuildingRadial"

var tool := Tool.CUT
var wall := BuildWallPlacement.new()
var cells: Array[Vector2i] = []  ## snapped run or footprint
var cell_ok: Array[bool] = []  ## parallel to cells: green iff commit will place
var price := Vector2i.ZERO
var cost: int:
	get:
		return price.x
var reasons: Array[String] = []
var cost_viewport := Vector2.ZERO  ## viewport position of the snapped target

var _interaction: Interaction
var _placer: ConstructionPlacer
var _remover: ConstructionRemover
var _picker: RadialMenu
var _buildings: Button
var _demolish_prompt: PanelContainer
var _list_open := false
var _pointer_origin := Vector2.INF  ## world center of the gesture's starting cell
var _snap_from := Vector2i.ZERO
var _snap_to := Vector2i.ZERO
var _snap_valid := false
var _snap_frame := 0
var _snap_balance := Vector2i(-1, -1)
var _snap_player_pos := Vector2(INF, INF)
var _snap_map_rev := -1
var _snap_rotation := -1
var _map_rev := 0
var _mp_was_on := false
var _rotate := BuildPlacementRotate.new()

var footprint_rotation: int:
	get:
		return _rotate.quarter_turns
	set(value):
		_rotate.quarter_turns = posmod(value, 4)


func setup(interaction: Interaction) -> void:
	_interaction = interaction
	_placer = ConstructionPlacer.new(interaction.world_map)
	_remover = ConstructionRemover.new(interaction.world_map)
	wall.setup(interaction, _placer)
	if interaction.world_map != null and interaction.world_map.has_signal("ground_changed"):
		interaction.world_map.ground_changed.connect(_on_ground_changed)
	Tuning.events.changed.connect(_on_tuning_changed)
	_ensure_picker()
	set_tool(Tool.CUT)
	_mp_was_on = Interaction.multiplayer_on(interaction.multiplayer)


static func is_footprint_tool(value: Tool) -> bool:
	return BuildToolRow.is_footprint(value)


func tracks_pointer() -> bool:
	return BuildToolRow.tracks_pointer(tool)


func set_tool(value: Tool) -> void:
	wall.reset()
	tool = value
	if _interaction != null:
		_interaction.cancel_build_touch()
	_rotate.reset()
	clear_preview()
	if value != Tool.CUT:
		_close_picker()
	_start_centered_preview()


func clear_preview() -> void:
	cells.clear()
	cell_ok.clear()
	price = Vector2i.ZERO
	reasons.clear()
	cost_viewport = Vector2.ZERO
	_pointer_origin = Vector2.INF
	_snap_valid = false
	_refresh_rotate_visible()


func rotate_footprint() -> void:
	if not is_footprint_tool(tool):
		return
	_rotate.step_cw()
	_snap_valid = false
	if not cells.is_empty():
		_update_preview(cost_viewport, cost_viewport)


static func snap_run(from_cell: Vector2i, to_cell: Vector2i) -> Array[Vector2i]:
	return BuildToolRow.snap_run(from_cell, to_cell)


func has_pointer_origin() -> bool:
	return _pointer_origin.is_finite()


func preview_drag(delta: Vector2, pointer := Vector2.ZERO) -> void:
	if tool == Tool.WALL and not wall.extending():
		wall.aim(pointer)
		return
	if not has_pointer_origin():
		_snap_valid = false
		var center := _interaction.get_viewport_rect().get_center()
		var origin := wall.tip if wall.extending() else cell_at(center)
		_pointer_origin = _interaction.cell_center(origin)
	var start := _interaction.get_canvas_transform() * _pointer_origin
	_update_preview(start, start + delta)


func _start_centered_preview() -> void:
	if (
		_interaction != null
		and tool != Tool.CUT
		and tool != Tool.DEMOLISH
		and _interaction.mode == Interaction.Mode.INTERACT
		and _interaction.player != null
		and not Interaction.player_dead(_interaction.player)
	):
		if tool == Tool.WALL:
			wall.start_positioning()
		else:
			preview_drag(Vector2.ZERO)


func update_preview(start_viewport: Vector2, end_viewport: Vector2) -> void:
	if has_pointer_origin():
		_pointer_origin = Vector2.INF
		_snap_valid = false
	_update_preview(start_viewport, end_viewport)


func _update_preview(start_viewport: Vector2, end_viewport: Vector2) -> void:
	if tool == Tool.CUT or _interaction == null or _interaction.player == null:
		clear_preview()
		return
	var inventory := available_inventory()
	if inventory == null:
		clear_preview()
		return
	cost_viewport = (
		_interaction.get_canvas_transform() * _interaction.cell_center(cell_at(end_viewport))
	)
	if tool == Tool.DEMOLISH:
		_update_demolish_preview(end_viewport)
		return
	if BuildToolRow.is_footprint(tool):
		_update_footprint_preview(end_viewport, inventory, BuildToolRow.footprint_kind(tool))
		_position_rotate_button(cost_viewport)
		return
	if tool == Tool.WALL:
		var from_cell := cell_at(start_viewport)
		var to_cell := cell_at(end_viewport)
		if not _preview_inputs_unchanged(from_cell, to_cell, inventory):
			_remember_preview_inputs(from_cell, to_cell, inventory)
			wall.preview(from_cell, to_cell, inventory)
	elif tool == Tool.PLANK:
		_update_plank_preview(start_viewport, end_viewport, inventory)
	if not cells.is_empty():
		cost_viewport = _interaction.get_canvas_transform() * _interaction.cell_center(cells.back())


func longest_placeable(run: Array[Vector2i], inventory: Inventory) -> Array[Vector2i]:
	## Longest prefix of `run` ConstructionPlacer will accept (no gaps).
	for n in range(mini(run.size(), ConstructionPlacer.MAX_PLANK_RUN), 0, -1):
		var prefix: Array[Vector2i] = []
		for i in n:
			prefix.append(run[i])
		if _placer.can_place(BuildCosts.PLANK, prefix, inventory).is_empty():
			return prefix
	return []


func commit() -> bool:
	if tool == Tool.WALL and not wall.extending():
		return false
	if tool == Tool.CUT or cells.is_empty():
		clear_preview()
		return false
	var inventory := available_inventory()
	if inventory == null:
		clear_preview()
		return false
	var ok := false
	if tool == Tool.DEMOLISH and reasons.is_empty():
		var requests := _interaction.get_node_or_null("../StructureRequests") as StructureRequests
		ok = requests != null and requests.demolish(cell_at(cost_viewport))
	elif BuildToolRow.is_footprint(tool):
		ok = _commit_footprint(inventory, BuildToolRow.footprint_kind(tool))
	elif tool == Tool.PLANK:
		ok = _commit_plank(inventory)
	elif tool == Tool.WALL:
		ok = wall.commit_extension(inventory)
	clear_preview()
	return ok


func finish_pointer() -> void:
	if wall.positioning():
		wall.keep_aim()
	else:
		commit()


func draw_preview(ci: Node2D) -> void:
	if cells.is_empty() and reasons.is_empty():
		return
	BuildPreview.draw_cells(
		ci, _interaction, cells, cell_ok, tool == Tool.WALL or tool == Tool.DEMOLISH
	)
	if is_footprint_tool(tool) and _snap_valid and cells.size() > 0:
		BuildPreview.draw_footprint(
			ci, _interaction, cells[0], _snap_from, tool, _rotate.quarter_turns
		)
	var label := ", ".join(PackedStringArray(reasons))
	if tool == Tool.DEMOLISH and reasons.is_empty():
		label = BuildCosts.label(price, "+")
	elif price != Vector2i.ZERO:
		var quote := BuildCosts.label(price)
		label = quote if reasons.is_empty() else "%s — %s" % [quote, label]
	if tool == Tool.WALL and not wall.refusal.is_empty():
		label = wall.refusal
	var label_at := _interaction.to_world(cost_viewport)
	if tool == Tool.DEMOLISH:
		label_at.y -= 18.0
	elif is_footprint_tool(tool):
		for cell in cells:
			label_at.x = maxf(label_at.x, _interaction.cell_center(cell).x)
	BuildPreview.draw_label(
		ci, label_at, label, not reasons.is_empty() or not wall.refusal.is_empty()
	)


func refresh_hud(pointer_down: bool) -> void:
	if is_instance_valid(_demolish_prompt):
		_demolish_prompt.visible = (
			tool == Tool.DEMOLISH
			and not _list_open
			and _interaction.mode == Interaction.Mode.INTERACT
			and _interaction.player != null
			and not Interaction.player_dead(_interaction.player)
			and not HudLayoutVisual.blocks_hud_actions()
		)
	wall.refresh(pointer_down, not _list_open)


func on_mode_changed(mode: Interaction.Mode) -> void:
	if mode != Interaction.Mode.INTERACT:
		set_tool(Tool.CUT)
	else:
		_start_centered_preview()
	_mp_was_on = Interaction.multiplayer_on(_interaction.multiplayer) if _interaction else false


func on_multiplayer_changed(mp_on: bool) -> void:
	if mp_on == _mp_was_on:
		return
	_mp_was_on = mp_on
	if not mp_on:
		wall.host_disconnected()


func _update_demolish_preview(viewport_pos: Vector2) -> void:
	var cell := cell_at(viewport_pos)
	var target := _remover.target_at(cell, _interaction.multiplayer.get_unique_id())
	cells = target["cells"]
	cell_ok.clear()
	cell_ok.resize(cells.size())
	cell_ok.fill(false)
	reasons.clear()
	var why: String = target["reason"]
	if why == "" and not _interaction.in_reach(cell):
		why = "out of reach"
	if why != "":
		reasons.append(why)
	price = target["refund"] if why == "" else Vector2i.ZERO


func _update_plank_preview(
	start_viewport: Vector2, end_viewport: Vector2, inventory: Inventory
) -> void:
	var from_cell := cell_at(start_viewport)
	var to_cell := cell_at(end_viewport)
	if _preview_inputs_unchanged(from_cell, to_cell, inventory):
		return
	_remember_preview_inputs(from_cell, to_cell, inventory)
	cells = snap_run(from_cell, to_cell)
	var anchored_run := _plank_run_from_reachable_start()
	var placeable := longest_placeable(anchored_run, inventory)
	var placeable_set := {}
	for cell in placeable:
		placeable_set[cell] = true
	cell_ok.clear()
	for cell in cells:
		cell_ok.append(placeable_set.has(cell))
	if placeable.is_empty():
		price = Vector2i.ZERO
		reasons = _placer.can_place(BuildCosts.PLANK, anchored_run, inventory)
	else:
		price = _placer.price(BuildCosts.PLANK, placeable)
		reasons = []


func _update_footprint_preview(
	end_viewport: Vector2, inventory: Inventory, kind: StringName
) -> void:
	var anchor := cell_at(end_viewport)
	if _preview_inputs_unchanged(anchor, anchor, inventory):
		return
	_remember_preview_inputs(anchor, anchor, inventory)
	cells = _placer.footprint_of(kind, anchor, _rotate.quarter_turns)
	cell_ok.clear()
	var one: Array[Vector2i] = [anchor]
	reasons = _placer.can_place_geometry(kind, one, _rotate.quarter_turns)
	var clear := reasons.is_empty() and _interaction.in_reach(anchor)
	var amount := _placer.price(kind, one)
	var why := BuildCosts.shortage(BuildCosts.balance(inventory), amount)
	if not why.is_empty():
		reasons.append(why)
	elif reasons.is_empty() and not clear:
		reasons.append("out of reach")
	cell_ok.resize(cells.size())
	cell_ok.fill(reasons.is_empty())
	price = amount if reasons.is_empty() or (clear and amount.y > 0) else Vector2i.ZERO


func _plank_run_from_reachable_start() -> Array[Vector2i]:
	var map := _interaction.world_map
	for i in cells.size():
		var cell := cells[i]
		# A run drawn from the camera center can cross the shore before reaching water.
		if has_pointer_origin():
			if map.has_bridge(cell) or map.ground_is_walkable(map.predict_cell(cell)[0]):
				continue
		if _interaction.in_reach(cell):
			return cells.slice(i)
	return []


func _commit_plank(inventory: Inventory) -> bool:
	var placeable := longest_placeable(_plank_run_from_reachable_start(), inventory)
	# Route through Interaction so multiplayer asks the host (#297). Offline
	# and host-alone still spend and write through ConstructionPlacer.place.
	return not placeable.is_empty() and _interaction.place_planks(placeable)


func _commit_footprint(inventory: Inventory, kind: StringName) -> bool:
	var anchor := _snap_from
	if not _interaction.in_reach(anchor):
		return false
	return _placer.place(kind, [anchor], inventory, _rotate.quarter_turns)


func _on_buildings_toggled(on: bool) -> void:
	if not on or HudLayoutVisual.blocks_hud_actions() or not _picker.is_node_ready():
		_close_picker()
		return
	_interaction.cancel_build_touch()
	_list_open = true
	_refresh_rotate_visible()
	_open_picker()


func _open_picker() -> void:
	var entries: Array[RadialMenu.Entry] = []
	for value in BuildToolRow.picker_tools():
		if value != Tool.DEMOLISH:
			entries.append(BuildToolRow.radial_entry(value))
	_picker.open(
		entries,
		"Double-tap a wedge to select · Tap Demolish once",
		true,
		-PI * 0.75,
		BuildToolRow.radial_entry(Tool.DEMOLISH)
	)


func _close_picker() -> void:
	_list_open = false
	if is_instance_valid(_picker) and _picker.visible:
		_picker.dismiss()
	if is_instance_valid(_buildings):
		_buildings.set_pressed_no_signal(false)
		RoundHudStyle.refresh_toggle(_buildings)
	_refresh_rotate_visible()


func _confirm_picker(index: int) -> void:
	_close_picker()
	_pick_tool(BuildToolRow.picker_tools()[index])


func _on_hud_visibility() -> void:
	if not (_buildings.get_parent() as CanvasLayer).visible:
		_close_picker()


func _ensure_picker() -> void:
	var hud := _interaction.get_node_or_null("/root/Flagoria/CanvasLayer1") as CanvasLayer
	if hud == null:
		return
	var theme: Theme = load("res://art/ui/main_menu_theme.tres")
	_buildings = hud.get_node_or_null("BuildingsButton") as Button
	if _buildings == null:
		_buildings = Button.new()
		_buildings.name = "BuildingsButton"
		_buildings.toggle_mode = true
		_buildings.theme = theme
		_buildings.tooltip_text = "Buildings"
		_buildings.icon = null
		RoundHudStyle.apply_build(_buildings)
		_buildings.toggled.connect(_on_buildings_toggled)
		hud.add_child(_buildings)
	_picker = RadialMenu.new()
	_picker.name = RADIAL_PATH
	_picker.hide()
	hud.get_parent().add_child.call_deferred(_picker)
	_picker.confirmed.connect(_confirm_picker)
	_picker.dismissed.connect(_close_picker)
	hud.visibility_changed.connect(_on_hud_visibility)
	_rotate.ensure(hud, theme)
	_rotate.connect_pressed(rotate_footprint)
	wall.setup_hud(hud)
	_setup_demolish_prompt(hud, theme)


func _setup_demolish_prompt(hud: CanvasLayer, theme: Theme) -> void:
	_demolish_prompt = PanelContainer.new()
	_demolish_prompt.name = "DemolishPrompt"
	_demolish_prompt.theme = theme
	_demolish_prompt.theme_type_variation = &"KeyboardPanel"
	_demolish_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_demolish_prompt.hide()
	hud.add_child(_demolish_prompt)
	_demolish_prompt.set_anchors_and_offsets_preset(
		Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 4
	)
	_demolish_prompt.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_demolish_prompt.grow_vertical = Control.GROW_DIRECTION_BEGIN

	var row := HBoxContainer.new()
	row.name = "Actions"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_demolish_prompt.add_child(row)
	var hint := Label.new()
	hint.text = "Tap an owned building to demolish"
	hint.add_theme_font_size_override("font_size", 11)
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(hint)
	var cancel := Button.new()
	cancel.name = "Cancel"
	cancel.text = "Cancel"
	cancel.focus_mode = Control.FOCUS_NONE
	cancel.add_theme_font_size_override("font_size", 11)
	cancel.custom_minimum_size.y = 24
	cancel.pressed.connect(set_tool.bind(Tool.CUT))
	row.add_child(cancel)


func _pick_tool(value: Tool) -> void:
	if (
		(is_footprint_tool(value) or value == Tool.WALL or value == Tool.DEMOLISH)
		and _interaction.mode != Interaction.Mode.INTERACT
	):
		_interaction.set_mode(Interaction.Mode.INTERACT)
	set_tool(value)


func available_inventory() -> Inventory:
	return _interaction.get_node_or_null(Interaction.INVENTORY_PATH) as Inventory


func cell_at(viewport_pos: Vector2) -> Vector2i:
	var world: Vector2 = _interaction.to_world(viewport_pos)
	return _interaction.world_map.local_to_map(_interaction.world_map.to_local(world))


func _on_tuning_changed(key: StringName) -> void:
	if key.begins_with("building."):
		_snap_valid = false
		if _list_open and _picker.visible:
			var highlighted := _picker.highlighted
			_open_picker()
			_picker.highlight(highlighted)


func _on_ground_changed(_cells: Rect2i) -> void:
	_map_rev += 1


func _preview_inputs_unchanged(
	from_cell: Vector2i, to_cell: Vector2i, inventory: Inventory
) -> bool:
	if not _snap_valid or from_cell != _snap_from or to_cell != _snap_to:
		return false
	if _rotate.quarter_turns != _snap_rotation:
		return false
	if BuildCosts.balance(inventory) != _snap_balance:
		return false
	# Other actors can enter a footprint without changing any tiles.
	if Engine.get_process_frames() - _snap_frame >= _interaction.world_map.chunk_refresh_frames:
		return false
	var pos := _interaction.player.global_position if _interaction.player else Vector2(INF, INF)
	return _map_rev == _snap_map_rev and pos == _snap_player_pos


func _remember_preview_inputs(from_cell: Vector2i, to_cell: Vector2i, inventory: Inventory) -> void:
	_snap_from = from_cell
	_snap_to = to_cell
	_snap_valid = true
	_snap_frame = Engine.get_process_frames()
	_snap_rotation = _rotate.quarter_turns
	_snap_balance = BuildCosts.balance(inventory)
	_snap_player_pos = (
		_interaction.player.global_position if _interaction.player else Vector2(INF, INF)
	)
	_snap_map_rev = _map_rev


func _refresh_rotate_visible() -> void:
	var show := (
		_interaction != null
		and not _list_open
		and _interaction.mode == Interaction.Mode.INTERACT
		and is_footprint_tool(tool)
		and not cells.is_empty()
	)
	_rotate.set_visible(show)


func _position_rotate_button(viewport_pos: Vector2) -> void:
	_refresh_rotate_visible()
	for cell in cells:
		var point := _interaction.get_canvas_transform() * _interaction.cell_center(cell)
		viewport_pos.x = minf(viewport_pos.x, point.x)
	_rotate.position_at(viewport_pos)
