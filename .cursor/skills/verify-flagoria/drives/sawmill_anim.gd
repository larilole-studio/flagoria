## fixture
extends "res://.cursor/skills/verify-flagoria/bin/production_pair.gd"
## launch: --seed 4


func capture_client_payout() -> void:
	await snapshot("client-wood-paid")
