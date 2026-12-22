extends RefCounted
## The optional join choice wraps the existing identity proof and is scoped to the joining peer.

const PREFIX := 1
const MAX_BYTES := 96


static func wrap(proof: PackedByteArray, requested: Dictionary) -> PackedByteArray:
	if requested.is_empty():
		return proof
	var bytes := JSON.stringify(requested).to_utf8_buffer()
	if bytes.size() > MAX_BYTES:
		return proof
	var message := PackedByteArray([PREFIX, bytes.size()])
	message.append_array(bytes)
	message.append_array(proof)
	return message


static func unwrap(message: PackedByteArray) -> Dictionary:
	if message.size() < 2 or message[0] != PREFIX:
		return {"proof": message, "choice": {}}
	var choice_end := 2 + message[1]
	if choice_end >= message.size() or message[1] > MAX_BYTES:
		return {}
	var parser := JSON.new()
	var choice := {}
	if parser.parse(message.slice(2, choice_end).get_string_from_utf8()) == OK:
		choice = PlayerAppearance.validated(parser.data)
	return {"proof": message.slice(choice_end), "choice": choice}


static func resolve(owner: int, requested: Dictionary, appearances: Dictionary) -> Dictionary:
	var choice := PlayerAppearance.validated(requested)
	if choice.is_empty():
		choice = PlayerAppearance.fallback(owner)
	var used_colors := {}
	var used_emblems := {}
	for other in appearances.values():
		used_colors[other["color"]] = true
		if other["color"] == choice["color"]:
			used_emblems[PlayerAppearance.emblem_mask(other["emblem"])] = true
	if not used_colors.has(choice["color"]):
		return choice
	for color: String in PlayerAppearance.COLORS:
		if not used_colors.has(color):
			return {"color": color, "emblem": choice["emblem"]}
	if used_emblems.has(PlayerAppearance.emblem_mask(choice["emblem"])):
		choice["emblem"] = _available_emblem(used_emblems)
	return choice


static func _available_emblem(used: Dictionary) -> String:
	for emblem: String in PlayerAppearance.EMBLEMS:
		if emblem != "none" and not used.has(PlayerAppearance.emblem_mask(emblem)):
			return emblem
	var pattern := 1
	while used.has(pattern):
		pattern += 1
	return PlayerAppearance.custom_emblem(pattern)
