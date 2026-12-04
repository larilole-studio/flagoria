extends "res://.cursor/skills/verify-flagoria/bin/production_pair.gd"
## launch: --seed 4
## map: medium


func is_mine() -> bool:
	return true


func capture_client_payout() -> void:
	await snapshot("client-stone-paid")
