class_name BuildCosts
extends RefCounted
## Shared wood and stone prices, affordability and construction transactions.

const PLANK := &"plank"
const WALL_BLOCK := &"wall_block"
const WALL_UPGRADE := &"wall_upgrade"
const TOWER := &"tower"
const CASTLE := &"castle"
const CASTLE_FOUNDATION := &"castle_foundation"
const FINISH_CASTLE_PRICE := Vector2i(40, 30)
const BARRACKS := &"barracks"
const MINE := &"mine"
const SAWMILL := &"sawmill"
const START_CASTLE := &"start_castle"

## Requestable named structures take one anchor cell.
const NAMED_STRUCTURES := {
	TOWER: DefenseStats.WOOD,
	CASTLE: "castle",
	BARRACKS: "barracks",
	MINE: "mine",
	SAWMILL: "sawmill",
}

const CITY_KINDS := {
	CASTLE: true,
}

const _WOOD_KEYS := {
	PLANK: &"building.plank_wood",
	WALL_BLOCK: &"building.wall_block_wood",
	TOWER: &"building.tower_wood",
	CASTLE: &"building.castle_wood",
	BARRACKS: &"building.barracks_wood",
	MINE: &"building.mine_wood",
}
const _STONE_KEYS := {
	CASTLE: &"building.castle_stone",
	BARRACKS: &"building.barracks_stone",
	SAWMILL: &"building.sawmill_stone",
}

const NOT_ENOUGH_WOOD := "not enough wood"
const NOT_ENOUGH_STONE := "not enough stone"
const NOT_ENOUGH_WOOD_AND_STONE := "not enough wood and stone"
const MULTIPLAYER_ON := "multiplayer on"
const UNKNOWN_KIND := "unknown kind"
const NOT_PLACED := "not placed"
## Spend refused after the refusal check (for example a stub inventory).
## Nothing is written (#380 item 3: charge before write, so a failed spend
## cannot leave tiles in place).
const SPEND_FAILED := "spend failed"

## Kinds that stay host-alone. Towers (#497), castles (#527) and walls (#498)
## are requested on StructureRequests. The starting castle is still placed by
## the host alone.
const HOST_ALONE := {
	START_CASTLE: true,
}


static func is_requestable(kind: StringName) -> bool:
	return kind == WALL_BLOCK or NAMED_STRUCTURES.has(kind)


static func has_price(kind: StringName) -> bool:
	return kind == START_CASTLE or _WOOD_KEYS.has(kind) or has_stone_price(kind)


static func has_stone_price(kind: StringName) -> bool:
	return _STONE_KEYS.has(kind)


static func cost(kind: StringName, units := 1) -> int:
	## Wood for `units` of `kind`; -1 for an unknown kind.
	if not _WOOD_KEYS.has(kind):
		return 0 if has_price(kind) else -1
	return int(Tuning.value(_WOOD_KEYS[kind])) * units


static func price(kind: StringName, units := 1) -> Vector2i:
	## x is wood and y is stone.
	var stone := int(Tuning.value(_STONE_KEYS[kind])) if has_stone_price(kind) else 0
	return Vector2i(cost(kind, units), stone * units)


static func refund(kind: StringName, units := 1) -> Vector2i:
	if not has_price(kind):
		return Vector2i.ZERO
	var amount := price(kind, units)
	var share := Tuning.value(&"building.refund_share")
	return Vector2i(floori(amount.x * share), floori(amount.y * share))


static func wall_upgrade_price(level: int) -> Vector2i:
	return Vector2i(level + 1, level + 2)


static func wall_run_quote(map: TileMap, start: Vector2i, owner: int) -> Dictionary:
	var cells: Array[Vector2i] = []
	var price := Vector2i.ZERO
	var remaining: Array[Vector2i] = [start]
	var visited := {start: true}
	while not remaining.is_empty():
		var cell: Vector2i = remaining.pop_back()
		var state: Dictionary = map.wall_state(cell)
		if state.get("owner") != owner:
			continue
		var level: int = state["level"]
		if level < WallProgression.MAX_LEVEL:
			cells.append(cell)
			price += wall_upgrade_price(level)
		for offset in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
			var neighbor: Vector2i = cell + offset
			if not visited.has(neighbor):
				visited[neighbor] = true
				remaining.append(neighbor)
	return {"cells": cells, "price": price}


static func wall_upgrade_refusal(
	state: Dictionary, peer_id: int, balance: Vector2i, price: Vector2i
) -> String:
	if state.is_empty():
		return "select a wall"
	if state.get("owner") != peer_id:
		return "wall belongs to another player"
	if price == Vector2i.ZERO:
		return "wall run is at maximum level"
	return shortage(balance, price)


static func balance(inventory: Inventory) -> Vector2i:
	return Vector2i(inventory.count_of(Inventory.WOOD), inventory.count_of(Inventory.STONE))


static func shortage(available: Vector2i, amount: Vector2i) -> String:
	if available.x < amount.x:
		return NOT_ENOUGH_WOOD_AND_STONE if available.y < amount.y else NOT_ENOUGH_WOOD
	return NOT_ENOUGH_STONE if available.y < amount.y else ""


static func credit(inventory: Inventory, amount: Vector2i) -> void:
	if amount.x > 0:
		inventory.add(Inventory.WOOD, amount.x)
	if amount.y > 0:
		inventory.add(Inventory.STONE, amount.y)


static func charge(inventory: Inventory, amount: Vector2i) -> bool:
	if amount.x < 0 or amount.y < 0 or not shortage(balance(inventory), amount).is_empty():
		return false
	if amount.x > 0 and not inventory.spend(Inventory.WOOD, amount.x):
		return false
	if amount.y > 0 and not inventory.spend(Inventory.STONE, amount.y):
		credit(inventory, Vector2i(amount.x, 0))
		return false
	return true


static func refusal(inventory: Inventory, kind: StringName, units := 1) -> String:
	if not has_price(kind):
		return UNKNOWN_KIND
	if HOST_ALONE.has(kind) and Interaction.multiplayer_on(inventory.multiplayer):
		return MULTIPLAYER_ON
	return shortage(balance(inventory), price(kind, units))


static func buy(inventory: Inventory, kind: StringName, units: int, place: Callable) -> String:
	## Charge before writing and put both resources back if the writer refuses.
	var why := refusal(inventory, kind, units)
	if why != "":
		return why
	var amount := price(kind, units)
	if not charge(inventory, amount):
		return SPEND_FAILED
	var placed: Variant = place.call()
	if (placed is bool and placed) or (placed is int and placed > 0):
		return ""
	credit(inventory, amount)
	return NOT_PLACED
