extends RefCounted
## Shared bank silhouettes for Reed Marsh and the two sand fringes.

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


static func neighbor_mask(neighbors: Array[Vector2i], ground: Vector2i) -> int:
	# Sides N/E/S/W first, then corners NE/SE/SW/NW.
	var mask := 0
	for i in 4:
		if neighbors[i] == ground:
			mask |= 1 << i
	for i in 4:
		var adjacent := (1 << i) | (1 << ((i + 1) % 4))
		if (mask & adjacent) == 0 and neighbors[i + 4] == ground:
			mask |= 16 << i
	return mask


static func fringe_atlas(mask: int, marsh: bool) -> Vector2i:
	# One bank silhouette per mask, appended after the four-variant marsh tiles.
	var row := 15 if marsh else 12
	var index := _MASKS.bsearch(mask)
	@warning_ignore("integer_division")
	return Vector2i(index % 16, row + index / 16)


static func atlas_for(cell: Vector2i, mask: int) -> Vector2i:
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
