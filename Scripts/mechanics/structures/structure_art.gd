extends RefCounted
## Structure elevation sprites. The tilemap retains the gameplay footprint.

const AttachmentLayout := preload(
	"res://Scripts/mechanics/structures/structure_attachment_layout.gd"
)

const CASTLE_ART := ["castle_a", "castle_spire_2", "castle_spire_3"]
const CASTLE_PENNANT_EMBLEMS := [Vector2(58, 28), Vector2(57, 14), Vector2(57, 5)]
const FOUNDATION := preload("res://art/structures/castle_foundation.png")
const CASTLE_ELEVATION := Vector2(0, 48)
const CASTLE_SIZE := Vector2i(7, 5)
const CASTLE_OFFSETS: Array[Vector2] = [
	Vector2.ZERO, Vector2(0, 112), Vector2(112, 80), Vector2(80, 0)
]

const WheelhouseArt := preload("res://Scripts/mechanics/structures/wheelhouse_art.gd")

const PRODUCTION_SIZE := Vector2i(3, 2)
# The mine's northeast plot cell has no backing tile. Its north and east
# edges both lead diagonally to the boulder instead of ending in grass.
const MINE_FEET := [
	[Vector2(8, 11), Vector2(24, 8), Vector2(32, 12)],
	[Vector2(32, 12), Vector2(31, 24)],
	[Vector2(13, 22), Vector2(24, 27), Vector2(32, 26)],
	[Vector2(9, 12), Vector2(12, 23)],
]
const MILL_FEET := [
	[Vector2(13, 8), Vector2(24, 5), Vector2(36, 8)],
	[Vector2(35, 9), Vector2(42, 24)],
	[Vector2(9, 26), Vector2(24, 25), Vector2(38, 26)],
	[Vector2(10, 10), Vector2(9, 24)],
]

const TOWER := DefenseStats.WOOD
const TOWER_ELEVATION := 16.0
# Every faction's tower texture has three transparent rows below the stone base.
const TOWER_BOTTOM_PADDING := 3.0
const TOWER_BLUE := preload("res://art/structures/tower_blue.png")
const TOWER_ART := ["tower", "tower_garrison_2", "tower_garrison_3"]

const OwnerCloth := preload("res://Scripts/mechanics/structures/structure_owner_cloth.gd")

const MINE_BADGE := Vector2(6, 7)
const MILL_BADGE := Vector2(11, 12)
var _map: TileMap
var _sprites: Dictionary[int, Sprite2D] = {}
var _tower_origins: Dictionary[int, Vector2i] = {}
var _castles: Dictionary[int, Sprite2D] = {}
var _production: Dictionary[int, Dictionary] = {}
var _attachments: Dictionary[int, Node2D] = {}
var _wall_joins: Dictionary[int, Array] = {}
var _presentations: Dictionary[int, Array] = {}
var _upgrades: Dictionary[int, int] = {}


func _init(map: TileMap) -> void:
	_map = map


func attach(id: int, kind: String, top_left: Vector2i, owner: int, turns: int) -> void:
	match kind:
		"castle":
			_attach_castle(id, top_left, owner, turns)
		"barracks":
			var tile := Vector2(_map.tile_set.tile_size)
			var origin := _map.map_to_local(top_left) - tile * 0.5
			var offsets := [Vector2.ZERO, Vector2(0, 5), Vector2(5, 4), Vector2(4, 0)]
			_attach(id, origin + offsets[turns] * tile, FootprintOrientation.angle_rad(turns))
			update_owner(id, owner, kind)
		"castle_foundation":
			var tile := Vector2(_map.tile_set.tile_size)
			var origin := _map.map_to_local(top_left) - tile * 0.5 + CASTLE_OFFSETS[turns]
			_attach(id, origin, FootprintOrientation.angle_rad(turns))
			_sprites[id].texture = FOUNDATION
			_sprites[id].z_index = _map.get_layer_z_index(2)
		TOWER:
			_attach_tower(id, top_left)
			update_owner(id, owner, kind)
			set_tower_level(id, 0, 0)
		"mine", "sawmill":
			_remember_production(id, kind == "mine", top_left, turns)


