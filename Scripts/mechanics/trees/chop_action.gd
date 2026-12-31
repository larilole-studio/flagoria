class_name ChopAction
extends RefCounted
## One chop of a tree or bush, driven by Interaction: the hero faces the
## plant and swings its type's `hits` chops, each impact plays the type's hit
## sounds, hit sheet and fx, and FLASH_TIME after the last impact the plant
## becomes its stump through Interaction._cut, with its fall and pickup
## sounds, puff or fx. On a client the fall waits for the host (#350).

## A chop's axe landed on `cell`; `hit` counts from 1 to the type's `hits`.
signal chop_hit(cell: Vector2i, hit: int)

## One chop, in s: wind-up 0.10, swing 0.04, impact 0.10, recover 0.08. Each
## entry ends a column of the hero's chop sheet. Chops chain with no idle.
const CHOP_FRAME_ENDS := [0.10, 0.14, 0.24, 0.32]
const CHOP_TIME := 0.32
const IMPACT_AT := 0.14  ## s into each chop when the axe lands and the hit counts
const FLASH_TIME := 0.10  ## s from the last impact until the plant becomes a stump
const HIT_FRAME_TIME := 0.05  ## s per frame of a type's hit_sheet and of fx_sheet frames 0-1
const FX_FELL_FRAMES := [[2, 0.15], [3, 0.25]]  ## fx_sheet [frame, s] once the plant falls
## Alternative tile of a choppable with a hit_sheet: invisible, same
## collision. Swapped in while the hit sheet draws in the tile's place.
const HIDDEN_ALT := ChopSprites.HIDDEN_ALT
const MOVE_CANCEL := 2.0  ## world px the player can move from where a chop started

const HOLD_REACH := 80.0  ## world px from the hero to the trunk
const REMOTE_REPLY_TIMEOUT_MS := 10000

var chop_cell := Vector2i.ZERO  ## the plant being chopped
var chop_type: InteractableType  ## its type, set when the chop starts
var chop_time := -1.0  ## s since the chop's first wind-up, or -1 when not chopping
var chop_hits := 0
var _queue: Array[Vector2i] = []
var _hold_origin := false
var _walking_chop := false
var _swing_recovery := 0.0
var _chop_from := Vector2.ZERO  ## player position when the chop started
var _chop_facing := "Down"
var _felled := false
var _mining := false
var _target_hits := 0
var _puff: Sprite2D  ## the cloud over a tree that just fell
var _puff_time := -1.0
var _hit: Sprite2D  ## the variant's hit_sheet, drawn in place of the hit tile
var _hit_time := -1.0
var _chop_atlas := Vector2i(-1, -1)
var _sprites: ChopSprites  ## resolved from the foliage atlas when the chop starts
var _hidden_cell := Vector2i.ZERO  ## the cell showing HIDDEN_ALT while _hit plays
var _fx: Sprite2D  ## the variant's fx_sheet over the cell
var _fx_time := -1.0
var _fx_fell := false  ## _fx plays the falling frames, not a hit
var _sfx: AudioStreamPlayer2D  ## hit_sounds, and fell_sounds without fell_own_player
var _sfx_layer: AudioStreamPlayer2D  ## hit_layer_sounds
var _sfx_last: AudioStreamPlayer2D  ## last_hit_sounds
var _sfx_pickup: AudioStreamPlayer2D  ## pickup_sounds
var _sfx_fell: AudioStreamPlayer2D  ## fell_sounds with fell_own_player
var _last_hit_sound: AudioStream  ## for InteractableType.hit_no_repeat
## Streams started by the chop, in order (tests read this; playback is not
## observable headless).
var sfx_log: Array[AudioStream] = []
## Times the fall and pickup actually played (a client counts only a host yes).
var fell_count := 0
## cell -> [type, sprites] of a cut waiting for the host.
var _awaiting := {}
var _remote_cell: Variant = null
var _remote_deadline_ms := 0
var _i: Interaction


func _init(interaction: Interaction) -> void:
	_i = interaction


