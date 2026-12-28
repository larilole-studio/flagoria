extends "res://.cursor/skills/verify-flagoria/drives/trader.gd"
## launch: --seed 11

const BOMBS := PANEL + "/Body/Bombs"
const SETTINGS := MENU_PANEL + "/Panel/Margin/Settings"
const SLIDER := SETTINGS + "/BombAimRow/Sensitivity"


func _trade(cell: Vector2i) -> void:
	var health := hero().get_node("Health") as PlayerHealth
	var offer := current_scene.get_node(BOMBS) as Button
	var panel := current_scene.get_node(PANEL) as TraderPanel
	step("equip the bomb and show the three starter bombs")
	await click(CLOSE)
	await tap_key(KEY_2)
	if health.bombs != 3:
		_fail("expected three starter bombs")
		return
	await snapshot("bomb-ammo-start")

	step("buy three bombs from the Trader")
	await grant_resources("AddWood")
	await tap_cell(cell)
	if offer.disabled or not Bounds.check(self, panel, 5):
		_fail("funded bomb offer was unavailable or outside the tooltip")
		return
	await click(BOMBS)
	if health.bombs != 6:
		_fail("Trader did not restock three bombs")
		return
	await snapshot("bomb-ammo-restock")
	await click(CLOSE)

	step("throw a bomb and show the decreased count")
	await tap("attack")
	var throws := current_scene.get_node("World/BombThrows") as BombThrows
	if not await wait_until(func() -> bool: return throws.has_phase(BombThrows.Phase.FUSE), 2.0):
		_fail("no bomb landed")
		return
	if health.bombs != 5:
		_fail("a throw did not spend one bomb")
		return
	await snapshot("bomb-ammo-thrown")

	step("open Settings and adjust Bomb Aim Sensitivity")
	await click(MENU_BUTTON)
	await click(MENU_PANEL + "/Panel/Margin/VBox/Settings")
	var slider := current_scene.get_node(SLIDER) as HSlider
	var original := slider.value
	await click(SLIDER)
	if slider.value == original:
		_fail("the sensitivity slider did not change")
		return
	await snapshot("bomb-aim-sensitivity")
	done(true)
