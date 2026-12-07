class_name BuildWallPlacement
extends RefCounted
## Wall starter positioning, host confirmation, and tip-relative extensions.

enum Mode { POSITION, READY, EXTEND }

var tip := Vector2i.ZERO
var refusal := ""

var _mode := Mode.POSITION
var _starter := Vector2i.MAX
var _request_serial := 0
var _pending_request := 0
var _requested_tip := Vector2i.ZERO
var _interaction: Interaction
var _placer: ConstructionPlacer
var _action := BuildWallAction.new()


func setup(interaction: Interaction, placer: ConstructionPlacer) -> void:
	_interaction = interaction
	_placer = placer


func setup_hud(hud: CanvasLayer) -> void:
	_action.setup(hud, _on_action)


func reset() -> void:
	_mode = Mode.POSITION
	tip = Vector2i.ZERO
	_starter = Vector2i.MAX
	_pending_request = 0
	refusal = ""


func positioning() -> bool:
	return _interaction.build.tool == BuildPlacement.Tool.WALL and _mode == Mode.POSITION


func extending() -> bool:
	return _interaction.build.tool == BuildPlacement.Tool.WALL and _mode == Mode.EXTEND


func start_positioning() -> void:
	_starter = _interaction.build.cell_at(_interaction.get_viewport_rect().get_center())
	_preview_starter()


func aim(pointer: Vector2) -> void:
	if not positioning() or _pending_request != 0:
		return
	var build := _interaction.build
	if build.cells.is_empty() or build.cells[0] != build.cell_at(pointer):
		refusal = ""
	build.update_preview(pointer, pointer)


func keep_aim() -> void:
	var cells := _interaction.build.cells
	if _pending_request == 0 and not cells.is_empty():
		_starter = cells[0]


func refresh(pointer_down: bool, picker_closed: bool, can_show: bool) -> void:
	var build := _interaction.build
	var active := (
		build.tool == BuildPlacement.Tool.WALL
		and picker_closed
		and _interaction.mode == Interaction.Mode.INTERACT
		and _interaction.player != null
		and not Interaction.player_dead(_interaction.player)
	)
	if active and positioning() and not pointer_down:
		_preview_starter()
	var shown := active and can_show
	var target := Vector2.ZERO
	if shown:
		var cell := tip
		if _pending_request != 0:
			cell = _requested_tip
		elif not build.cells.is_empty():
			cell = build.cost_cell
		elif positioning():
			cell = _starter
		target = _interaction.get_canvas_transform() * _interaction.cell_center(cell)
	_action.refresh(shown, _mode, _pending_request != 0, build, target)


func _preview_starter() -> void:
	if _starter != Vector2i.MAX:
		var point := _interaction.get_canvas_transform() * _interaction.cell_center(_starter)
		_interaction.build.update_preview(point, point)


func _on_action() -> void:
	if _interaction.build.tool != BuildPlacement.Tool.WALL or HudLayoutVisual.blocks_hud_actions():
		return
	_interaction.cancel_build_touch()
	match _mode:
		Mode.POSITION:
			place_starter()
		Mode.READY:
			start_extension()
		Mode.EXTEND:
			reset()
			_interaction.build.clear_preview()
			start_positioning()


func place_starter() -> bool:
	var build := _interaction.build
	var inventory := build.available_inventory()
	if (
		not positioning()
		or _pending_request != 0
		or build.cells.is_empty()
		or _interaction.player == null
		or Interaction.player_dead(_interaction.player)
		or inventory == null
	):
		return false
	var cell := build.cells[0]
	var one: Array[Vector2i] = [cell]
	_starter = cell
	refusal = ""
	var reasons := _placer.can_place(BuildCosts.WALL_BLOCK, one, inventory)
	if not _interaction.in_reach(cell) or not reasons.is_empty():
		return false
	var api := _interaction.multiplayer
	if Interaction.multiplayer_on(api) and not api.is_server():
		return _request_wall(one)
	if not _placer.place(BuildCosts.WALL_BLOCK, one, inventory):
		refusal = BuildCosts.NOT_PLACED
		return false
	_confirm_starter()
	return true


