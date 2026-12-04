extends "res://.cursor/skills/verify-flagoria/bin/production_pair.gd"
## launch: --seed 4
## map: medium


func host_from_menu() -> void:
	var params: MapGenParams = root.get_node("MapGen").params
	params.set_island_size(MapGenParams.MEDIUM)
	await super.host_from_menu()


func is_mine() -> bool:
	return true


func capture_client_payout() -> void:
	await snapshot("client-stone-paid")