func _remember_production(id: int, mine: bool, top_left: Vector2i, turns: int) -> void:
	_production[id] = AttachmentLayout.production_layout(_map, top_left, mine, turns)


func _attach_castle(id: int, top_left: Vector2i, owner: int, turns: int) -> void:
	_attach(id, castle_position(_map, top_left, turns), FootprintOrientation.angle_rad(turns))
	update_owner(id, owner, "castle")
	_castles[id] = _sprites[id]
	_sprites[id].set_meta(StructureTap.PLACEMENT_ID, id)


func _attach_tower(id: int, top_left: Vector2i) -> void:
	# The camera always sees the upright tower. The marker shows the plot's facing.
	_attach(id, tower_position(_map, top_left), 0.0)
	_tower_origins[id] = top_left
	_sprites[id].set_meta(StructureTap.PLACEMENT_ID, id)


func _attach(id: int, at: Vector2, angle: float) -> void:
	var sprite := Sprite2D.new()
	sprite.centered = false
	sprite.position = at
	sprite.rotation = angle
	sprite.z_index = _map.get_layer_z_index(1)
	_map.add_child(sprite)
	_sprites[id] = sprite


func has_sprite(id: int) -> bool:
	return _sprites.has(id)


func tower_front_y(id: int) -> float:
	if not _tower_origins.has(id):
		return INF
	var sprite := _sprites[id]
	return sprite.position.y + sprite.texture.get_height() - TOWER_BOTTOM_PADDING


func tower_roof_lift(id: int) -> int:
	return _sprites[id].texture.get_height() - TOWER_BLUE.get_height()


func set_tower_level(id: int, level: int, previous: int) -> void:
	var sprite: Sprite2D = _sprites.get(id)
	if sprite != null:
		_upgrades[id] = level
		if DefenseStats.tier(previous) != DefenseStats.tier(level):
			_apply_appearance(id, _presentations[id][0], TOWER, null)
		sprite.self_modulate = tower_tint(level)
		set_level_marker(sprite, level, Vector2(32, 2))


func set_forge_building_level(id: int, level: int) -> void:
	_upgrades[id] = level
	var placement := _presentations[id]
	_apply_appearance(id, placement[0], placement[1], placement[2])


func set_level_marker(sprite: Node2D, level: int, offset := Vector2(-10, -22)) -> void:
	if sprite == null:
		return
	var label := sprite.get_node_or_null("LevelMarker") as Label
	if label == null:
		label = Label.new()
		label.name = "LevelMarker"
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.rotation = -sprite.rotation
		label.z_index = 2
		label.add_theme_font_size_override("font_size", 10)
		label.add_theme_constant_override("outline_size", 3)
		sprite.add_child(label)
	label.position = offset
	label.modulate = sprite.self_modulate
	label.text = "Lv %d" % (level + 1)


func attach_production(id: int, kind: String, owner: int, sprite: AnimatedSprite2D) -> void:
	var source := MineCart.SHEET if kind == "mine" else SawmillAnim.SHEET
	WheelhouseArt.remember_base(source.resource_path, sprite.sprite_frames)
	set_level_marker(sprite, 0)
	_place_production_shadow(id, sprite, source.resource_path)
	update_owner(id, owner, kind, sprite)


func set_production_level(
	id: int, kind: String, sprite: AnimatedSprite2D, level: int, previous: int
) -> void:
	var tier := BuildingLevels.production_tier(level)
	set_level_marker(sprite, level, Vector2(-10, -22 - 7 * (tier - 1)))
	if tier == BuildingLevels.production_tier(previous):
		return
	var path := WheelhouseArt.apply_tier(kind, sprite, tier)
	_place_production_shadow(id, sprite, path)


func _place_production_shadow(id: int, sprite: AnimatedSprite2D, path: String) -> void:
	var shadows := GroundShadows.for_map(_map)
	if shadows != null:
		shadows.place_sprite(id, sprite, path, sprite.offset)


