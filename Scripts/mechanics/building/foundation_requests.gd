class_name FoundationRequests
extends Node
## Reliable building requests for finishing a claimed castle foundation.

signal foundation_refused(anchor: Vector2i, reason: String)

@onready var map: TileMap = $"../worldMap"
@onready var inventory: Inventory = $"../../Inventory"
@onready var interaction: Interaction = $"../Interaction"
@onready var cities: Cities = $"../Cities"


func finish_foundation(anchor: Vector2i) -> bool:
	if multiplayer.is_server():
		var refusal := _host_finish_foundation(anchor, multiplayer.get_unique_id())
		if not refusal.is_empty():
			foundation_refused.emit(anchor, refusal)
		return refusal.is_empty()
	var peer := multiplayer.multiplayer_peer
	if peer == null or peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return false
	_request_finish_foundation.rpc_id(1, anchor)
	return true


func host_finish_foundation(anchor: Vector2i, peer_id: int) -> bool:
	return _host_finish_foundation(anchor, peer_id).is_empty()


func _host_finish_foundation(anchor: Vector2i, peer_id: int) -> String:
	if not multiplayer.is_server() or inventory == null or peer_id <= 0:
		return BuildCosts.NOT_PLACED
	var foundation: Dictionary = map.structure_placement_at(anchor)
	if (
		foundation.get("name") != BuildCosts.CASTLE_FOUNDATION
		or foundation.get("anchor") != anchor
		or foundation.get("owner") != peer_id
	):
		return "Claim the foundation first"
	var body := get_parent().get_node_or_null(str(peer_id)) as Node2D
	if body == null or Interaction.player_dead(body):
		return "Builder unavailable"
	if (
		body.global_position.distance_to(interaction.cell_center(anchor))
		> Interaction.REACH + Interaction.REACH_SLACK
	):
		return "Move closer to the flag"
	return _complete_foundation(foundation, peer_id)


func _complete_foundation(foundation: Dictionary, peer_id: int) -> String:
	var local := peer_id == multiplayer.get_unique_id()
	var price := BuildCosts.FINISH_CASTLE_PRICE
	var balance := BuildCosts.balance(inventory) if local else inventory.peer_balance(peer_id)
	if not BuildCosts.shortage(balance, price).is_empty():
		return "Resources changed"
	var castle := StructurePlacer.load_named(BuildCosts.CASTLE)
	if castle == null:
		return BuildCosts.NOT_PLACED
	var turns := int(foundation.get("rotation", 0))
	if not (
		map
		. _structures
		. can_place(castle, foundation.anchor, turns, true, true, foundation.id)
		. is_empty()
	):
		return "Clear the castle plot"
	if local and not BuildCosts.charge(inventory, price):
		return "Resources changed"
	if not map._structures.finish_foundation(foundation.id, peer_id, castle):
		if local:
			BuildCosts.credit(inventory, price)
		return BuildCosts.NOT_PLACED
	if not local:
		interaction.issue_charge(peer_id, price)
	if not multiplayer.get_peers().is_empty():
		_apply_finished_foundation.rpc(foundation.id, peer_id)
	if cities != null:
		cities.tick()
	return ""


@rpc("any_peer", "reliable", "call_remote")
func _request_finish_foundation(anchor: Vector2i) -> void:
	if not ServerRequestBudget.allow_remote(get_parent(), ServerRequestBudget.Action.BUILD):
		return
	var peer := multiplayer.get_remote_sender_id()
	var refusal := _host_finish_foundation(anchor, peer)
	if not refusal.is_empty() and multiplayer.is_server():
		_receive_foundation_refusal.rpc_id(peer, anchor, refusal)


@rpc("authority", "reliable", "call_remote")
func _receive_foundation_refusal(anchor: Vector2i, reason: String) -> void:
	if multiplayer.get_remote_sender_id() == 1:
		foundation_refused.emit(anchor, reason)


@rpc("authority", "reliable", "call_remote")
func _apply_finished_foundation(placement_id: int, owner: int) -> void:
	if multiplayer.get_remote_sender_id() == 1:
		var castle := StructurePlacer.load_named(BuildCosts.CASTLE)
		map._structures.finish_foundation(placement_id, owner, castle)
