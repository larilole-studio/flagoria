extends RefCounted


static func tap(viewport: Viewport, radial: RadialMenu, index: int, taps := 2) -> void:
	for i in range(taps):
		for pressed in [true, false]:
			var input := InputEventScreenTouch.new()
			input.position = radial.option_position(index)
			input.pressed = pressed
			viewport.push_input(input, true)
