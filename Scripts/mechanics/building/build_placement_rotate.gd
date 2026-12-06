class_name BuildPlacementRotate
extends RefCounted
## Quarter turns for footprint placement previews (#493).

var quarter_turns := 0


func reset() -> void:
	quarter_turns = 0


func step_cw() -> void:
	quarter_turns = posmod(quarter_turns + 1, 4)
