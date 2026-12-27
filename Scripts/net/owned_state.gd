extends RefCounted
## Save and rebind world ownership independently of a connected ENet peer ID.

const FIRST_DORMANT_OWNER := 1 << 31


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