func update_owner(id: int, owner: int, kind: String, production: AnimatedSprite2D = null) -> void:
	if kind == BuildCosts.CASTLE_FOUNDATION or (not _sprites.has(id) and production == null):
		return
	var sessions := PlayerAppearance.sessions_for(_map)
	if sessions != null and not sessions.appearances_changed.is_connected(_refresh_appearances):
		sessions.appearances_changed.connect(_refresh_appearances)
	_presentations[id] = [owner, kind, production]
	_apply_appearance(id, owner, kind, production)


func _refresh_appearances() -> void:
	for id in _presentations:
		var placement := _presentations[id]
		_apply_appearance(id, placement[0], placement[1], placement[2])


func _apply_appearance(id: int, owner: int, kind: String, production: AnimatedSprite2D) -> void:
	var appearance := PlayerAppearance.for_node(_map, owner)
	if production != null:
		var mount := (
			MINE_BADGE - MineCart.FOOTPRINT_CENTER
			if kind == "mine"
			else MILL_BADGE - SawmillAnim.FOOTPRINT_CENTER
		)
		OwnerCloth.update_badge(appearance, production, mount)
		return
	var sprite := _sprites[id]
	var color: String = appearance.get("color", "")
	var art_owner := owner if owner <= 0 else (2 if color == "red" else 1)
	var texture: Texture2D
	var upgrade: int = _upgrades.get(id, 0)
	if kind == "castle":
		texture = castle_texture(art_owner, upgrade)
		var tier := BuildingLevels.castle_tier(upgrade)
		OwnerCloth.update_emblem(sprite, CASTLE_PENNANT_EMBLEMS[tier - 1], appearance, 0)
	elif kind == "barracks" and BuildingLevels.can_forge(kind, upgrade):
		var team := "neutral" if art_owner <= 0 else ("blue" if art_owner == 1 else "red")
		texture = load("res://art/structures/barracks_armour_%s.png" % team) as Texture2D
	elif DefenseStats.TYPES.has(kind):
		texture = tower_texture(art_owner, upgrade)
		sprite.position = tower_position(_map, _tower_origins[id])
		sprite.position.y -= texture.get_height() - TOWER_BLUE.get_height()
	sprite.material = OwnerCloth.material_for(color)
	if sprite.texture == texture:
		return
	sprite.texture = texture
	var shadows := GroundShadows.for_map(_map)
	if shadows != null:
		shadows.place_sprite(id, sprite, texture.resource_path)


static func castle_texture(owner: int, upgrade := 0) -> Texture2D:
	var tier := BuildingLevels.castle_tier(upgrade)
	var team := "neutral" if owner <= 0 else ("blue" if owner == 1 else "red")
	return load("res://art/structures/%s_%s.png" % [CASTLE_ART[tier - 1], team]) as Texture2D


static func castle_position(map: TileMap, top_left: Vector2i, turns: int = 0) -> Vector2:
	var tile := Vector2(map.tile_set.tile_size)
	var base := map.map_to_local(top_left) - tile / 2.0 + CASTLE_OFFSETS[turns]
	# Raise the sprite from the footprint's feet. Wall joins keep the plot origin.
	return base - CASTLE_ELEVATION.rotated(FootprintOrientation.angle_rad(turns))


static func tower_texture(owner: int, upgrade := 0) -> Texture2D:
	var team: String = {1: "blue", 0: "neutral", -1: "mobs"}.get(owner, "red")
	var art: String = TOWER_ART[DefenseStats.tier(upgrade) - 1]
	return load("res://art/structures/%s_%s.png" % [art, team]) as Texture2D


static func tower_tint(level: int) -> Color:
	return Color(0.64, 0.83, 1.0) if level == DefenseStats.BALLISTA_LEVEL else Color.WHITE


static func tower_position(map: TileMap, top_left: Vector2i) -> Vector2:
	var tile := Vector2(map.tile_set.tile_size)
	return map.map_to_local(top_left) - tile / 2.0 - Vector2(0, TOWER_ELEVATION)