func setup() -> void:
	## Make the puff, hit and fx sprites and the sound player, as children of
	## the Interaction node (called from its _ready).
	_puff = Sprite2D.new()
	_puff.texture = load(MobCatalog.PUFF_SHEET)
	_puff.hframes = MobCatalog.PUFF_FRAMES
	_puff.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_puff.visible = false
	_i.add_child(_puff)
	_hit = _sheet_sprite()
	_hit.z_as_relative = false
	_hit.z_index = _i.world_map.get_layer_z_index(1)  # in the foliage tile's place
	_fx = _sheet_sprite()
	_sfx = _sound_player()
	_sfx_layer = _sound_player()
	_sfx_last = _sound_player()
	_sfx_pickup = _sound_player()
	_sfx_fell = _sound_player()


func chopping() -> bool:
	return chop_time >= 0.0


func start_chop(cell: Vector2i, walking := false) -> bool:
	if (
		busy()
		or _swing_recovery > 0.0
		or not _i.chop_in_reach(cell)
		or (
			not _i.multiplayer.is_server()
			and (
				_i.multiplayer.multiplayer_peer.get_connection_status()
				!= MultiplayerPeer.CONNECTION_CONNECTED
			)
		)
	):
		return false
	var plant: InteractableType = _i.world_map.choppable(cell)
	var rock: bool = plant == null and _i.world_map.mineable_rock(cell)
	if plant == null and not rock:
		return false
	if not _hold_origin:
		_chop_from = _i.player.global_position
	_hold_origin = true
	_walking_chop = walking
	chop_cell = cell
	chop_type = plant
	_mining = rock
	_target_hits = int(Tuning.value(&"hand_mining.rock_hits")) if rock else Tuning.chop_hits(plant)
	_chop_atlas = _i.world_map.get_cell_atlas_coords(1, cell)
	_sprites = null if rock else InteractableCatalog.sprites_at(_chop_atlas)
	chop_time = 0.0
	chop_hits = 0
	_felled = false
	_chop_facing = facing(_i.cell_center(cell) - _i.player.global_position)
	if _i.multiplayer.is_server():
		_i.show_host_harvest(chop_cell, _chop_facing)
	else:
		ask_host(cell)
	_pose()
	return true


func busy() -> bool:
	return chopping() or _remote_cell != null


static func facing(offset: Vector2) -> String:
	if absf(offset.x) > absf(offset.y):
		return "Left" if offset.x < 0.0 else "Right"
	return "Up" if offset.y < 0.0 else "Down"


static func pose_column(time: float) -> int:
	var within_swing := fmod(time, CHOP_TIME)
	var col := 0
	while col < CHOP_FRAME_ENDS.size() - 1 and within_swing >= CHOP_FRAME_ENDS[col]:
		col += 1
	return col


static func cone_points(origin: Vector2, aim: float, reach: float) -> PackedVector2Array:
	var points := PackedVector2Array([origin])
	for i in 17:
		var angle := aim - Interaction.CHOP_ARC * 0.5 + Interaction.CHOP_ARC * float(i) / 16.0
		points.append(origin + Vector2.from_angle(angle) * reach)
	return points


static func fell_at(hits: int) -> float:
	## s from the first wind-up until a plant of `hits` hits falls (0.56 for 2).
	return (hits - 1) * CHOP_TIME + IMPACT_AT + FLASH_TIME


func step_chop(delta: float, held := false) -> void:
	## A sweep requires a still hero. A held chop follows the hero until release
	## or until the trunk leaves close reach.
	_step_fx(delta)
	_swing_recovery = maxf(0.0, _swing_recovery - delta)
	if (
		_remote_cell != null
		and (
			not Interaction.multiplayer_on(_i.multiplayer)
			or Time.get_ticks_msec() >= _remote_deadline_ms
		)
	):
		refuse_cut(_remote_cell)
	if not chopping():
		if not _queue.is_empty():
			_start_queued()
		elif held and _remote_cell == null and _swing_recovery == 0.0:
			_start_nearby_tree()
		return
	var cancelled := _gesture_cancelled(held)
	if cancelled or (not _felled and not _target_present()):
		if cancelled:
			_queue.clear()
		if _walking_chop:
			# Preserve the current swing's recovery even if its target is lost.
			_swing_recovery = CHOP_TIME - fmod(chop_time, CHOP_TIME)
		if _remote_cell != null and not _felled:
			_i.cancel_harvest.rpc_id(1, chop_cell)
		cancel_chop()
		_start_queued()
		return
	chop_time += delta
	while chop_hits < _target_hits and chop_time >= chop_hits * CHOP_TIME + IMPACT_AT:
		chop_hits += 1
		chop_hit.emit(chop_cell, chop_hits)
		if _mining:
			_i.world_map.mine_impact(chop_cell, _i)
			_felled = chop_hits == _target_hits
		else:
			_on_hit()
	if not _mining and not _felled and chop_time >= fell_at(_target_hits):
		_felled = true
		if _i._cut(chop_cell):
			_on_fell()
	if chop_time >= _target_hits * CHOP_TIME:
		cancel_chop()
		_start_queued()
	else:
		_pose()


