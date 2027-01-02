class_name TraderPost
extends Node2D

enum Offer { STONE, ONE_SHIELD, TWO_SHIELDS, BOMBS }

const BOMB_BUNDLE := 3
const BOMB_WOOD_PRICE := 5
const ARMOUR_WOOD_PER_HEART := 5
const NOT_ENOUGH_WOOD := "Not enough wood."
const WOOD_PRICE := &"trader.wood_price"
const STONE_YIELD := &"trader.stone_yield"
const DISTANCE := &"trader.distance"
const WALL_CAP_LAYER := 6
const REACH := 48.0
const PICK_BOX := Rect2(-9, -24, 18, 30)
const TOOLTIP_ANCHOR := Vector2(0, -18)
const ResourceAmounts := preload("res://Scripts/ui/resource_amounts.gd")

var _finger := -1
var _start := Vector2.ZERO
var _pending_trader: StringName
var _pressed_trader: Mob
var _selected: Mob

@onready var _map: TileMap = $"../worldMap"
@onready var _interaction: Interaction = $"../Interaction"
@onready var _inventory: Inventory = $"../../Inventory"
@onready var _panel: TraderPanel = $"../../CanvasLayer1/TraderPanel"


func _ready() -> void:
	$MultiplayerSpawner.spawn_function = _make_trader
	_panel.exchange_requested.connect(_buy.bind(Offer.STONE))
	_panel.armour_requested.connect(_buy)
	_panel.bombs_requested.connect(_buy.bind(Offer.BOMBS))
	_interaction.mode_changed.connect(func(_mode: Interaction.Mode) -> void: _panel.hide())
	multiplayer.server_disconnected.connect(func() -> void: _pending_trader = &"")


func spawn_near(origin: Vector2i) -> void:
	if not multiplayer.is_server() or not WorldCellQueries.on_land(_map, origin):
		return
	var trader_name := "Trader_%d_%d" % [origin.x, origin.y]
	if has_node(NodePath(trader_name)):
		return
	var blocked := Mob.cells_under(self)
	for entry: Array in _map.structures_for_sync(true):
		var structure := StructurePlacer.load_named(entry[0])
		if structure != null:
			blocked.merge(
				StructurePlacer.footprint(Structure.rotated(structure, entry[3]), entry[2])
			)
	for cell: Vector2i in _map.free_wall_cells():
		blocked[cell] = true

	var preferred := int(Tuning.value(DISTANCE))
	var best_distance := 0
	var best := origin
	var reachable := SpawnFinder.reachable_clear_cells(
		_map, origin, SpawnFinder.SPAWN_MIN_REACHABLE, blocked
	)
	if reachable.is_empty():
		for step in SpawnFinder.SPAWN_STEPS:
			reachable = SpawnFinder.reachable_clear_cells(
				_map, origin + step, SpawnFinder.SPAWN_MIN_REACHABLE, blocked
			)
			if not reachable.is_empty():
				break
	for cell in reachable:
		var offset := cell - origin
		var distance := absi(offset.x) + absi(offset.y)
		if distance > best_distance and distance <= preferred:
			best_distance = distance
			best = cell
			if distance == preferred:
				break
	if best != origin and WorldCellQueries.on_land(_map, best):
		$MultiplayerSpawner.spawn([trader_name, _map.map_to_local(best)])


func trader() -> Mob:
	for child in get_children():
		if child is Mob:
			return child
	return null


static func offer() -> Vector2i:
	return Vector2i(int(Tuning.value(WOOD_PRICE)), int(Tuning.value(STONE_YIELD)))


func host_trade(peer_id: int, trader_name: StringName, quoted: Vector2i) -> String:
	if not multiplayer.is_server():
		return "Trader unavailable."
	if _actor_at_trader(peer_id, trader_name) == null:
		return "Trader out of reach."
	var price := offer()
	if quoted != price:
		return "Offer changed. Check the price."
	if not _spend_wood(peer_id, price.x):
		return NOT_ENOUGH_WOOD
	if peer_id == multiplayer.get_unique_id():
		_inventory.add(Inventory.STONE, price.y)
	else:
		_inventory.record_peer_credit(peer_id, Vector2i(0, price.y))
	return ""


func host_buy_armour(peer_id: int, trader_name: StringName, hearts: int) -> String:
	if not multiplayer.is_server() or hearts not in [1, 2]:
		return "Armour offer unavailable."
	var actor := _actor_at_trader(peer_id, trader_name)
	if actor == null:
		return "Trader out of reach."
	var health := actor.get_node("Health") as PlayerHealth
	if health.armour >= PlayerHealth.MAX_ARMOUR:
		return "Armour full."
	if hearts == 2 and health.armour >= 2:
		return "One shield heart will fill your armour."
	if not _spend_wood(peer_id, hearts * ARMOUR_WOOD_PER_HEART):
		return NOT_ENOUGH_WOOD
	health.grant_armour(hearts * 2)
	return ""


