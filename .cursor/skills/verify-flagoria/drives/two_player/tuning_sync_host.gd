## fixture
extends "res://.cursor/skills/verify-flagoria/drives/tuning_panel.gd"
## launch: --seed 101

const DRIVE_PORT := 19786


func host_from_menu() -> void:
	# Keep the evidence session off the default port used by other drives.
	await super.host_from_menu()
	_listen_for_fixture_players(DRIVE_PORT)


func run() -> void:
	if DisplayServer.get_name() != "headless":
		root.size = WINDOW_SIZE
	if not await start_game():
		return
	if not get_multiplayer().multiplayer_peer is ENetMultiplayerPeer:
		_fail("host did not open a network listener")
		return
	step("raise Castle wood to 100 before the client joins")
	await _touch(MENU_BUTTON)
	await _touch(ADMIN_BUTTON)
	await _touch(TUNING_BUTTON)
	for i in 5:
		await _touch(CASTLE_WOOD + "/Increase")
	if not _shows_value(CASTLE_WOOD, "100"):
		_fail("host did not set Castle wood to 100")
		return
	await snapshot("host-tuning")
	step("wait for the non-admin to join")
	if not await wait_until(
		func() -> bool: return not get_multiplayer().get_peers().is_empty(), 60
	):
		_fail("the joiner did not reach the host")
		return
	step("wait for the joiner to return to the main menu")
	done(await wait_until(func() -> bool: return get_multiplayer().get_peers().is_empty(), 45))
