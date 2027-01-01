extends Label

@onready var _dismiss: Timer = $Dismiss


func present(message: String) -> void:
	text = message
	show()
	_dismiss.start()


func clear() -> void:
	hide()
	_dismiss.stop()
