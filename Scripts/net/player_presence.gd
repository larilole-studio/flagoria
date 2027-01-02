extends RefCounted

const MAX_RECENT_PLAYERS := 24

var online_players := PackedInt32Array()
var offline_players: Array[Dictionary] = []
var _recent := {}


func update_online(peer_ids: Array, has_local_host: bool) -> void:
	online_players = PackedInt32Array(peer_ids)
	if has_local_host:
		online_players.append(1)
	offline_players.assign(_recent.values())


func clear_departure(key: Variant) -> void:
	_recent.erase(key)


func remember_departure(sessions: Node, peer_id: int, key: Variant) -> void:
	var points := sessions.get_parent().get_node("Points") as Points
	_recent.erase(key)
	_recent[key] = {
		"name": sessions.name_for(peer_id),
		"appearance": sessions.appearance_for(peer_id),
		"score": points.total_of(peer_id),
		"last_seen": int(Time.get_unix_time_from_system())
	}
	if _recent.size() > MAX_RECENT_PLAYERS:
		_recent.erase(_recent.keys()[0])


func encode(appearances: Dictionary, peers: PackedInt32Array, is_admin: Callable) -> Dictionary:
	return {
		"admins": PackedInt32Array(Array(peers).filter(is_admin)),
		"appearances": appearances,
		"online": online_players,
		"offline": offline_players
	}


func decode(roster: Dictionary) -> void:
	online_players = roster["online"]
	offline_players.assign(roster["offline"])