func _target_present() -> bool:
	if _mining:
		return _i.world_map.mineable_rock(chop_cell)
	return (
		_i.world_map.choppable(chop_cell) == chop_type
		and _i.world_map.get_cell_atlas_coords(1, chop_cell) == _chop_atlas
	)


func _gesture_cancelled(held := false) -> bool:
	if _i.mode != Interaction.Mode.INTERACT or _i.player == null or _player_dead():
		return true
	if _walking_chop:
		return (
			not held
			or (
				not _felled
				and _i.player.global_position.distance_to(_i.cell_center(chop_cell)) > HOLD_REACH
			)
		)
	return _i.player.global_position.distance_to(_chop_from) > MOVE_CANCEL


func _start_nearby_tree() -> void:
	var map := _i.world_map
	var origin := _i.player.global_position
	var body := _i.player as CharacterBody2D
	var velocity := body.get_real_velocity() if body != null else Vector2.ZERO
	var center := map.local_to_map(map.to_local(origin))
	var tile := Vector2(map.tile_set.tile_size) * map.global_scale.abs()
	var span := Vector2i((Vector2.ONE * HOLD_REACH / tile).ceil())
	var nearest := center
	var distance := HOLD_REACH * HOLD_REACH
	var found := false
	for y in range(center.y - span.y, center.y + span.y + 1):
		for x in range(center.x - span.x, center.x + span.x + 1):
			var cell := Vector2i(x, y)
			if not map.has_tree(cell) or _awaiting.has(cell):
				continue
			var trunk := _i.cell_center(cell)
			var candidate := origin.distance_squared_to(trunk)
			if candidate > distance:
				continue
			# Skip trees the hero would walk past before the last impact settles.
			var fall_position := origin + velocity * fell_at(Tuning.chop_hits(map.choppable(cell)))
			if fall_position.distance_squared_to(trunk) <= HOLD_REACH * HOLD_REACH:
				distance = candidate
				nearest = cell
				found = true
	if found:
		start_chop(nearest, true)


func targets_in_sweep() -> Array[Vector2i]:
	return _targets_in(_i.chop_sweep())


func targets_toward(direction: float, reach: float) -> Array[Vector2i]:
	return _targets_in({"direction": direction, "reach": minf(reach, Interaction.CHOP_REACH)})


func _targets_in(sweep: Dictionary) -> Array[Vector2i]:
	if sweep.is_empty() or _i.player == null:
		return []
	var map := _i.world_map
	var tile := float(map.tile_set.tile_size.x) * map.global_scale.x
	var span := int(ceil(float(sweep["reach"]) / maxf(tile, 1.0))) + 1
	var center := map.local_to_map(map.to_local(_i.player.global_position))
	var found: Array[Vector2i] = []
	for y in range(center.y - span, center.y + span + 1):
		for x in range(center.x - span, center.x + span + 1):
			var cell := Vector2i(x, y)
			if (
				_i.cell_in_chop_sweep(cell, sweep)
				and (map.choppable(cell) or map.mineable_rock(cell))
			):
				found.append(cell)
	var origin := _i.player.global_position
	found.sort_custom(
		func(a: Vector2i, b: Vector2i) -> bool:
			var da := origin.distance_squared_to(_i.cell_center(a))
			var db := origin.distance_squared_to(_i.cell_center(b))
			if da != db:
				return da < db
			if a.y != b.y:
				return a.y < b.y
			return a.x < b.x
	)
	return found