func host_buy_bombs(peer_id: int, trader_name: StringName) -> String:
	if not multiplayer.is_server():
		return "Trader unavailable."
	var actor := _actor_at_trader(peer_id, trader_name)
	if actor == null:
		return "Trader out of reach."
	var health := actor.get_node("Health") as PlayerHealth
	if health.bombs >= PlayerHealth.MAX_BOMBS:
		return "Bomb pouch full."
	if not _spend_wood(peer_id, BOMB_WOOD_PRICE):
		return NOT_ENOUGH_WOOD
	health.set_bombs(health.bombs + BOMB_BUNDLE)
	return ""


func _actor_at_trader(peer_id: int, trader_name: StringName) -> CharacterBody2D:
	var actor := get_parent().get_node_or_null(str(peer_id)) as CharacterBody2D
	var merchant := get_node_or_null(NodePath(trader_name)) as Mob
	if merchant != null and merchant.get_parent() == self and _in_reach(actor, merchant):
		return actor
	return null


func _spend_wood(peer_id: int, wood: int) -> bool:
	if peer_id == multiplayer.get_unique_id():
		return _inventory.spend(Inventory.WOOD, wood)
	if _inventory.peer_balance(peer_id).x < wood:
		return false
	_interaction.issue_charge(peer_id, Vector2i(wood, 0))
	return true


func _host_purchase(peer: int, trader_name: StringName, quoted: Vector2i, item: int) -> String:
	match item:
		Offer.STONE:
			return host_trade(peer, trader_name, quoted)
		Offer.ONE_SHIELD, Offer.TWO_SHIELDS:
			return host_buy_armour(peer, trader_name, item)
		Offer.BOMBS:
			return host_buy_bombs(peer, trader_name)
	return "Offer unavailable."


func _buy(item: int) -> void:
	if not _can_reach_visible_trader(_selected):
		return
	var quoted := _panel.quoted
	var trader_name := _selected.name
	if multiplayer.is_server():
		var peer := multiplayer.get_unique_id()
		_show_result(_host_purchase(peer, trader_name, quoted, item), quoted.y, item)
	elif _pending_trader.is_empty() and Interaction.multiplayer_on(multiplayer):
		if rpc_id(1, &"request_trade", trader_name, quoted, item) == OK:
			_pending_trader = trader_name
			_update_availability()


@rpc("any_peer", "reliable", "call_remote")
func request_trade(trader_name: StringName, quoted: Vector2i, item := Offer.STONE) -> void:
	if not multiplayer.is_server():
		return
	var peer := multiplayer.get_remote_sender_id()
	var refusal := "Try again"
	if ServerRequestBudget.allow_remote(get_parent(), ServerRequestBudget.Action.TRADE):
		refusal = _host_purchase(peer, trader_name, quoted, item)
	elif not ServerRequestBudget.allow_remote(get_parent(), ServerRequestBudget.Action.REPLY):
		return
	var stone := quoted.y if item == Offer.STONE and refusal.is_empty() else 0
	receive_trade.rpc_id(peer, refusal, stone, item)


@rpc("authority", "reliable", "call_remote")
func receive_trade(refusal: String, stone: int, item: int) -> void:
	var trader_name := _pending_trader
	_pending_trader = &""
	if stone > 0:
		_inventory.add(Inventory.STONE, stone)
	if _panel.visible and is_instance_valid(_selected) and _selected.name == trader_name:
		_show_result(refusal, stone, item)


func _show_result(refusal: String, stone: int, item: int) -> void:
	var price := offer()
	var feedback: Array = []
	if refusal.is_empty():
		match item:
			Offer.STONE:
				feedback = ResourceAmounts.resource_amount("stone", "+%d" % stone) + [" received"]
			Offer.BOMBS:
				feedback = ["Bombs restocked"]
			_:
				feedback = ["Armour equipped"]
	elif refusal == NOT_ENOUGH_WOOD:
		var cost := price.x
		if item == Offer.BOMBS:
			cost = BOMB_WOOD_PRICE
		elif item != Offer.STONE:
			cost = item * ARMOUR_WOOD_PER_HEART
		if _inventory.count_of(Inventory.WOOD) >= cost:
			feedback = ["Need "] + ResourceAmounts.resource_price(Vector2i(cost, 0))
	else:
		feedback = [refusal]
	_panel.present(price, feedback)
	_update_availability()


