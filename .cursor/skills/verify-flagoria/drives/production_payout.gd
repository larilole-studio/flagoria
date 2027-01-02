## fixture
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## launch: --seed 11

const Bounds := preload("res://.cursor/skills/verify-flagoria/bin/world_tooltip_bounds.gd")
const POPUP := "CanvasLayer1/ProductionLevel"
const PHONE := Vector2i(960, 540)


func run() -> void:
	if not await start_game():
		return
	root.size = PHONE
	await process_frame
	await process_frame
	var map: TileMap = current_scene.get_node(WORLD_MAP)
	var owner := get_multiplayer().get_unique_id()
	var origin := map.local_to_map(map.to_local(hero().global_position))
	var mine := StructurePlacer.load_named("mine")
	var flag := StructurePlacer.load_named("tower_wood")
	var site := _find_plot(map, origin, mine, flag)
	if site.is_empty() or map.place_structure(mine, site.mine, owner, site.turns) <= 0:
		_fail("production payout: could not place the fixture mine")
		return
	step("tap the mine outside claimed land on a phone viewport")
	await tap_key(KEY_1)
	await tap_cell(site.mine)
	if not await _check_popup(false):
		done(false)
		return
	await snapshot("outside-territory")

	if (
		map.place_structure(flag, site.flag, owner, site.turns) <= 0
		or not map.place_wall_cells(site.ring, owner)
	):
		_fail("production payout: could not enclose the fixture mine")
		return
	step("observe the same mine popup once its cell counts toward land score")
	var direct := await _check_popup(true)
	if direct:
		await snapshot("inside-territory")
	done(direct)


func _find_plot(map: TileMap, origin: Vector2i, mine: Structure, tower: Structure) -> Dictionary:
	for turns in 4:
		var angle := FootprintOrientation.angle_rad(turns)
		for shift in [0, -1, 1, -2, 2]:
			var cells: Array[Vector2i] = []
			var ring: Array[Vector2i] = []
			for y in range(1, 6):
				for x in range(-4, 5):
					var cell := origin + Vector2i(Vector2(x + shift, y).rotated(angle).round())
					cells.append(cell)
					if x in [-4, 4] or y in [1, 5]:
						ring.append(cell)
			if not cells.all(
				func(cell: Vector2i) -> bool:
					return (
						map.structure_placement_at(cell).is_empty()
						and not map.has_wall(cell)
						and map.ground_is_walkable(map.predict_cell(cell)[0])
					)
			):
				continue
			for cell in cells:
				map.cut_grown(cell)
				if not map.pick_decor(cell):
					map.destroy_decor(cell)
			var target := origin + Vector2i(Vector2(2 + shift, 3).rotated(angle).round())
			var flag := origin + Vector2i(Vector2(-2 + shift, 4).rotated(angle).round())
			if (
				map.can_place_structure(mine, target, turns).is_empty()
				and map.can_place_structure(tower, flag, turns).is_empty()
			):
				return {"mine": target, "flag": flag, "ring": ring, "turns": turns}
	return {}


func _check_popup(direct: bool) -> bool:
	var popup := current_scene.get_node(POPUP) as WorldTooltip
	var payout := popup.get_node("Rows/ProductionPayout") as RichTextLabel
	var collect := popup.get_node("Rows/CollectProduction") as Button
	var label := "Auto-deposits to your bar" if direct else "Stockpile"
	var shown := await wait_until(
		func() -> bool:
			return (
				payout.is_visible_in_tree()
				and payout.get_parsed_text().begins_with(label)
				and collect.is_visible_in_tree() == (not direct)
			),
		3.0
	)
	if not shown or root.size != PHONE or not Bounds.check(self, popup, 2 if direct else 3):
		printerr("production payout: wrong popup layout for ", label)
		return false
	return true