func sync_wall_joins(walls: Dictionary) -> void:
	for id: int in _tower_origins:
		var origin := _tower_origins[id]
		var joins := []
		for offset: Vector2i in WallSolver.RING_AT:
			for side: String in WallSolver.RING_ARMS[WallSolver.RING_AT[offset]]:
				var step := WallSolver.STEPS["NESW".find(side)]
				var neighbor: Dictionary = walls.get(origin + offset + step, {})
				if not neighbor.is_empty():
					var stone: bool = neighbor["family"] == WallSolver.STONE
					joins.append([offset, step, stone, neighbor.get("gate", false)])
		var at := _map.map_to_local(origin) - Vector2(8, 8)
		_update_joins(id, "TowerFoundation", Transform2D(0.0, at), joins, _draw_foundation)
	for id: int in _castles:
		var castle_transform := _castles[id].transform.translated_local(CASTLE_ELEVATION)
		var joins := _castle_joins(castle_transform, walls)
		_update_joins(
			id,
			"CastleAttachments",
			castle_transform,
			joins,
			_draw_castle_joins,
			_map.get_layer_z_index(1)
		)

	for id: int in _production:
		var plot: Dictionary = _production[id]
		var joins := _production_joins(plot, walls)
		_update_joins(id, "ProductionAttachments", plot["pose"], joins, _draw_production_joins, -1)


func _production_joins(plot: Dictionary, walls: Dictionary) -> Array:
	var joins := []
	var pose: Transform2D = plot["pose"]
	var mine: bool = plot["mine"]
	var feet: Array = MINE_FEET if mine else MILL_FEET
	var shift: Vector2 = plot["art_shift"]
	for side in WallSolver.STEPS.size():
		var step := WallSolver.STEPS[side]
		for index in feet[side].size():
			var offset := AttachmentLayout.join_cell(step, index, PRODUCTION_SIZE)
			var center := Vector2(offset * 16) + Vector2(8, 8)
			var neighbor := _map.local_to_map(pose * (center + Vector2(step * 16)))
			var wall: Dictionary = walls.get(neighbor, {})
			var family: String = wall.get("family", "")
			if family != WallSolver.PALISADE and family != WallSolver.STONE:
				continue
			var footing: Vector2 = feet[side][index] + shift
			var apron: bool = wall.get("gate", false) or (step == Vector2i.DOWN and index == 1)
			var reach := 6 if family == WallSolver.STONE else 4
			joins.append(
				[
					center + Vector2(step * (8 + reach)),
					footing,
					step,
					mine,
					apron,
					side,
					index,
					reach,
					neighbor
				]
			)
	return joins


static func _draw_production_joins(attachment: Node2D, joins: Array) -> void:
	for join: Array in joins:
		var end: Vector2 = join[0]
		var footing: Vector2 = join[1]
		var step: Vector2i = join[2]
		var mine: bool = join[3]
		var apron: bool = join[4]
		var across := Vector2(-step.y, step.x) * (6.0 if apron else 3.0)
		var outline := Color("#393747") if mine else Color("#49342c")
		var face := Color("#858da0") if mine else Color("#a36b41")
		var cap := Color("#b7b9c6") if mine else Color("#d6a369")
		_draw_attachment_face(
			attachment, footing - across, end - across, end + across, footing + across, outline
		)
		var inset := across * (0.83 if apron else 0.67)
		_draw_attachment_face(
			attachment, footing - inset, end - inset, end + inset, footing + inset, face
		)
		_draw_attachment_face(attachment, footing - inset, end - inset, end, footing, cap)


func _castle_joins(plot: Transform2D, walls: Dictionary) -> Array:
	var joins := []
	# Use the sprite's local axes so joins also follow legacy rotated plots.
	for step in WallSolver.STEPS:
		var side_length := CASTLE_SIZE.x if step.x == 0 else CASTLE_SIZE.y
		for index in side_length:
			var offset := AttachmentLayout.join_cell(step, index, CASTLE_SIZE)
			var center := Vector2(offset * 16 + Vector2i(8, 8))
			var neighbor := _map.local_to_map(plot * (center + Vector2(step * 16)))
			var wall: Dictionary = walls.get(neighbor, {})
			var family: String = wall.get("family", "")
			if (
				family == WallSolver.PALISADE
				or (family == WallSolver.STONE and not wall.get("gate", false))
			):
				joins.append([center, step])
	return joins


