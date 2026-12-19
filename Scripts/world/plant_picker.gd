class_name PlantPicker
extends RefCounted
## Which plant or stones one walkable cell gets, from its altitude, moisture,
## chance and biome. Moved from Scripts/world/TileMap.gd, which keeps wrappers with
## the same names (plant_tile, structure_tile) and passes itself as `map` for
## the Map Settings values.

const _WorldMap := preload("res://Scripts/world/TileMap.gd")
## MapGenParams fields the picker reads from `map`; TileMap.apply_map_params copies them.
const PARAMS := [
	"bush_min_alt",
	"bush_max_alt",
	"bush_min_chance",
	"tree_min_alt",
	"tree_min_chance",
	"flower_min_alt",
	"flower_max_alt",
	"flower_min_chance",
	"pine_min_alt",
	"pine_min_moist",
	"pine_min_chance",
	"bushy_tree_min_moist",
	"swamp_bush_min_chance",
	"birch_min_chance",
	"swamp_trees",
	"cay_trees",
	"terrain_stones",
]


static func plant_tile(
	map: _WorldMap, alt: float, moist: float, chance: float, biome_id: int = BiomeCatalog.TEMPERATE
) -> Vector2i:
	## Bush, tree, bushy tree, pine or flower for one walkable cell, or NO_PLANT. With biomes
	## on, BiomeCatalog.PLANTS shifts the tree, bush, pine, bushy tree, swamp tree and swamp scrub
	## thresholds and BiomeCatalog.TERRAIN the flower one; off, no pines, bushy trees or
	## swamp scrub, Map Settings apply.
	var bush_chance := map.bush_min_chance
	var tree_chance := map.tree_min_chance
	var flower_chance := map.flower_min_chance
	if map.biome_frequency > 0.0:
		bush_chance += BiomeCatalog.plants(biome_id, "bush_chance")
		tree_chance += tree_chance_shift(map, biome_id)
		flower_chance += BiomeCatalog.terrain(biome_id, "flower_chance")
	if moist > 0 and alt > map.bush_min_alt and alt <= map.bush_max_alt and chance > bush_chance:
		return TileCatalog.BUSH
	if moist > 0 and alt > map.tree_min_alt and chance > tree_chance:
		if (
			map.biome_frequency > 0.0
			and moist > map.bushy_tree_min_moist + BiomeCatalog.plants(biome_id, "bushy_moist")
		):
			return TileCatalog.TREE_BUSHY
		return TileCatalog.TREE
	if map.biome_frequency > 0.0 and moist <= 0 and alt > map.pine_min_alt:
		# Dry high ground; the moisture floor never goes below the biome's
		# swamp threshold, so pines stay off swamp.
		var pine_moist := maxf(map.pine_min_moist, BiomeCatalog.terrain(biome_id, "swamp_moisture"))
		if (
			moist > pine_moist
			and chance > map.pine_min_chance + BiomeCatalog.plants(biome_id, "pine_chance")
		):
			return TileCatalog.PINE
	if map.biome_frequency > 0.0 and moist < BiomeCatalog.terrain(biome_id, "swamp_moisture"):
		# Swamp scrub: callers skip sand, so walkable land this wet is swamp. The
		# highest chances in a biome with swamp_tree_chance grow swamp trees.
		if (
			map.swamp_trees
			and (
				chance
				> map.swamp_bush_min_chance + BiomeCatalog.plants(biome_id, "swamp_tree_chance")
			)
		):
			return TileCatalog.TREE_BUSHY
		if chance > map.swamp_bush_min_chance + BiomeCatalog.plants(biome_id, "swamp_bush_chance"):
			return TileCatalog.BUSH
	if (
		moist > 0
		and alt > map.flower_min_alt
		and alt <= map.flower_max_alt
		and chance > flower_chance
	):
		return TileCatalog.FLOWER
	return _WorldMap.NO_PLANT


static func tree_chance_shift(map: _WorldMap, biome_id: int) -> float:
	## The biome's tree_chance, or its cay_tree_chance when that is lower and
	## cay_trees is on (cay trees on otherwise bare biomes).
	var shift := BiomeCatalog.plants(biome_id, "tree_chance")
	if map.cay_trees:
		shift = minf(shift, BiomeCatalog.plants(biome_id, "cay_tree_chance"))
	return shift


static func structure_tile(
	map: _WorldMap, alt: float, moist: float, chance: float, biome_id: int
) -> Vector2i:
	## Natural stones on an unoccupied cell, with foliage taking precedence.
	if map.biome_frequency <= 0.0:
		return _WorldMap.NO_PLANT
	var threshold := BiomeCatalog.structures(biome_id, "stone_chance")
	if map.terrain_stones:
		if alt < map.tree_min_alt:
			threshold += BiomeCatalog.LOWLAND_STONE_CHANCE_PENALTY
		if moist > 0.0:
			threshold += BiomeCatalog.MOIST_STONE_CHANCE_PENALTY
	if chance <= threshold:
		return _WorldMap.NO_PLANT
	if map.terrain_stones:
		var ground := map.ground_tile(alt, moist, chance, biome_id)
		if (
			ground
			in [TileCatalog.WATER, TileCatalog.SAND, TileCatalog.SWAMP, TileCatalog.SWAMP_SPECIAL]
		):
			return _WorldMap.NO_PLANT
	return TileCatalog.STONES
