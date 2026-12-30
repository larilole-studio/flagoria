extends RefCounted

var _second := 0
var _ticks: Array[float] = []


func sample(game: Node) -> void:
	var second := int(Time.get_unix_time_from_system())
	if second != _second and not _ticks.is_empty():
		var world := game.get_node("World")
		var map := world.get_node("worldMap") as TileMap
		var entities := {
			"players": game.multiplayer.get_peers().size(),
			"mobs": world.get_node("Mobs").get_child_count() - 1,
			"soldiers": world.get_node("Soldiers").get_child_count() - 1,
			"traders": world.get_node("Traders").get_child_count() - 1,
			"structures": map.placed_structures().size(),
			"walls": map.free_wall_cells().size(),
		}
		print("BENCH_SAMPLE ", JSON.stringify({
			"second": _second,
			"physics_ms": _ticks,
			"entities": entities,
		}))
		_ticks.clear()
	_second = second
	_ticks.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