func enqueue(cells: Array[Vector2i]) -> void:
	## One gesture fills the queue. A later tap or drag does not add to it.
	if chopping() or not _queue.is_empty():
		return
	_hold_origin = false
	for cell in cells:
		if not _queue.has(cell):
			_queue.append(cell)
	_start_queued()


func sweep_cells() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if chopping():
		out.append(chop_cell)
	out.append_array(_queue)
	return out


func _start_queued() -> void:
	if _hold_origin and _gesture_cancelled():
		_queue.clear()
		_hold_origin = false
		return
	if _remote_cell != null and not _queue.is_empty():
		return
	while not _queue.is_empty():
		var cell: Vector2i = _queue.pop_front()
		if start_chop(cell):
			return
	_hold_origin = false


func cancel_chop() -> void:
	## Stop chopping and give the hero back the walk sprite.
	if not chopping():
		return
	_i.show_host_harvest(chop_cell, "")
	chop_time = -1.0
	_walking_chop = false
	if _queue.is_empty():
		_hold_origin = false
	_end_hit()
	_pose()


func _player_dead() -> bool:
	return Interaction.player_dead(_i.player)


func ask_host(cell: Vector2i) -> void:
	## Client: remember the plant and ask the host. The fall waits (#350).
	_remote_cell = cell
	_remote_deadline_ms = Time.get_ticks_msec() + REMOTE_REPLY_TIMEOUT_MS
	if chop_type != null:
		_awaiting[cell] = [chop_type, _sprites]
	_i.request_cut.rpc_id(1, cell)


func confirm_cut(cell: Vector2i) -> void:
	## The host accepted `cell`: play the fall and pickup now.
	if not _awaiting.has(cell):
		return
	var cut: Array = _awaiting[cell]
	_awaiting.erase(cell)
	_play_fell(cell, cut[0], cut[1])


func refuse_cut(cell: Vector2i) -> void:
	## The host refused `cell`: the plant stays and no fall plays.
	if _remote_cell == cell and chopping() and chop_cell == cell:
		cancel_chop()
	finish_remote_chop(cell)


func finish_remote_chop(cell: Vector2i) -> void:
	_awaiting.erase(cell)
	if _remote_cell == cell:
		_remote_cell = null


func _play(
	streams: Array[AudioStream], player: AudioStreamPlayer2D = null, avoid: AudioStream = null
) -> void:
	## One of `streams` at random on `player` (default _sfx), not `avoid`.
	_play_at(chop_cell, streams, player, avoid)


func _play_at(
	cell: Vector2i,
	streams: Array[AudioStream],
	player: AudioStreamPlayer2D = null,
	avoid: AudioStream = null
) -> void:
	if streams.is_empty():
		return
	if player == null:
		player = _sfx
	var pick := randi() % streams.size()
	if avoid != null and streams.size() > 1 and streams[pick] == avoid:
		pick = (pick + 1 + randi() % (streams.size() - 1)) % streams.size()
	player.stream = streams[pick]
	player.position = _i.to_local(_i.cell_center(cell))
	player.pitch_scale = randf_range(0.93, 1.07)
	player.play()
	sfx_log.append(player.stream)


func _on_hit() -> void:
	## An impact on chop_cell: its hit sounds, hit sheet and hit fx.
	_play(chop_type.hit_sounds, _sfx, _last_hit_sound if chop_type.hit_no_repeat else null)
	_last_hit_sound = _sfx.stream
	_play(chop_type.hit_layer_sounds, _sfx_layer)
	if chop_hits == _target_hits:
		_play(chop_type.last_hit_sounds, _sfx_last)
	var corner := (
		_i.to_local(_i.cell_center(chop_cell)) - Vector2(_i.world_map.tile_set.tile_size) / 2.0
	)
	if _sprites.hit_sheet:
		_end_hit()
		_hidden_cell = chop_cell
		_sprites.set_hit_tiles(_i.world_map, chop_cell, true)
		var size := _i.world_map.tile_set.tile_size
		_hit.texture = _sprites.hit_sheet
		_hit.hframes = _sprites.hit_sheet.get_width() / size.x
		var rows := _sprites.idle_tiles.size()
		_hit.vframes = _sprites.hit_sheet.get_height() / (size.y * rows)
		_hit.frame_coords = Vector2i(0, _sprites.hit_row)
		_hit.position = corner - Vector2(0, size.y * (rows - 1))
		_hit.visible = true
		_hit_time = 0.0
	if _sprites.fx_sheet:
		_fx.texture = _sprites.fx_sheet
		_fx.hframes = 4
		_fx.frame = 0
		_fx.position = corner
		_fx.visible = true
		_fx_time = 0.0
		_fx_fell = false


