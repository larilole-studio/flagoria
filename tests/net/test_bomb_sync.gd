extends "res://tests/helpers/test_helpers.gd"
## Fixed seed, bounded waits. Time cost: about 8–15 s per stress run.

const PROBE := "res://tests/bomb_probe.gd"


func _test_bomb_two_players() -> int:
	print("-- test_bomb_two_players")
	var params := _inland_params(11)
	params.starter_grove = [11, 0, 1, 0]
	params.bush_min_alt = -1.0
	params.bush_max_alt = 1.0
	params.bush_min_chance = -1.0
	var session := saved_probe_session("bomb_two_players", PROBE, params, [])
	if session.is_empty():
		return 1
	var launch: Callable = session["launch"]
	launch.call(session["host_args"])
	launch.call([])
	var read: Callable = session["read"]
	var client := func() -> String: return str(read.call(1).get("id", ""))
	var ready := await wait_until(
		func() -> bool:
			var marks := {"1": [8.0, 8.0], client.call(): [168.0, 8.0]}
			for peer in [read.call(0), read.call(1)]:
				if (
					peer.get("peers") != marks
					or peer.get("trees") != [true, true]
					or peer.get("bushes") != [true, true, true]
					or peer.get("ammo") != {"1": 3.0, client.call(): 3.0}
				):
					return false
			return true,
		25000
	)
	var fail := 0
	var matches := func(
		host_hp: int, client_hp: int, client_ammo: int, trees: Array, bushes: Array
	) -> bool:
		var health := {"1": float(host_hp), client.call(): float(client_hp)}
		for peer in [read.call(0), read.call(1)]:
			if (
				peer.get("health") != health
				or peer.get("ammo") != {"1": 2.0, client.call(): float(client_ammo)}
				or peer.get("trees") != trees
				or peer.get("bushes") != bushes
				or peer.get("phases_seen") != 3
				or peer.get("warning_seen") != true
				or not is_equal_approx(float(peer.get("warning_radius", 0.0)), 40.0)
			):
				return false
		return true
	var fire := func(peer: int) -> bool:
		return publish_probe_command(session["probes"][peer]["out"] + ".fire", "throw")
	# Both replicas must agree on positions before either player can throw.
	if not ready:
		printerr("FAIL bomb_two_players: peers did not settle")
		fail = 1
	elif (
		not fire.call(0)
		or not await wait_until(matches.bind(6, 4, 3, [false, true], [false, true, true]), 6000)
	):
		printerr("FAIL bomb_two_players: replicas disagree with the expected host blast outcome")
		fail = 1
	elif (
		not fire.call(1)
		or not await wait_until(matches.bind(4, 4, 2, [false, false], [false, false, true]), 6000)
	):
		printerr("FAIL bomb_two_players: replicas disagree with the expected client blast outcome")
		fail = 1
	if fail or read.call(0).get("errors", []) != [] or read.call(1).get("errors", []) != []:
		printerr("FAIL bomb_two_players: host %s / client %s" % [read.call(0), read.call(1)])
		fail = 1
	if fail == 0:
		var save_marker: String = session["probes"][0]["out"] + ".save"
		if (
			not publish_probe_command(save_marker, "save")
			or not await wait_until(func() -> bool: return read.call(0).get("saved", false), 6000)
		):
			printerr("FAIL bomb_two_players: host did not save after the blasts")
			fail = 1
		else:
			await stop_probes(session["probes"], 10000)
			DirAccess.remove_absolute(session["dir"].path_join("host_listening"))
			launch.call(session["host_args"])
			launch.call([])
			var restored := func() -> bool:
				for peer in [read.call(2), read.call(3)]:
					if peer.get("bushes") != [false, false, true] or peer.get("errors", []) != []:
						return false
				return true
			if not await wait_until(restored, 25000):
				printerr(
					(
						"FAIL bomb_two_players: reloaded host %s / client %s"
						% [read.call(2), read.call(3)]
					)
				)
				fail = 1
	await close_probe_session(session)
	if fail == 0:
		print("PASS test_bomb_two_players")
	return fail
