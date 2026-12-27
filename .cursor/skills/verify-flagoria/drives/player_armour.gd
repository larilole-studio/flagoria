## fixture
## launch: --seed 11
extends "res://.cursor/skills/verify-flagoria/drives/trader.gd"

const BUY_TWO := PANEL + "/Body/Armour/Two"


func run() -> void:
	if not await start_game():
		return
	var actor := hero() as CharacterBody2D
	var health := actor.get_node("Health") as PlayerHealth
	if not await _buy_shields(actor, health):
		return

	step("hold position while a seeded slime makes contact")
	var mobs := current_scene.get_node("World/Mobs") as MobSpawner
	var slime := (
		(
			mobs
			. spawner
			. spawn(
				{
					"name": "armour_slime",
					"type": MobCatalog.SLIME,
					"pos": mobs.to_local(actor.global_position + Vector2(4, 0)),
					"seed": 11,
					"damage": 1,
				}
			)
		)
		as Mob
	)
	if slime == null or not await wait_until(func() -> bool: return health.armour == 3, 5.0):
		_fail("armour: expected 3 shield half-hearts after contact, got %d" % health.armour)
		return
	await snapshot("shield-heart-half")
	if not await wait_until(func() -> bool: return health.armour == 0, 6.0):
		_fail("armour: shield hearts did not break")
		return
	await snapshot("shield-hearts-broken")
	done(health.health == 6)


func _buy_shields(actor: CharacterBody2D, health: PlayerHealth) -> bool:
	var map := current_scene.get_node(WORLD_MAP) as TileMap
	var post := current_scene.get_node("World/Traders") as TraderPost
	var merchant := post.trader()
	if merchant == null:
		return _fail("armour: no trader")
	var cell := map.local_to_map(map.to_local(merchant.global_position))
	await grant_resources("AddWood")
	step("walk to the Trader and buy two shield hearts")
	if not await _approach(map, cell, actor, merchant):
		return _fail("armour: could not reach the Trader")
	await tap_cell(cell)
	var panel := current_scene.get_node(PANEL) as TraderPanel
	if not panel.visible or not Bounds.check(self, panel, 4):
		return _fail("armour: offer unavailable")
	await snapshot("trader-armour-offers")
	await click(BUY_TWO)
	if health.armour != 4 or health.health != 6:
		return _fail("armour: purchase did not equip both shield hearts")
	await click(CLOSE)
	await snapshot("shield-hearts-full")
	return true


func snapshot_state() -> Dictionary:
	var state := super.snapshot_state()
	var health := hero().get_node("Health") as PlayerHealth
	state["health_half_hearts"] = health.health
	state["armour_half_hearts"] = health.armour
	return state
