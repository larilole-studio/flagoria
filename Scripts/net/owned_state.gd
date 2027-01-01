extends RefCounted
## Save and rebind world ownership independently of a connected ENet peer ID.

const FIRST_DORMANT_OWNER := 1 << 31


static func rebind_world(world: Node, from: int, to: int) -> bool:
	var changed := WallBuilder.rebind_world_owner(world.get_node("worldMap"), from, to)
	world.get_node("ProductionUpgrades").rebind_stockpile(from, to)
	world.get_node("Soldiers").rebind_owner(from, to)
	var sieges := world.get_node_or_null("SiegeWindows")
	if sieges != null:
		sieges.rebind_participant(from, to)
		if from >= FIRST_DORMANT_OWNER and to < FIRST_DORMANT_OWNER:
			sieges.resume_owner(from)
	return changed


static func available_home_owner(
	active: Dictionary, offline: Dictionary, first_slot: int, count: int
) -> int:
	var taken := active.values()
	for record in offline.values():
		if record is Dictionary:
			taken.append(int(record.get("owner", 0)))
	return _first_available_home(taken, first_slot, count)


static func _first_available_home(taken: Array, first_slot: int, count: int) -> int:
	for slot in range(first_slot, count):
		var owner := FIRST_DORMANT_OWNER + slot
		if owner not in taken:
			return owner
	return 0


static func claimable_home(
	taken: Array, reserved: Dictionary, profile: String, preferred: int, first_slot: int, count: int
) -> int:
	var slot := preferred - FIRST_DORMANT_OWNER
	if (
		not profile.is_empty()
		and first_slot <= slot
		and slot < count
		and preferred not in taken
		and reserved.get(preferred, profile) == profile
	):
		return preferred
	return _first_available_home(taken + reserved.keys(), first_slot, count)


static func expired_reservations(
	reservations: Dictionary, claims: Dictionary, offline: Dictionary, match_seconds: float
) -> Array[int]:
	var expired: Array[int] = []
	if reservations.is_empty():
		return expired
	var claimed := claims.values()
	for owner: int in reservations:
		var record: Dictionary = offline[reservations[owner]]
		if owner not in claimed and match_seconds >= float(record["seat_match_deadline"]):
			expired.append(owner)
	return expired


static func restore_reservations(
	offline: Dictionary, save: WorldSave, first_slot: int, hold: int
) -> Dictionary[int, String]:
	var reservations: Dictionary[int, String] = {}
	var unix_now := Time.get_unix_time_from_system()
	var match_seconds := save.match_seconds
	var count := save.island_homes.size()
	for slot: String in offline:
		var record: Variant = offline[slot]
		if record is Dictionary:
			var owner := int(record.get("owner", 0))
			var index := owner - FIRST_DORMANT_OWNER
			if first_slot <= index and index < count:
				var remaining := float(record.get("seat_hold_remaining", hold))
				if not record.has("seat_hold_remaining") and record.has("seat_until"):
					remaining = float(record["seat_until"]) - unix_now
				record.erase("seat_until")
				record.erase("seat_hold_remaining")
				record["seat_match_deadline"] = match_seconds + clampf(remaining, 0.0, hold)
				reservations[owner] = slot
	return reservations


static func save_progress(
	offline: Dictionary, reservations: Dictionary, match_seconds: float
) -> Dictionary:
	var progress := offline.duplicate(true)
	for slot in reservations.values():
		var record: Dictionary = progress[slot]
		record["seat_hold_remaining"] = maxf(0.0, record["seat_match_deadline"] - match_seconds)
		record.erase("seat_match_deadline")
	return progress


