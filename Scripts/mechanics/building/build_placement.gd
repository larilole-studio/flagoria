class_name BuildPlacement
extends RefCounted
## Tracks Buildings tools, placement previews, wall tips, and demolition taps.

enum Tool { CUT, PLANK, TOWER, CASTLE, GUARD, WALL, BARRACKS, DEMOLISH, MINE, SAWMILL, BALLISTA }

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
var shortfall := Vector2i.ZERO
var cost_viewport := Vector2.ZERO  ## viewport position of the snapped target
var cost_cell := Vector2i.ZERO

var _interaction: Interaction
var _placer: ConstructionPlacer
var _remover: ConstructionRemover
var _picker: RadialMenu
var _buildings: Button
var _menu: Control
var _placement_prompt := BuildPreview.new()
var _demolish_prompt := BuildPreview.new()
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
		var kind := BuildToolRow.footprint_kind(tool)
		_rotate.quarter_turns = FootprintOrientation.placement_turn(kind, value)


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
	shortfall = Vector2i.ZERO
	cost_viewport = Vector2.ZERO
	cost_cell = Vector2i.ZERO
	_pointer_origin = Vector2.INF
	_snap_valid = false


func rotate_footprint() -> void:
	if not BuildToolRow.can_rotate(tool):
		return
	_rotate.step_cw()
	_snap_valid = false
	if not cells.is_empty():
		_update_preview(cost_viewport, cost_viewport)


static func snap_run(from_cell: Vector2i, to_cell: Vector2i) -> Array[Vector2i]:
	return BuildToolRow.snap_run(from_cell, to_cell)


func has_pointer_origin() -> bool:
	return _pointer_origin.is_finite()


func preview_drag(delta: Vector2, mouse_position := Vector2.INF) -> void:
	if tool == Tool.WALL and not wall.extending() and not wall.can_aim():
		return
	var origin := _pointer_origin
	if wall.positioning():
		origin = _interaction.cell_center(wall.starter)
	elif not has_pointer_origin():
		_snap_valid = false
		var center := _interaction.get_viewport_rect().get_center()
		origin = _interaction.cell_center(wall.tip if wall.extending() else cell_at(center))
		_pointer_origin = origin
	var start := _interaction.get_canvas_transform() * origin
	var end := (
		mouse_position if wall.positioning() and mouse_position.is_finite() else start + delta
	)
	_update_preview(start, end)


func _start_centered_preview() -> void:
	if _interaction == null or _interaction.mode != Interaction.Mode.INTERACT:
		return
	var player := _interaction.player
	if tool in [Tool.CUT, Tool.DEMOLISH] or player == null or Interaction.player_dead(player):
		return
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
	set_cost_cell(cell_at(end_viewport))
	if tool == Tool.DEMOLISH:
		_update_demolish_preview(end_viewport)
		return
	if BuildToolRow.is_footprint(tool):
		_update_footprint_preview(end_viewport, inventory, BuildToolRow.footprint_kind(tool))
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
		set_cost_cell(cells.back())


func set_cost_cell(cell: Vector2i) -> void:
	cost_cell = cell
	cost_viewport = _interaction.get_canvas_transform() * _interaction.cell_center(cell)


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
	if tool == Tool.DEMOLISH and (reasons.is_empty() or not _interaction.multiplayer.is_server()):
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
			ci, _interaction, cells[0], _snap_from, tool, _rotate.quarter_turns, _placer
		)


func refresh_hud(pointer_down: bool) -> void:
	var can_show: bool = (
		not _list_open
		and _interaction.mode == Interaction.Mode.INTERACT
		and _interaction.player != null
		and not Interaction.player_dead(_interaction.player)
		and not HudLayoutVisual.blocks_hud_actions()
		and (_menu == null or not _menu.is_open())
	)
	wall.refresh(pointer_down, not _list_open, can_show)
	if not is_instance_valid(_placement_prompt.popup):
		return
	var has_target := not cells.is_empty() or not reasons.is_empty()
	_placement_prompt.popup.visible = can_show and has_target and is_footprint_tool(tool)
	_placement_prompt.action.visible = (
		_placement_prompt.popup.visible and BuildToolRow.can_rotate(tool)
	)
	_demolish_prompt.popup.visible = can_show and tool == Tool.DEMOLISH
	if not _placement_prompt.popup.visible and not _demolish_prompt.popup.visible:
		return
	var canvas := _interaction.get_canvas_transform()
	var target := canvas * _interaction.cell_center(cost_cell)
	var refused := not reasons.is_empty()
	if _placement_prompt.popup.visible:
		_placement_prompt.show_placement(self, _interaction, target, refused)
	if _demolish_prompt.popup.visible:
		if has_target:
			var title := "Can't demolish" if refused else "Refund"
			_demolish_prompt.present(title, BuildPreview.label_parts(self), target, refused)
		else:
			var hero_at := canvas * _interaction.player.global_position
			_demolish_prompt.present("Demolish", ["Tap an owned building"], hero_at)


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
		var requested := _placer.price(BuildCosts.PLANK, anchored_run)
		shortfall = (requested - BuildCosts.balance(inventory)).max(Vector2i.ZERO)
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
	if _placer.placement_limit_reached(kind, _interaction.multiplayer.get_unique_id()):
		reasons.append(ConstructionPlacer.BUILDING_LIMIT)
	var clear := reasons.is_empty() and _interaction.in_reach(anchor)
	var amount := _placer.price(kind, one)
	var available := BuildCosts.balance(inventory)
	shortfall = (amount - available).max(Vector2i.ZERO)
	var why := BuildCosts.shortage(available, amount)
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
	# Interaction routes multiplayer placements through the host (#297).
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
	BuildToolRow.open_picker(_picker, available_inventory())


func _close_picker() -> void:
	_list_open = false
	if is_instance_valid(_picker) and _picker.visible:
		_picker.dismiss()
	if is_instance_valid(_buildings):
		_buildings.set_pressed_no_signal(false)
		RoundHudStyle.refresh_toggle(_buildings)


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
	_menu = hud.get_node_or_null("InGameMenu") as Control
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
	_placement_prompt.setup(
		hud, "BuildPlacementPrompt", "FootprintRotateButton", "Rotate", rotate_footprint
	)
	_placement_prompt.action.hide()
	wall.setup_hud(hud)
	_demolish_prompt.setup(hud, "DemolishPrompt", "Cancel", "Cancel", set_tool.bind(Tool.CUT))


func _pick_tool(value: Tool) -> void:
	if (
		(is_footprint_tool(value) or value in [Tool.PLANK, Tool.WALL, Tool.DEMOLISH])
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
			BuildToolRow.open_picker(_picker, available_inventory())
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
