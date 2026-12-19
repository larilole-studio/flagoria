class_name RockVariants
extends RefCounted

const STONES := Vector2i(0, 7)
const STONE_FACETED := Vector2i(8, 7)
const STONE_STEPPED := Vector2i(9, 7)
const STONE_STANDING := Vector2i(10, 7)
const STONE_ORE := Vector2i(11, 7)
const ATLAS := [STONES, STONE_FACETED, STONE_STEPPED, STONE_STANDING, STONE_ORE]


static func for_cell(world_seed: int, cell: Vector2i) -> Vector2i:
	return ATLAS[hash([world_seed, cell]) % ATLAS.size()]


static func has_atlas(atlas: Vector2i) -> bool:
	return atlas in ATLAS


static func with_pieces(core: Dictionary, source_id: int) -> Dictionary:
	var tiles := core.duplicate()
	tiles["STONE_FACETED"] = {"source_id": source_id, "atlas": STONE_FACETED}
	tiles["STONE_STEPPED"] = {"source_id": source_id, "atlas": STONE_STEPPED}
	tiles["STONE_STANDING"] = {"source_id": source_id, "atlas": STONE_STANDING}
	tiles["STONE_ORE"] = {"source_id": source_id, "atlas": STONE_ORE}
	return tiles
