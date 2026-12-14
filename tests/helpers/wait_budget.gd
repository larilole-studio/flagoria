extends RefCounted
## A failure budget for waits that poll once per frame. Charge at most 250 ms
## between polls so a long scheduler stall does not consume the whole wait.

const MAX_FRAME_MS := 250

var _remaining_ms: int
var _last_ms := Time.get_ticks_msec()


func _init(timeout_ms: int) -> void:
	_remaining_ms = timeout_ms


func has_time() -> bool:
	var now := Time.get_ticks_msec()
	_remaining_ms -= mini(now - _last_ms, MAX_FRAME_MS)
	_last_ms = now
	return _remaining_ms > 0


func wait_for(predicate: Callable, frame: Signal) -> bool:
	while not predicate.call():
		if not has_time():
			return false
		await frame
	return true
