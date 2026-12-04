extends "res://tests/helpers/test_helpers.gd"
## The host and owner must agree on each completed swing and the complete death
## sequence, then follow the same respawn after the owner's position update.

const PROBE := "res://tests/client_combat_probe.gd"


func _test_client_combat_two_players() -> int:
	print("-- test_client_combat_two_players")
	var params := MapGenParams.make_defaults()
	params.biome_frequency = 0.0
	params.altitude_seed = 11
	params.moisture_seed = 11
	params.temperature_seed = 11
	params.items_seed = 11
	params.biome_seed = 11
	var session := saved_probe_session("client_combat", PROBE, params, [])
	if session.is_empty():
		return 1
	var launch: Callable = session["launch"]
	launch.call(session["host_args"])
	launch.call([])
	var failure := await combat_round(session)
	var read: Callable = session["read"]
	var host: Dictionary = read.call(0)
	var client: Dictionary = read.call(1)
	await close_probe_session(session)
	if failure != "" or host.get("errors") != [] or client.get("errors") != []:
		printerr("FAIL client_combat_two_players %s: host %s / client %s" % [failure, host, client])
		return 1
	print("PASS test_client_combat_two_players")
	return 0


func combat_round(session: Dictionary) -> String:
	var read: Callable = session["read"]
	var both := func(predicate: Callable) -> bool:
		return predicate.call(read.call(0)) and predicate.call(read.call(1))
	var command := func(peer: int, name: String) -> bool:
		return publish_probe_command(session["probes"][peer]["out"] + ".combat", name)
	var ready := func(state: Dictionary) -> bool:
		var id: String = state.get("client", "")
		var peers: Dictionary = state.get("peers", {})
		return (
			id != ""
			and at_mark(peers.get(id, []), Vector2(168, 8))
			and peers.has("1")
			and state.get("health") == 6
			and state.get("mob", []).size() == 2
			and state["mob"][0] == 2
		)
	if not await wait_until(both.bind(ready), 25000):
		return "client, host and mob did not settle"

	var missed := func(state: Dictionary) -> bool:
		return (
			aim_matches(state, 1)
			and state.get("swinging") == false
			and state.get("mob", []).size() == 2
			and state.get("mob", [])[0] == 2
		)
	if not command.call(1, "swing_far") or not await wait_until(both.bind(missed), 5000):
		return "out-of-range aimed swing did not finish on both peers with untouched mob"
	var in_range := func(state: Dictionary) -> bool: return state.get("mob_near") == true
	if not command.call(0, "near") or not await wait_until(both.bind(in_range), 3000):
		return "mob did not reach sword range on both peers"
	var hit := func(state: Dictionary) -> bool:
		return aim_matches(state, 2) and state.get("mob") == [1.0, float(Mob.State.HURT)]
	if not command.call(1, "swing_near") or not await wait_until(both.bind(hit), 5000):
		return "aimed swing did not deal one host-resolved sword hit to the mob"

	return await check_respawn(read, both, command)


func check_respawn(read: Callable, both: Callable, command: Callable) -> String:
	if not command.call(0, "contact"):
		return "could not start mob contact"
	var dead := func(state: Dictionary) -> bool: return state.get("health") == 0
	if not await wait_until(both.bind(dead), 10000):
		return "client did not reach zero health on both peers"
	var respawned := func(state: Dictionary) -> bool:
		var at: Array = state.get("spawn_at", [])
		return (
			state.get("health") == 6
			and state.get("damage_health") == [5.0, 4.0, 3.0, 2.0, 1.0, 0.0]
			and state.get("respawns") == 1
			and state.get("owner_respawns") == 1
			and not at.is_empty()
			and at != [168.0, 8.0]
			and at_mark(state["peers"].get(state["client"], []), Vector2(at[0], at[1]))
		)
	if not await wait_until(both.bind(respawned), 5000):
		return "damage history, full health or respawn position did not converge"
	if read.call(0)["spawn_at"] != read.call(1)["spawn_at"]:
		return "peers observed different respawn positions"
	if read.call(0)["inventory"] != [3.0, 2.0] or read.call(1)["inventory"] != [7.0, 5.0]:
		return "death changed a player's local inventory"
	return ""


func aim_matches(state: Dictionary, count: int) -> bool:
	var aim: Array = state.get("aim", [])
	return (
		state.get("swing_count") == count
		and aim.size() == 2
		and aim[0] == "Right"
		and absf(float(aim[1]) - 0.523599) < 0.001
	)


func at_mark(position: Array, mark: Vector2) -> bool:
	return position.size() == 2 and Vector2(position[0], position[1]).distance_to(mark) < 2.0
