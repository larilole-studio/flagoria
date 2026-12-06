extends "res://.cursor/skills/verify-flagoria/drives/build_ballista.gd"
## launch: --seed 11

const UPGRADE_BUTTON := "CanvasLayer1/TowerUpgrade"


func after_place(map: TileMap, anchor: Vector2i) -> bool:
	step("select the owned ballista")
	await tap_key(KEY_1)
	await tap_cell(anchor + Vector2i.UP)
	var button: Button = current_scene.get_node(UPGRADE_BUTTON)
	if not await wait_until(button.is_visible_in_tree, 3.0):
		printerr("tower upgrade: selecting the flag did not show the upgrade button")
		return false
	var quote := button.get_node("ResourceAmounts") as RichTextLabel
	if " ".join(quote.get_parsed_text().split(" ", false)) != "Upgrade · 10 + 8":
		printerr("tower upgrade: incorrect price")
		return false
	await snapshot("upgrade-available")
	step("pay for the upgrade")
	await click(UPGRADE_BUTTON)
	var upgraded := await wait_until(
		func() -> bool: return map.structure_placement_at(anchor).get("upgrade_level") == 1, 3.0
	)
	await snapshot("tower-upgraded")
	return upgraded and not button.is_visible_in_tree()
