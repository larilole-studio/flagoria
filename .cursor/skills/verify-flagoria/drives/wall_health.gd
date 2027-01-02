## fixture
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## launch: --seed 11

const Walk := preload("res://.cursor/skills/verify-flagoria/bin/walk_cells.gd")
const BuildDrag := preload("res://.cursor/skills/verify-flagoria/bin/build_drag.gd")
const NO_SITE := Vector2i(1 << 20, 0)

var _map: TileMap


func run() -> void:
	if not await start_game():
		done(false)
		return
	_map = current_scene.get_node(WORLD_MAP)
	await tap_key(KEY_1)
	var wood := _place_line()
	if wood == NO_SITE or not await _breach(wood, "wood", 14, [11, 8, 5, 2, -1], 2):
		done(false)
		return
	var stone := _place_line(6)
	if (
		stone == NO_SITE
		or not await _breach(stone, "stone", 28, [25, 22, 19, 16, 13, 10, 7, 4, 1, -1], 7)
	):
		done(false)
		return
	var ironbound := _place_line(11)
	done(
		(
			ironbound != NO_SITE
			and await _breach(
				ironbound,
				"ironbound",
				42,
				[39, 36, 33, 30, 27, 24, 21, 18, 15, 12, 9, 6, 3, -1],
				12
			)
		)
	)


func _place_line(level := 1) -> Vector2i:
	var here := Walk.cell_at(_map, hero())
	for offset in range(2, 12):
		for dy in [-offset, offset]:
			var cell := here + Vector2i(0, dy)
			var stand := cell + Vector2i.DOWN
			var line: Array[Vector2i] = [cell + Vector2i.LEFT, cell, cell + Vector2i.RIGHT]
			if (
				not _map.predicted_clear(stand)
				or not line.all(func(c: Vector2i) -> bool: return _map.predicted_clear(c))
				or Walk.route(_map, here, stand, 1, line).is_empty()
			):
				continue
			if _map.place_wall_cells(line, 1):
				for segment in line:
					for _step in range(1, level):
						if not _map.upgrade_wall_cell(segment):
							return NO_SITE
				return cell
	printerr("wall_health: no clear wall line within walking distance")
	return NO_SITE


func _breach(
	cell: Vector2i, material: String, starting_hp: int, hits: Array[int], critical: int
) -> bool:
	step("Approach intact " + material)
	if (
		not await Walk.follow(self, _map, hero(), cell + Vector2i.DOWN)
		or _map.wall_hp(cell) != starting_hp
		or WallImpact.health_bar_alpha(_map, cell) != 0.0
	):
		printerr("wall_health: expected intact ", material, " with ", starting_hp, " HP and no bar")
		return false
	await snapshot(material + "-intact")
	var button: Node = current_scene.get_node("CanvasLayer1/TouchScreenButton")
	for hp in hits:
		step("Strike %s to %d HP" % [material, hp])
		var press := root.get_final_transform() * Vector2(button.aim_center())
		var target := to_window(_map, _map.map_to_local(cell))
		var aim := target - to_window(hero(), Vector2.ZERO)
		await BuildDrag.drag_touch(self, press, press + aim.normalized() * 64.0)
		if not await wait_until(func() -> bool: return _map.wall_hp(cell) == hp, 2.0):
			printerr(
				"wall_health: expected ", material, " at ", hp, " HP, got ", _map.wall_hp(cell)
			)
			return false
		if hp > 0 and WallImpact.health_bar_alpha(_map, cell) != 1.0:
			printerr("wall_health: missing bar immediately after strike")
			return false
		if hp == hits[0]:
			await snapshot(material + "-hit")
		if hp == critical and not await _check_fade(cell, material, hp):
			return false
		if not await wait_until(func() -> bool: return not hero().isAttacking, 2.0):
			return false
		for i in 8:
			await physics_frame
	match material:
		"wood":
			await snapshot("wood-breached")
		"stone":
			await snapshot("stone-breached")
		"ironbound":
			await snapshot("ironbound-breached")
	var flanks: Array[Vector2i] = [cell + Vector2i.LEFT, cell + Vector2i.RIGHT]
	return _map.erase_wall_cells(flanks)


func _check_fade(cell: Vector2i, material: String, hp: int) -> bool:
	var start := Time.get_ticks_msec()
	await snapshot(material + "-critical")
	if not await wait_until(
		func() -> bool: return WallImpact.health_bar_alpha(_map, cell) < 1.0, 6.0
	):
		printerr("wall_health: bar never began fading")
		return false
	var fading: float = WallImpact.health_bar_alpha(_map, cell)
	if fading <= 0.0 or Time.get_ticks_msec() - start < 1700:
		printerr("wall_health: bar disappeared early or without fading")
		return false
	if not await wait_until(
		func() -> bool: return WallImpact.health_bar_alpha(_map, cell) == 0.0, 2.0
	):
		printerr("wall_health: bar never finished fading")
		return false
	await snapshot(material + "-critical-idle")
	return _map.wall_hp(cell) == hp