func _update_joins(
	id: int, node_name: String, pose: Transform2D, joins: Array, draw_joins: Callable, z := 0
) -> void:
	if joins == _wall_joins.get(id, []):
		return
	_wall_joins[id] = joins
	_erase_attachment(id)
	if joins.is_empty():
		return
	var attachment := Node2D.new()
	attachment.name = "%s%d" % [node_name, id]
	attachment.transform = pose
	attachment.z_index = z
	attachment.draw.connect(draw_joins.bind(attachment, joins))
	_map.add_child(attachment)
	if _sprites.has(id):
		_map.move_child(attachment, _sprites[id].get_index())
	_attachments[id] = attachment


static func _draw_castle_joins(attachment: Node2D, joins: Array) -> void:
	for join: Array in joins:
		var center: Vector2 = join[0]
		var step: Vector2i = join[1]
		var end := center + Vector2(step * 9)
		var footing := center
		# Tuck each footing into the elevated castle silhouette. The other end
		# overlaps the visible wall by a pixel at the shared tile edge.
		if step.x != 0:
			footing.x = 34.0 if step.x < 0 else 78.0
		else:
			footing.x = clampf(center.x, 25.0, 87.0)
			footing.y = 42.0 if step.y < 0 else 75.0
		var across := Vector2(-step.y, step.x) * 4.0
		_draw_attachment_face(
			attachment,
			footing - across,
			end - across,
			end + across,
			footing + across,
			Color("#363b50")
		)
		var inset := across * 0.75
		_draw_attachment_face(
			attachment, footing - inset, end - inset, end + inset, footing + inset, Color("#8c95a6")
		)


static func _draw_foundation(foundation: Node2D, joins: Array) -> void:
	for join: Array in joins:
		_draw_foundation_piece(foundation, join[0], join[1], join[2], join[2] and join[3])


static func _draw_foundation_piece(
	foundation: Node2D, offset: Vector2i, step: Vector2i, stone: bool, gate: bool
) -> void:
	var shape := AttachmentLayout.foundation_shape(offset, step, stone, gate)
	var footing := shape[0]
	var end := shape[1]
	var across := shape[2]
	var face := Vector2(0, 2) if step.x != 0 else Vector2(1, 0)
	_draw_attachment_face(
		foundation,
		footing - across,
		end - across,
		end + across + face,
		footing + across + face,
		Color("#363b50")
	)
	_draw_attachment_face(
		foundation,
		footing - across + face,
		end - across + face,
		end + across,
		footing + across,
		Color("#a4a7b3")
	)
	_draw_attachment_face(
		foundation, footing, end, end + across, footing + across, Color("#737b90")
	)
	if stone and step.y > 0:
		for y in range(int(footing.y) + 4, int(end.y), 5):
			var seam := Vector2(footing.x, y)
			_draw_attachment_face(
				foundation,
				seam - across + face,
				seam + across,
				seam + across + Vector2.DOWN,
				seam - across + face + Vector2.DOWN,
				Color("#525970")
			)


static func _draw_attachment_face(
	foundation: Node2D, a: Vector2, b: Vector2, c: Vector2, d: Vector2, color: Color
) -> void:
	foundation.draw_colored_polygon(PackedVector2Array([a, b, c, d]), color)


func erase(id: int) -> void:
	var shadows := GroundShadows.for_map(_map)
	if shadows != null:
		shadows.erase_sprite(id)
	_erase_attachment(id)
	_wall_joins.erase(id)
	_presentations.erase(id)
	_upgrades.erase(id)
	_production.erase(id)
	_tower_origins.erase(id)
	_castles.erase(id)
	if _sprites.has(id):
		var sprite := _sprites[id]
		_map.remove_child(sprite)
		sprite.queue_free()
		_sprites.erase(id)


func _erase_attachment(id: int) -> void:
	if _attachments.has(id):
		_map.remove_child(_attachments[id])
		_attachments[id].queue_free()
		_attachments.erase(id)


func clear() -> void:
	for id: int in _sprites.keys():
		erase(id)
	for id: int in _production.keys():
		erase(id)
