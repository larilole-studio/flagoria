extends "res://.cursor/skills/verify-flagoria/drives/demolish_construction.gd"


func start_session() -> bool:
	return await _join_from_menu(int(OS.get_environment("FLAGORIA_DEMOLISH_PORT")))