func _on_fell() -> void:
	## chop_cell just became its stump and gave its yields: fall and pickup
	## sounds, puff or fx falling frames.
	_play_fell(chop_cell, chop_type, _sprites)


func _play_fell(cell: Vector2i, type: InteractableType, sprites: ChopSprites) -> void:
	## Fall and pickup for `cell`, plus the puff and falling frames when this
	## chop still owns the effect sprites (a later plant in the queue does).
	fell_count += 1
	_play_at(cell, type.fell_sounds, _sfx_fell if type.fell_own_player else _sfx)
	if not type.yields.is_empty():
		_play_at(cell, type.pickup_sounds, _sfx_pickup)
	if chopping() and chop_cell != cell:
		return
	if _hidden_cell == cell:
		_end_hit()
	var corner := _i.to_local(_i.cell_center(cell)) - Vector2(_i.world_map.tile_set.tile_size) / 2.0
	if type.fell_puff:
		_puff.position = _i.to_local(_i.cell_center(cell))
		_puff.frame = 0
		_puff.visible = true
		_puff_time = 0.0
	if sprites.fx_sheet:
		_fx.texture = sprites.fx_sheet
		_fx.hframes = 4
		_fx.frame = FX_FELL_FRAMES[0][0]
		_fx.position = corner
		_fx.visible = true
		_fx_time = 0.0
		_fx_fell = true


func _end_hit() -> void:
	## Stop the hit sheet and show the plant's own tile again, if it is still there.
	if _hit_time < 0.0:
		return
	_hit_time = -1.0
	_hit.visible = false
	_sprites.set_hit_tiles(_i.world_map, _hidden_cell, false)


func _step_fx(delta: float) -> void:
	if _puff_time >= 0.0:
		_puff_time += delta
		var frame := int(_puff_time * MobCatalog.PUFF_FPS)
		_puff.visible = frame < MobCatalog.PUFF_FRAMES
		_puff.frame = mini(frame, MobCatalog.PUFF_FRAMES - 1)
		if not _puff.visible:
			_puff_time = -1.0
	if _hit_time >= 0.0:
		_hit_time += delta
		var frame := int(_hit_time / HIT_FRAME_TIME)
		if frame >= _hit.hframes:
			_end_hit()
		else:
			_hit.frame_coords = Vector2i(frame, _sprites.hit_row)
	if _fx_time >= 0.0:
		_fx_time += delta
		var frame := -1
		if not _fx_fell:
			frame = int(_fx_time / HIT_FRAME_TIME) if _fx_time < 2 * HIT_FRAME_TIME else -1
		else:
			var t := _fx_time
			for step in FX_FELL_FRAMES:
				if t < step[1]:
					frame = step[0]
					break
				t -= step[1]
		_fx.visible = frame >= 0
		if frame >= 0:
			_fx.frame = frame
		else:
			_fx_time = -1.0


func _pose() -> void:
	if _i.player == null or not _i.player.has_method("set_chop_pose"):
		return
	_i.player.set_chop_pose(_chop_facing, pose_column(chop_time) if chopping() else -1)


func _sound_player() -> AudioStreamPlayer2D:
	var player := AudioStreamPlayer2D.new()
	player.bus = &"SFX"
	player.volume_db = -8.0
	_i.add_child(player)
	return player


func _sheet_sprite() -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.centered = false
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.visible = false
	_i.add_child(sprite)
	return sprite
