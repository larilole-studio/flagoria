class_name SoldierFormations
extends RefCounted
## Replace nearby idle soldiers with one replicated formation. Split pooled HP
## into the largest surviving formations after each lost member.

const SQUAD := 5
const COMPANY := 20
const MOVE_SEARCH_CELLS := 3
const MOVE_COORD_LIMIT := 1 << 20
const ATTACK_PICK_RADIUS := 24.0
const GROUP_RADIUS := 32.0
const SPLIT_OFFSETS: Array[Vector2] = [
	Vector2.ZERO,
	Vector2(-12, 0),
	Vector2(12, 0),
	Vector2(0, -12),
	Vector2(0, 12),
	Vector2(-12, -12),
	Vector2(12, -12),
	Vector2(-12, 12),
	Vector2(12, 12)
]

const VALID_MAP_ORDERS := ["move", "guard", "attack", "follow", "hold"]
const MAX_ORDER_NAMES := 1024
const MAX_UNIT_NAME_LENGTH := 64

var _next_formation := 0


func refresh(requests: SoldierRequests) -> void:
	if not requests.multiplayer.is_server():
		return
	for soldier: Soldier in requests.soldiers():
		if not soldier.is_owned_alive(soldier.owner_peer) or soldier.member_count() == 1:
			continue
		var survivors := soldier.living_members()
		if survivors < soldier.member_count():
			_split(requests, soldier, survivors)
	_merge_detached(requests)
	_merge(requests, SQUAD, COMPANY)
	_merge(requests, 1, SQUAD)


static func order_names_fit(names: PackedStringArray) -> bool:
	if names.is_empty() or names.size() > MAX_ORDER_NAMES:
		return false
	for unit_name in names:
		if unit_name.length() > MAX_UNIT_NAME_LENGTH:
			return false
	return true


func request_move(
	requests: SoldierRequests,
	names: PackedStringArray,
	target: Vector2,
	next: String,
	sequence: int,
	send_count: int,
	expected_count: int
) -> void:
	var sender := requests.multiplayer.get_remote_sender_id()
	var world := requests.get_parent()
	var recipient: Soldier
	if ServerRequestBudget.allow_remote(world, ServerRequestBudget.Action.ORDER):
		if next in VALID_MAP_ORDERS and order_names_fit(names):
			recipient = order_at(requests, sender, names, target, next, send_count, expected_count)
	elif not ServerRequestBudget.allow_reply(world, sequence > 0):
		return
	if sequence > 0:
		var formation_name := str(recipient.name) if recipient != null and send_count > 0 else ""
		requests.receive_map_order_result.rpc_id(
			sender, sequence, recipient != null, formation_name
		)


func order_at(
	requests: SoldierRequests,
	peer: int,
	names: PackedStringArray,
	target: Vector2,
	next: String,
	send_count := 0,
	expected_count := 0
) -> Soldier:
	var world := requests.get_parent()
	var body := world.get_node_or_null(str(peer)) as Node2D
	var map := world.get_node_or_null("worldMap") as TileMap
	if (
		body == null
		or Interaction.player_dead(body)
		or map == null
		or not target.is_finite()
		or maxf(absf(target.x), absf(target.y)) > MOVE_COORD_LIMIT
	):
		return null
	var requested := {}
	for unit_name in names:
		requested[unit_name] = true
	var units := requests.soldiers().filter(
		func(unit: Soldier) -> bool:
			return unit.is_owned_alive(peer) and requested.has(str(unit.name))
	)
	if send_count != 0 or expected_count != 0:
		if next != "guard" or names.size() != 1 or units.size() != 1:
			return null
		return _send_detachment(requests, units[0], map, target, send_count, expected_count)
	if units.is_empty() or (next != "move" and units.size() != requested.size()):
		return null
	var applied := false
	match next:
		"follow", "hold":
			for unit: Soldier in units:
				unit.set_order(next)
			applied = true
		"attack":
			var enemy := SoldierTarget.at_point(world, target, peer, ATTACK_PICK_RADIUS)
			if not enemy.is_empty():
				for unit: Soldier in units:
					unit.focus_attack(enemy)
				applied = true
		"move", "guard":
			applied = _assign_positions(units, map, target, next)
	return units[0] as Soldier if applied else null


static func regroup(requests: SoldierRequests, peer: int) -> bool:
	var world := requests.get_parent()
	var body := world.get_node_or_null(str(peer)) as Node2D
	var map := world.get_node_or_null("worldMap") as TileMap
	if body == null or Interaction.player_dead(body) or map == null:
		return false
	var units := requests.soldiers().filter(
		func(unit: Soldier) -> bool: return unit.is_owned_alive(peer)
	)
	return _assign_positions(units, map, body.global_position, "regroup", false)


static func _assign_positions(
	units: Array, map: TileMap, target: Vector2, next: String, include_center := true
) -> bool:
	var destinations := _destinations(map, target, include_center)
	var assigned := false
	for unit: Soldier in units:
		for destination in destinations:
			if unit.can_stand_at(destination):
				unit.move_to(destination, next)
				destinations.erase(destination)
				assigned = true
				break
	return assigned


static func _destinations(map: TileMap, target: Vector2, include_center := true) -> Array[Vector2]:
	var cell := map.local_to_map(map.to_local(target))
	var offsets: Array[Vector2i] = []
	if include_center:
		offsets.append(Vector2i.ZERO)
	for radius in range(1, MOVE_SEARCH_CELLS + 1):
		for y in range(-radius, radius + 1):
			for x in range(-radius, radius + 1):
				if maxi(absi(x), absi(y)) == radius:
					offsets.append(Vector2i(x, y))
	offsets.sort_custom(
		func(a: Vector2i, b: Vector2i) -> bool:
			return (
				map.to_global(map.map_to_local(cell + a)).distance_squared_to(target)
				< (map.to_global(map.map_to_local(cell + b)).distance_squared_to(target))
			)
	)
	var positions: Array[Vector2] = []
	for offset in offsets:
		positions.append(map.to_global(map.map_to_local(cell + offset)))
	return positions


