class_name SproutScheduler
extends RefCounted
## Spreads TreeSprouts passes over due() calls, with a work quota and soft
## time budget for building tables and processing pass windows.

const _WorldMap := preload("res://Scripts/world/TileMap.gd")

const WORK_MS := 2.0
const WORK_UNITS := 32

## A unit sets up one pass window, builds one table, or counts or picks one square.
var last_work_units := 0

var _next_pass := 0.0
var _pass_index := -1
var _direct_pass_index := 0
## Position in the sorted pass, also distinguishes coincident player windows.
var _window_index := 0
## The pass in progress (_step): windows still to do, the chance, and for
## the first: its squares left, the [land, grown, now] counts while they
## are counted (TreeSprouts.deficits), then the trees still wanted per biome.
var _todo: Array[Rect2i] = []
var _chance := 0.0
var _left: Array[Vector2i] = []
var _counts: Array = []
var _want: Dictionary = {}
var _rng: RandomNumberGenerator
var _sprouts: TreeSprouts
var _map: _WorldMap
var _now_usec: Callable


func _init(sprouts: TreeSprouts, map: _WorldMap, now_usec: Callable = Callable()) -> void:
	_sprouts = sprouts
	_map = map
	_now_usec = now_usec if now_usec.is_valid() else Time.get_ticks_usec


func clear() -> void:
	_next_pass = 0.0
	last_work_units = 0
	_pass_index = -1
	_direct_pass_index = 0
	_cancel_pass()


func _cancel_pass() -> void:
	_todo.clear()
	_left.clear()
	_counts.clear()
	_want.clear()


func busy() -> bool:
	## True while a pass is in progress.
	return not _todo.is_empty()


func run_window(window: Rect2i, chance: float, blocked: Variant) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var rng := _window_rng(window, _direct_pass_index, 0)
	_direct_pass_index += 1
	var want := _sprouts._roll(_sprouts.deficits(window), chance, rng)
	if want.is_empty():
		return out
	var occupied: Dictionary = _sprouts.blocked_cells() if blocked == null else blocked
	var order := _shuffled_squares(window, rng)
	var picked: Array[Vector2i] = []
	while not order.is_empty() and not want.is_empty():
		picked.append_array(_sprouts._pick_in(order.pop_back(), window, want, occupied, rng))
	for cell in picked:
		if _sprouts.add(cell):
			out.append(cell)
	return out


func _window_rng(window: Rect2i, pass_index: int, window_index: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([_map.archipelago_seed, pass_index, window, window_index])
	return rng


func _shuffled_squares(window: Rect2i, rng: RandomNumberGenerator) -> Array[Vector2i]:
	var order := _sprouts._squares(window)
	for i in range(order.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var square := order[i]
		order[i] = order[j]
		order[j] = square
	return order


func due() -> Array[Vector2i]:
	## TreeSprouts.due: every PASS_SECONDS of play, a pass that runs
	## TreeSprouts.sprout_pass on the AREA_CHUNKS area around each player,
	## with chance PASS_SECONDS over the tree regrow delay (the map's
	## regrow_delay when set; 0 = never). Emits the map's trees_sprouted with the cells each
	## call adds. A client never sprouts on its own.
	## Count uncached squares before starting a pass. A pass starts on a
	## later call that finds all of its squares already counted.
	last_work_units = 0
	var out: Array[Vector2i] = []
	if Interaction.multiplayer_on(_map.multiplayer) and not _map.multiplayer.is_server():
		return out
	var delay: float = (
		_map.regrow_delay
		if _map.regrow_delay >= 0.0
		else InteractableCatalog.by_id("tree").regrow_delay
	)
	if delay <= 0.0:
		if busy():
			_cancel_pass()
		return out
	var start: int = _now_usec.call()
	if _todo.is_empty():
		var size_v := Vector2i(_map.chunk_width, _map.chunk_height) * TreeSprouts.AREA_CHUNKS
		var windows: Array[Rect2i] = []
		for node in _map.get_parent().get_children():
			if node is CharacterBody2D and str(node.name).is_valid_int():
				windows.append(
					Rect2i(
						_map.local_to_map(_map.to_local(node.global_position)) - size_v / 2, size_v
					)
				)
		windows.sort_custom(
			func(a: Rect2i, b: Rect2i) -> bool:
				if a.position.y == b.position.y:
					return a.position.x < b.position.x
				return a.position.y < b.position.y
		)
		if not _count_squares(windows, start) or _map.play_time < _next_pass or windows.is_empty():
			return out
		_next_pass = _map.play_time + TreeSprouts.PASS_SECONDS
		_pass_index += 1
		_window_index = 0
		_todo = windows
		_chance = minf(1.0, TreeSprouts.PASS_SECONDS / delay)
	out = _step(start)
	if not out.is_empty():
		_map.trees_sprouted.emit(out)
	return out


func _step(start: int) -> Array[Vector2i]:
	## For each window, count its squares, roll how many trees sprout, and
	## look for free cells square by square. Gather blockers once per call.
	var out: Array[Vector2i] = []
	var blocked := _sprouts.blocked_cells()
	while not _todo.is_empty() and _take_work_unit(start):
		var window := _todo[0]
		if _left.is_empty() and _counts.is_empty() and _want.is_empty():
			_left = _sprouts._squares(window)
			_counts = [{}, {}, {}]
		elif not _counts.is_empty():
			_sprouts._count_square(_left.pop_back(), window, _counts)
			if _left.is_empty():
				_rng = _window_rng(window, _pass_index, _window_index)
				_want = _sprouts._roll(_sprouts._missing(_counts), _chance, _rng)
				_counts = []
				_left = _shuffled_squares(window, _rng)
		else:
			for cell in _sprouts._pick_in(_left.pop_back(), window, _want, blocked, _rng):
				if _sprouts.add(cell):
					out.append(cell)
		if _counts.is_empty() and (_want.is_empty() or _left.is_empty()):
			_todo.pop_front()
			_window_index += 1
			_left.clear()
			_want.clear()
	return out


func _count_squares(windows: Array[Rect2i], start: int) -> bool:
	## Build the _block_table of squares `windows` overlap that are not
	## counted yet, within this call's budget. True when they all
	## were counted before this call.
	var ready := true
	for window in windows:
		for square in _sprouts._squares(window):
			if not _sprouts._tables.has(square):
				ready = false
				if not _take_work_unit(start):
					return false
				_sprouts._block_table(square)
	return ready


func _take_work_unit(start: int) -> bool:
	if last_work_units >= WORK_UNITS:
		return false
	# Always make progress when there is pending work, even after preemption.
	if last_work_units > 0 and int(_now_usec.call()) - start >= WORK_MS * 1000.0:
		return false
	last_work_units += 1
	return true
