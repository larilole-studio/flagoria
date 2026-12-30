class_name CastleTravelState
extends RefCounted

const HOLD_SECONDS := 600.0
const CHANNEL_SECONDS := 10.0
const COOLDOWN_SECONDS := 300.0
const MIN_LEVEL := 6


class Gate:
	var kingdom: int
	var clear_since: float
	var contested := false

	func _init(owner: int, now: float) -> void:
		kingdom = owner
		clear_since = now


var _gates: Dictionary[Vector2i, Gate] = {}
var _cooldown: Dictionary[int, float] = {}
var _visits: Dictionary[int, Dictionary] = {}


func observe(anchor: Vector2i, kingdom: int, contested: bool, now: float) -> void:
	var gate: Gate = _gates.get(anchor)
	if gate == null or gate.kingdom != kingdom:
		gate = Gate.new(kingdom, now)
		_gates[anchor] = gate
	if gate.contested or contested:
		gate.clear_since = now
	gate.contested = contested


func forget_unheld(held: Dictionary) -> void:
	for anchor: Vector2i in _gates.keys():
		if not held.has(anchor):
			_gates.erase(anchor)


func visit(anchor: Vector2i, kingdom: int) -> void:
	var known: Dictionary = _visits.get_or_add(kingdom, {})
	known[anchor] = true


func refusal(anchor: Vector2i, kingdom: int, now: float) -> String:
	var gate: Gate = _gates.get(anchor)
	if gate == null or gate.kingdom != kingdom:
		return "Destination changed hands"
	if not _visits.get(kingdom, {}).has(anchor):
		return "Visit the destination on foot"
	if now - gate.clear_since < HOLD_SECONDS:
		return "Hold the destination uncontested for one full day"
	return ""


func cooldown(kingdom: int, now: float) -> float:
	return maxf(0.0, _cooldown.get(kingdom, 0.0) - now)


func start_cooldown(kingdom: int, now: float) -> void:
	_cooldown[kingdom] = now + COOLDOWN_SECONDS


func save_state(now: float) -> Dictionary:
	var gates := {}
	for anchor: Vector2i in _gates:
		var gate := _gates[anchor]
		gates[WorldSave.cell_key(anchor)] = [gate.kingdom, gate.clear_since]
	var cooldowns := {}
	for kingdom: int in _cooldown:
		if _cooldown[kingdom] > now:
			cooldowns[str(kingdom)] = _cooldown[kingdom]
	var visits := {}
	for kingdom: int in _visits:
		visits[str(kingdom)] = _visits[kingdom].keys().map(WorldSave.cell_key)
	return {"gates": gates, "cooldowns": cooldowns, "visits": visits}


func restore_state(data: Dictionary) -> void:
	_gates.clear()
	_cooldown.clear()
	_visits.clear()
	var gates: Variant = data.get("gates", {})
	if gates is Dictionary:
		for cell: Variant in gates:
			var anchor: Variant = WorldSave.parse_cell(cell) if cell is String else null
			var row: Variant = gates[cell]
			if anchor == null or not row is Array or row.size() != 2:
				continue
			if not _number(row[0]) or int(row[0]) <= 0 or not _number(row[1]):
				continue
			var gate := Gate.new(int(row[0]), maxf(0.0, row[1]))
			_gates[anchor] = gate
	var cooldowns: Variant = data.get("cooldowns", {})
	if cooldowns is Dictionary:
		for owner: Variant in cooldowns:
			if owner is String and owner.is_valid_int() and _number(cooldowns[owner]):
				_cooldown[int(owner)] = maxf(0.0, cooldowns[owner])

	var visits: Variant = data.get("visits", {})
	if visits is Dictionary:
		for owner: Variant in visits:
			if not owner is String or not owner.is_valid_int() or not visits[owner] is Array:
				continue
			for key: Variant in visits[owner]:
				var anchor: Variant = WorldSave.parse_cell(key) if key is String else null
				if anchor != null:
					visit(anchor, int(owner))


static func _number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(value)
