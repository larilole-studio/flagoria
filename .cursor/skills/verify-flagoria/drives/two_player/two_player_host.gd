extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## Host half of the two-launch Host/Join drive (see features/two-player-host-join.md).
## Clicks Host, waits for a second player under World, prints the players and
## seeds, checks both Scores labels, and waits for the client to finish.
## It lives in drives/two_player/, outside the drives/*.gd glob that
## verify-drive.yml runs one by one, because alone it waits for a client and fails.
## Start it first: `bin/launch.sh drives/two_player/two_player_host.gd`, then the client.

const JOIN_TIMEOUT_S := 60.0
const SCOREBOARD := "CanvasLayer1/ScoreboardPanel"
const SCORES_BUTTON := MENU_PANEL + "/Panel/Margin/VBox/Scores"


func host_from_menu() -> void:
	await click(SELF_HOST_BUTTON)
	await _enter_text(WORLDS_VIEW + "/Header/HostName", "Grove")
	await click(NEW_WORLD_BUTTON)
	await click(HOSTING_CONTINUE)


func check_scores(local_name: String, remote_name: String) -> bool:
	await click(MENU_BUTTON)
	await snapshot("host-menu" if get_multiplayer().is_server() else "client-menu")
	await click(SCORES_BUTTON)
	var scoreboard: ScoreboardPanel = current_scene.get_node(SCOREBOARD)
	var lines := "\n".join(scoreboard.display_lines())
	return (
		scoreboard.is_open()
		and lines.contains(local_name + " (You)")
		and lines.contains(remote_name)
	)


func run() -> void:
	if not await start_game():
		return
	step("wait-for-client")
	var sessions := current_scene.get_node("PlayerSessions")
	var joined := await wait_until(
		func() -> bool:
			return players().size() >= 2 and sessions.name_for(int(players()[1])) == "River",
		JOIN_TIMEOUT_S
	)
	print_world("host")
	var names_ok := joined and await check_scores("Grove", "River")
	await snapshot("host-scores")
	if joined:
		await wait_until(func() -> bool: return players().size() == 1, JOIN_TIMEOUT_S)
	done(names_ok)


## Names of the player nodes under World: each is its peer id.
func players() -> Array:
	var names := []
	for child in current_scene.get_node("World").get_children():
		if str(child.name).is_valid_int():
			names.append(str(child.name))
	names.sort()
	return names


func print_world(who: String) -> void:
	var p: MapGenParams = current_scene.world_params
	var seeds := (
		"none"
		if p == null
		else "%d,%d,%d,%d" % [p.altitude_seed, p.moisture_seed, p.temperature_seed, p.items_seed]
	)
	print("two_player: %s players=%s seeds=%s" % [who, ",".join(players()), seeds])