func _update_availability() -> void:
	var health := _interaction.player.get_node("Health") as PlayerHealth
	_panel.update_availability(
		_inventory.count_of(Inventory.WOOD),
		not _pending_trader.is_empty(),
		health.armour,
		health.bombs
	)


func _process(_delta: float) -> void:
	if not _can_reach_visible_trader(_selected):
		_panel.hide()
	for child in get_children():
		if child is Mob:
			_update_hint(child)
	if _panel.visible:
		_update_availability()
		_panel.place_at(_selected.get_global_transform_with_canvas() * TOOLTIP_ANCHOR)


func _update_hint(merchant: Mob) -> void:
	var hint := merchant.get_node("OfferHint") as RichTextLabel
	hint.visible = _can_reach_visible_trader(merchant) and not _panel.visible
	if hint.visible:
		var price := offer()
		if hint.get_meta(&"price", Vector2i(-1, -1)) != price:
			ResourceAmounts.set_resource_line(hint, ResourceAmounts.trade_offer(price))
			hint.set_meta(&"price", price)


func _input(event: InputEvent) -> void:
	if (
		not _panel.visible
		or event.device == InputEvent.DEVICE_ID_EMULATION
		or not event.is_pressed()
		or event.is_canceled()
		or HudLayoutVisual.blocks_hud_actions()
	):
		return
	if not (
		event is InputEventScreenTouch
		or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT)
	):
		return
	if not is_instance_valid(_interaction.player) or _interaction.touch_on_hud(event.position):
		return
	if not claims_pointer_at(event.position):
		_panel.hide()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenDrag and event.index == _finger:
		if event.position.distance_to(_start) > Interaction.DRAG_START:
			_finger = -1
	if not event is InputEventScreenTouch:
		return
	if event.pressed:
		_finger = -1
		_pressed_trader = _trader_at(event.position)
		if _pressed_trader != null:
			_finger = event.index
			_start = event.position
			get_viewport().set_input_as_handled()
	elif event.index == _finger:
		_finger = -1
		if (
			not event.canceled
			and event.position.distance_to(_start) <= Interaction.DRAG_START
			and is_instance_valid(_pressed_trader)
			and _trader_at(event.position) == _pressed_trader
		):
			_selected = _pressed_trader
			_panel.present(offer())
			_update_availability()
			_panel.show()
			get_viewport().set_input_as_handled()


func claims_pointer_at(point: Vector2) -> bool:
	return _trader_at(point) != null


func _trader_at(point: Vector2) -> Mob:
	if (
		not is_instance_valid(_interaction.player)
		or _interaction.build.tracks_pointer()
		or _interaction.touch_on_hud(point)
	):
		return null
	var world_point := _interaction.to_world(point)
	for child in get_children():
		if child is Mob and _can_reach_visible_trader(child):
			if PICK_BOX.has_point(child.to_local(world_point)):
				return child
	return null


func _can_reach_visible_trader(merchant: Mob) -> bool:
	return (
		is_instance_valid(_interaction.player)
		and is_instance_valid(merchant)
		and _in_reach(_interaction.player, merchant)
		and merchant.visible
	)


static func _in_reach(actor: Node2D, merchant: Mob) -> bool:
	return (
		actor != null
		and actor.get_node_or_null("Health") is PlayerHealth
		and not Interaction.player_dead(actor)
		and merchant != null
		and merchant.mob_type == MobCatalog.TRADER
		and not merchant.is_queued_for_deletion()
		and actor.global_position.distance_to(merchant.global_position) <= REACH
	)


func _make_trader(data: Array) -> Node:
	var merchant: Mob = load(MobSpawner.MOB_SCENE_PATH).instantiate()
	merchant.name = data[0]
	merchant.setup(MobCatalog.TRADER, data[1], 0)
	var label := Label.new()
	label.text = "Trader"
	label.position = Vector2(-24, -33)
	label.size.x = 48
	label.z_as_relative = false
	label.z_index = _map.get_layer_z_index(WALL_CAP_LAYER) + 1
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.theme = preload("res://art/ui/main_menu_theme.tres")
	label.add_theme_font_size_override("font_size", 8)
	label.add_theme_color_override("font_outline_color", Color("#141b1b"))
	label.add_theme_constant_override("outline_size", 3)
	merchant.add_child(label)

	var hint := ResourceAmounts.resource_line(8)
	hint.name = "OfferHint"
	hint.position = Vector2(-32, -40)
	hint.size.x = 64
	hint.z_as_relative = false
	hint.z_index = label.z_index
	hint.theme = label.theme
	hint.add_theme_color_override("font_outline_color", Color("#141b1b"))
	hint.add_theme_constant_override("outline_size", 3)
	hint.hide()
	merchant.add_child(hint)
	return merchant
