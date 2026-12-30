extends RefCounted
## Set up a real peer scenario with a seeded local player fixture.


static func open(
	game: Node, params: MapGenParams, port: int, save: WorldSave = null, fresh := false
) -> Error:
	var error: Error = game.listen_server(port)
	if error != OK:
		return error
	game.prepare_world(params, true, save, fresh)
	game.spawn_mobs()
	return OK
