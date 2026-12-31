extends RefCounted

const MotionMetrics := preload("res://Scripts/net/websocket_motion_metrics.gd")

var motion := MotionMetrics.new()
var _second := 0
var _ticks: Array[float] = []


func begin_tick(game: Node) -> void:
	_record_tick.call_deferred(Time.get_ticks_usec(), game)


func _record_tick(start_us: int, game: Node) -> void:
	var elapsed_ms := (Time.get_ticks_usec() - start_us) / 1000.0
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
		var sample := {
			"second": _second, "physics_ms": _ticks, "entities": entities, "motion": motion.peers
		}
		print("BENCH_SAMPLE ", JSON.stringify(sample))
		_ticks.clear()
		motion.peers.clear()
	_second = second
	_ticks.append(elapsed_ms)