static func progress_slot(
	offline: Dictionary,
	seat_profiles: Dictionary,
	active_slots: Dictionary,
	identity: String,
	display_name: String
) -> String:
	var username := display_name.to_lower()
	var record: Variant = offline.get(username)
	var claimed: bool = record is Dictionary and record.get("identity", "") != identity
	if username.is_empty() or claimed or username in active_slots.values():
		return identity
	var legacy: Variant = offline.get(identity)
	if record == null and legacy is Dictionary:
		var owner := int(legacy.get("owner", 0))
		if seat_profiles.get(owner) == identity:
			seat_profiles[owner] = username
		legacy["identity"] = identity
		offline[username] = legacy
		offline.erase(identity)
	return username


static func migrate_saved_owners(save: WorldSave) -> int:
	var next_owner := FIRST_DORMANT_OWNER
	var owners := saved_owners(save)
	for owner in owners:
		next_owner = maxi(next_owner, owner + 1)
	for record in save.client_progress.values():
		if record is Dictionary:
			next_owner = maxi(next_owner, int(record.get("owner", 0)) + 1)
	var legacy := {}
	for owner in owners:
		if owner < FIRST_DORMANT_OWNER and not legacy.has(owner):
			legacy[owner] = next_owner
			next_owner += 1
	replace_saved_owners(save, legacy)
	return next_owner


static func saved_owners(save: WorldSave) -> Array[int]:
	var owners: Array[int] = []
	for entry in _saved_entities(save):
		for field in ["owner", "home_owner"]:
			var owner := int(entry.get(field, 0))
			if owner > 1:
				owners.append(owner)
	for row in save.soldier_training:
		if _has_training_owner(row) and int(row[0]) > 1:
			owners.append(int(row[0]))
	for owner in _discovery_owners(save).values():
		if _is_discovery_owner(owner) and int(owner) > 1:
			owners.append(int(owner))
	for owner in save.owner_appearances:
		if owner > 1:
			owners.append(owner)
	for owner in save.soldier_armour_owners:
		if owner > 1:
			owners.append(owner)
	for owner in save.production_stockpiles:
		if owner > 1:
			owners.append(owner)
	return owners


static func replace_saved_owners(save: WorldSave, replacements: Dictionary) -> void:
	if replacements.is_empty():
		return
	for entry in _saved_entities(save):
		for field in ["owner", "home_owner"]:
			var owner := int(entry.get(field, 0))
			if replacements.has(owner):
				entry[field] = replacements[owner]
	for row in save.soldier_training:
		if _has_training_owner(row) and replacements.has(int(row[0])):
			row[0] = replacements[int(row[0])]
	for i in save.soldier_armour_owners.size():
		var owner := save.soldier_armour_owners[i]
		save.soldier_armour_owners[i] = replacements.get(owner, owner)
	var found := _discovery_owners(save)
	for chunk in found:
		var owner = found[chunk]
		if _is_discovery_owner(owner) and replacements.has(int(owner)):
			found[chunk] = replacements[int(owner)]

	var appearances: Dictionary[int, Dictionary] = {}
	for owner in save.owner_appearances:
		appearances[replacements.get(owner, owner)] = save.owner_appearances[owner]
	save.owner_appearances = appearances
	for owner in save.production_stockpiles.keys():
		if replacements.has(owner):
			var pending: Vector2i = save.production_stockpiles[owner]
			save.production_stockpiles.erase(owner)
			save.production_stockpiles[replacements[owner]] = pending


static func _discovery_owners(save: WorldSave) -> Dictionary:
	var found: Variant = save.player.get("discovered")
	return found if found is Dictionary else {}


static func _is_discovery_owner(owner: Variant) -> bool:
	return owner is int or (owner is float and is_finite(owner) and owner == floorf(owner))


static func _saved_entities(save: WorldSave) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for chunk: Dictionary in save.structures.values():
		for entry in chunk.values():
			if entry is Dictionary:
				entries.append(entry)
	for entry in save.soldiers:
		if entry is Dictionary:
			entries.append(entry)
	return entries


static func _has_training_owner(row: Variant) -> bool:
	return row is Array and row.size() == 6 and (row[0] is int or row[0] is float)
