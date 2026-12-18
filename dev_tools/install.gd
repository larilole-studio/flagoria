extends RefCounted

const DebugInGameMenu := preload("res://dev_tools/debug_ingame_menu.gd")


static func install(game: Node) -> void:
	var grants := AdminResourceGrants.new()
	grants.name = "AdminResourceGrants"
	grants.inventory = game.get_node("Inventory")
	game.add_child(grants)
	var tuning_sync := game.get_node("TuningSync") as TuningSync
	tuning_sync.admins = grants
	var menu := game.get_node("CanvasLayer1/InGameMenu")
	menu.set_script(DebugInGameMenu)
	menu.resource_grants = grants
	menu.tuning_sync = tuning_sync