func host_disconnected() -> void:
	if _pending_request != 0:
		receive_wall_result(_pending_request, "host disconnected")


func receive_wall_result(request_id: int, why: String) -> void:
	if _pending_request == 0 or request_id != _pending_request:
		return
	_pending_request = 0
	if not why.is_empty():
		refusal = why
		BuildPreview.show_refusal(_interaction, BuildCosts.WALL_BLOCK, _requested_tip, why)
	elif positioning():
		_confirm_starter()
	else:
		tip = _requested_tip


func _request_wall(cells: Array[Vector2i]) -> bool:
	var requests := _interaction.get_node("../StructureRequests") as StructureRequests
	_request_serial += 1
	if not requests.place(BuildCosts.WALL_BLOCK, cells, 0, _request_serial):
		refusal = "host unavailable"
		return false
	_pending_request = _request_serial
	_requested_tip = cells.back()
	return true


func _confirm_starter() -> void:
	tip = _starter
	_mode = Mode.READY
	_interaction.build.clear_preview()


func can_extend() -> bool:
	return _interaction.build.tool == BuildPlacement.Tool.WALL and _mode == Mode.READY


func start_extension() -> void:
	if can_extend():
		_mode = Mode.EXTEND
		_interaction.build.clear_preview()


func preview(from_cell: Vector2i, to_cell: Vector2i, inventory: Inventory) -> void:
	var build := _interaction.build
	var available := BuildCosts.balance(inventory)
	build.shortfall = Vector2i.ZERO
	if positioning():
		build.cells.assign([to_cell])
		build.reasons = _placer.can_place(BuildCosts.WALL_BLOCK, build.cells, inventory)
		if not _interaction.in_reach(to_cell):
			build.reasons.append("out of reach")
		build.cell_ok.assign([build.reasons.is_empty()])
		var requested := _placer.price(BuildCosts.WALL_BLOCK, build.cells)
		build.price = requested if build.cell_ok[0] else Vector2i.ZERO
		build.shortfall = (requested - available).max(Vector2i.ZERO)
	elif extending():
		build.cells = BuildToolRow.wall_segment(tip, from_cell, to_cell)
		build.cell_ok.clear()
		if build.cells.is_empty():
			build.price = Vector2i.ZERO
			build.reasons.assign([ConstructionPlacer.NOT_ADJACENT])
			build.cells.append(to_cell)
			build.cell_ok.append(false)
			return
		var reachable := _reachable_run()
		build.reasons = _placer.can_place(BuildCosts.WALL_BLOCK, reachable, inventory)
		var placeable := build.reasons.is_empty()
		for cell in build.cells:
			build.cell_ok.append(placeable and cell in reachable)
		var requested := _placer.price(BuildCosts.WALL_BLOCK, reachable)
		build.price = requested if placeable else Vector2i.ZERO
		build.shortfall = (requested - available).max(Vector2i.ZERO)


func commit_extension(inventory: Inventory) -> bool:
	if _pending_request != 0 or ConstructionPlacer.NOT_ADJACENT in _interaction.build.reasons:
		return false
	var reachable := _reachable_run()
	if not _placer.can_place(BuildCosts.WALL_BLOCK, reachable, inventory).is_empty():
		return false
	refusal = ""
	var api := _interaction.multiplayer
	if Interaction.multiplayer_on(api) and not api.is_server():
		return _request_wall(reachable)
	if not _placer.place(BuildCosts.WALL_BLOCK, reachable, inventory):
		return false
	tip = reachable.back()
	return true


func _reachable_run() -> Array[Vector2i]:
	var reachable: Array[Vector2i] = []
	for cell in _interaction.build.cells:
		if _interaction.in_reach(cell):
			reachable.append(cell)
	return reachable