func _send_detachment(
	requests: SoldierRequests,
	soldier: Soldier,
	map: TileMap,
	target: Vector2,
	count: int,
	expected_count: int
) -> Soldier:
	if soldier.member_count() != expected_count or count < 1:
		return null
	if (
		count > expected_count
		or soldier.hp <= (expected_count - 1) * SoldierStats.member_hp(soldier.armoured)
	):
		return null
	for destination in _destinations(map, target):
		if not soldier.can_stand_at(destination):
			continue
		if count == expected_count:
			soldier.move_to(destination, "guard")
			return soldier
		var sent_hp := count * SoldierStats.member_hp(soldier.armoured)
		var sent := _formation(
			soldier, soldier.member_anchors.slice(0, count), soldier.position, sent_hp
		)
		sent["order"] = "guard"
		sent["move_target"] = destination
		var kept := _formation(
			soldier, soldier.member_anchors.slice(count), soldier.position, soldier.hp - sent_hp
		)
		var replacements := _replace(requests, [soldier], [kept, sent])
		if replacements.is_empty():
			return null
		replacements[0].retain_order_context(soldier)
		return replacements[1]
	return null


func _merge_detached(requests: SoldierRequests) -> void:
	var following: Array[Soldier] = []
	for unit: Soldier in requests.soldiers():
		if unit.order == "follow" and unit.can_group() and unit.member_count() < COMPANY:
			following.append(unit)
	for lead: Soldier in following:
		if lead.member_count() in [1, SQUAD]:
			continue
		for mate: Soldier in following:
			if mate == lead:
				continue
			var count := lead.member_count() + mate.member_count()
			var hp := lead.hp + mate.hp
			if (
				count not in [SQUAD, COMPANY]
				or hp <= (count - 1) * SoldierStats.member_hp(lead.armoured)
			):
				continue
			if (
				lead.owner_peer != mate.owner_peer
				or lead.position.distance_squared_to(mate.position) > GROUP_RADIUS * GROUP_RADIUS
			):
				continue
			var anchors := lead.member_anchors.duplicate()
			anchors.append_array(mate.member_anchors)
			var row := _formation(lead, anchors, lead.position, hp)
			if not _replace(requests, [lead, mate], [row]).is_empty():
				return


func _merge(requests: SoldierRequests, size: int, result_size: int) -> void:
	var pool: Array[Soldier] = []
	for soldier: Soldier in requests.soldiers():
		if soldier.member_count() == size and soldier.can_group():
			pool.append(soldier)
	if pool.size() < result_size / size:
		return
	for lead: Soldier in pool:
		var group: Array[Soldier] = []
		var anchors: Array[Vector2i] = []
		var total_hp := 0
		for soldier: Soldier in pool:
			if soldier.owner_peer != lead.owner_peer or soldier.order != lead.order:
				continue
			if soldier.position.distance_squared_to(lead.position) > GROUP_RADIUS * GROUP_RADIUS:
				continue
			group.append(soldier)
			anchors.append_array(soldier.member_anchors)
			total_hp += soldier.hp
			if anchors.size() == result_size:
				break
		if (
			anchors.size() != result_size
			or total_hp <= (result_size - 1) * SoldierStats.member_hp(lead.armoured)
		):
			continue
		var row := _formation(lead, anchors, lead.position, total_hp)
		if not _replace(requests, group, [row]).is_empty():
			return


func _split(requests: SoldierRequests, soldier: Soldier, survivors: int) -> void:
	var rows: Array[Dictionary] = []
	var offsets := SPLIT_OFFSETS.filter(
		func(offset: Vector2) -> bool: return soldier.can_stand_at(soldier.position + offset)
	)
	var hp := soldier.hp
	var first := 0
	while first < survivors:
		var members := SQUAD if survivors - first >= SQUAD else 1
		var part_hp := mini(hp, members * SoldierStats.member_hp(soldier.armoured))
		var chosen := Vector2.ZERO
		if not offsets.is_empty():
			chosen = offsets[mini(rows.size(), offsets.size() - 1)]
		var anchors := soldier.member_anchors.slice(first, first + members)
		rows.append(_formation(soldier, anchors, soldier.position + chosen, part_hp))
		hp -= part_hp
		first += members
	_replace(requests, [soldier], rows)


func _replace(
	requests: SoldierRequests, troops: Array[Soldier], rows: Array[Dictionary]
) -> Array[Soldier]:
	var replacements: Array[Soldier] = []
	for row in rows:
		var next_name := "formation_%d" % _next_formation
		while requests.has_node(next_name):
			_next_formation += 1
			next_name = "formation_%d" % _next_formation
		_next_formation += 1
		row["name"] = next_name
		var replacement := requests.spawn_saved(row)
		if replacement == null:
			for spawned in replacements:
				spawned.queue_free()
			return []
		replacements.append(replacement)
	for soldier in troops:
		soldier.queue_free()
	return replacements


static func _formation(
	source: Soldier, anchors: Array[Vector2i], at: Vector2, hp: int
) -> Dictionary:
	return {
		"pos": at,
		"owner": source.owner_peer,
		"order": source.order,
		"move_target": source.move_target,
		"seed": source.spawn_seed,
		"barracks_anchor": anchors[0],
		"members": anchors,
		"hp": hp,
	}
