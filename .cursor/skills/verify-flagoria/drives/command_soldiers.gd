## fixture
extends "res://.cursor/skills/verify-flagoria/bin/drive_base.gd"
## Walkable fixture positions shared by the Orders and split drives.


func _layout(map: TileMap, origin: Vector2i, destination_ok := Callable()) -> Array[Vector2i]:
	var starts: Array[Vector2i] = []
	var outside: Array[Vector2i] = []
	for y in range(-4, 5):
		for x in range(-5, 6):
			var cell := origin + Vector2i(x, y)
			if cell == origin or not map.predicted_clear(cell):
				continue
			var d := Vector2(x, y / 0.6).length()
			if d <= 2.2:
				starts.append(cell)
			elif d >= 4.0:
				outside.append(cell)
	for y in range(-3, 4):
		for x in range(-4, 5):
			var target := origin + Vector2i(x, y)
			if Vector2(x, y).length() < 3.0 or not map.predicted_clear(target):
				continue
			var neighbors: Array[Vector2i] = []
			for dir in [Vector2i.UP, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.DOWN]:
				if map.predicted_clear(target + dir):
					neighbors.append(target + dir)
			if neighbors.is_empty():
				continue
			if (
				destination_ok.is_valid()
				and (not destination_ok.call(target) or not neighbors.all(destination_ok))
			):
				continue
			var supports: Array[Vector2i] = []
			for from in starts:
				if (
					Vector2(target - from).length() > 2.0
					and _clear_line(map, from, target)
					and neighbors.all(func(n): return _clear_line(map, from, n))
				):
					supports.append(from)
			if supports.size() >= 2:
				for third in outside:
					if Vector2(third - target).length() >= 2.0:
						return [supports[0], supports[1], third, target]
	return []


func _clear_line(map: TileMap, from: Vector2i, to: Vector2i) -> bool:
	var start: Vector2 = map.map_to_local(from)
	var end: Vector2 = map.map_to_local(to)
	for n in 13:
		var pos := start.lerp(end, n / 12.0)
		for foot in [Vector2(-6, -5), Vector2(6, -5), Vector2(-6, 0), Vector2(6, 0)]:
			if not map.predicted_clear(map.local_to_map(pos + foot)):
				return false
	return true
