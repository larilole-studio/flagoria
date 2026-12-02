class_name SawmillProduction
extends "res://Scripts/mechanics/structures/placement_production.gd"
## Configures the shared production clock for a sawmill placement.

const STRUCTURE_NAME := BuildCosts.NAMED_STRUCTURES[BuildCosts.SAWMILL]


func _init(map: TileMap) -> void:
	super(
		map,
		&"sawmill.cycle_seconds",
		&"sawmill.wood_per_cycle",
		Inventory.WOOD,
		&"receive_sawmill_wood"
	)


func register_sawmill(id: int) -> void:
	_register_placement(id)


func remove_sawmill(id: int) -> void:
	_remove_placement(id)
