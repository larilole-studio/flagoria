class_name MobAnimationCadence
extends Resource
## A looping block in the shared mob sprite-sheet layout.

@export_range(0, 12, 4) var row: int
@export_range(1, 8) var frames: int = 1
@export_range(0.01, 60.0, 0.01, "or_greater") var fps: float = 1.0
