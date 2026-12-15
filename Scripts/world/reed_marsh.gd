extends RefCounted
## Atlas selection for the visual swamp layer.

const SOURCE_ID := 1
## reed_marsh.png packs four variants per mask, in ascending mask order.
const _MASKS := [
	0,
	1,
	2,
	3,
	4,
	5,
	6,
	7,
	8,
	9,
	10,
	11,
	12,
	13,
	14,
	15,
	16,
	20,
	24,
	28,
	32,
	33,
	40,
	41,
	48,
	56,
	64,
	65,
	66,
	67,
	80,
	96,
	97,
	112,
	128,
	130,
	132,
	134,
	144,
	148,
	160,
	176,
	192,
	194,
	208,
	224,
	240,
]
const _GRASS := [TileCatalog.GRASS_A, TileCatalog.GRASS_B, TileCatalog.GRASS_C, TileCatalog.GRASS_D]
const _SIDES := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
const _CORNER := [Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(-1, -1)]


static func atlas_for(cell: Vector2i, map, terrain) -> Vector2i:
	# Use generated neighbors so edges are independent of chunk paint order.
	var mask := 0
	for i in _SIDES.size():
		if terrain.logical_ground(map, cell + _SIDES[i]) in _GRASS:
			mask |= 1 << i
	for i in _CORNER.size():
		var adjacent := (1 << i) | (1 << ((i + 1) % _SIDES.size()))
		if (mask & adjacent) == 0 and terrain.logical_ground(map, cell + _CORNER[i]) in _GRASS:
			mask |= 16 << i

	var roll := hash(cell) % 100
	var variant := 0
	if roll >= 96:
		variant = 3
	elif roll >= 84:
		variant = 2
	elif roll >= 47:
		variant = 1

	var index := _MASKS.bsearch(mask) * 4 + variant
	@warning_ignore("integer_division")
	return Vector2i(index % 16, index / 16)
