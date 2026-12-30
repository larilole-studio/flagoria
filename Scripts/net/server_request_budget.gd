class_name ServerRequestBudget
extends RefCounted

enum Action { BUILD, GATE, ORDER, SWING, TRADE, BOMB, REPLY }

const LIMITS := {
	Action.BUILD: [8, 250_000],
	Action.GATE: [4, 500_000],
	Action.ORDER: [8, 250_000],
	Action.SWING: [1, 200_000],
	Action.TRADE: [4, 500_000],
	Action.BOMB: [4, 250_000],
	Action.REPLY: [4, 250_000],
}

var _next := {}


func allow(action: Action, now: int) -> bool:
	var limit: Array = LIMITS[action]
	var interval: int = limit[1]
	var next := maxi(now, _next.get(action, now))
	if next + interval - now > interval * limit[0]:
		return false
	_next[action] = next + interval
	return true


static func allow_remote(world: Node, action: Action) -> bool:
	var api := world.multiplayer
	var sender := api.get_remote_sender_id()
	if not api.is_server() or sender <= 1:
		return false
	var body = world.get_node_or_null(str(sender))
	return (
		body != null
		and not body.is_queued_for_deletion()
		and body.request_budget.allow(action, Time.get_ticks_usec())
	)


static func allow_reply(world: Node, expecting_reply: bool) -> bool:
	return expecting_reply and allow_remote(world, Action.REPLY)
