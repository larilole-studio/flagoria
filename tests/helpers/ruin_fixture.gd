extends RefCounted
## A wide island with an unobstructed walk between home and a seeded ruin.

const HOME := Vector2i(0, -1)
const GATE := Vector2i(-3, 119)
const OUTSIDE := GATE + Vector2i.DOWN


static func params() -> MapGenParams:
	var result := MapGenParams.make_defaults()
	result.altitude_seed = 43
	result.moisture_seed = 44
	result.temperature_seed = 45
	result.items_seed = 46
	result.biome_seed = 47
	result.island_radius = 480
	result.altitude_frequency = 0.001
	result.moisture_frequency = 0.001
	result.biome_frequency = 0.0
	result.tree_min_chance = 0.65
	result.bush_min_chance = 0.20
	return result
