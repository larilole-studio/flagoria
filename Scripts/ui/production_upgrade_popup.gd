extends Node
## Local purchase presentation for production buildings.

const ResourceAmounts := preload("res://Scripts/ui/resource_amounts.gd")

var _selected := 0
var _forging := false
var _panel: WorldTooltip
var _title: Label
var _level: Label
var _info: RichTextLabel
var _next: RichTextLabel
var _shortage: RichTextLabel
var _upgrade: Button
var _garrison: Button
var _castle_perks: Label
var _siege_status: Label
var _forge_row: HBoxContainer
var _forge: Button
var _slots: Label
var _pending: RichTextLabel
var _collect: Button
var _travel := CastleTravelMenu.new()
var _siege: Button

@onready var _map: TileMap = $"../../World/worldMap"
@onready var _interaction: Interaction = $"../../World/Interaction"
@onready var _inventory: Inventory = $"../../Inventory"
@onready var _requests := $"../../World/ProductionUpgrades"
@onready var _sieges: SiegeWindows = $"../../World/SiegeWindows"
@onready var _menu := $"../InGameMenu"


func _ready() -> void:
	_panel = WorldTooltip.new()
	_panel.name = "ProductionLevel"
	var rows := VBoxContainer.new()
	rows.name = "Rows"
	rows.custom_minimum_size.x = 116
	_panel.add_child(rows)
	var heading := HBoxContainer.new()
	heading.name = "Heading"
	rows.add_child(heading)
	_title = Label.new()
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.add_theme_font_size_override("font_size", 13)
	heading.add_child(_title)
	_level = Label.new()
	_level.name = "Level"
	_level.add_theme_color_override("font_color", WorldTooltip.ACCENT)
	heading.add_child(_level)
	_panel.add_guide_action(heading, _open_guide)
	rows.add_child(HSeparator.new())
	_siege_status = Label.new()
	_siege_status.name = "SiegeStatus"
	_siege_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_siege_status.custom_minimum_size.x = 172
	rows.add_child(_siege_status)
	_info = _resource_row(rows, "Rate")
	_next = _resource_row(rows, "Quote")
	_shortage = _resource_row(rows, "Shortage")
	_shortage.add_theme_color_override("default_color", WorldTooltip.SHORTAGE)
	_upgrade = Button.new()
	_upgrade.name = "Upgrade"
	_upgrade.text = "Upgrade"
	_upgrade.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_upgrade.pressed.connect(_request_selected)
	rows.add_child(_upgrade)
	_panel.register_action(_upgrade)
	_garrison = Button.new()
	_garrison.name = "GarrisonUpgrade"
	_garrison.text = "Upgrade · Garrison"
	_garrison.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_garrison.pressed.connect(func() -> void: _requests.upgrade(_selected, true))
	rows.add_child(_garrison)
	_panel.register_action(_garrison)
	_castle_perks = Label.new()
	_castle_perks.name = "CastlePerks"
	rows.add_child(_castle_perks)
	_forge_row = HBoxContainer.new()
	rows.add_child(_forge_row)
	_forge = Button.new()
	_forge.name = "Forge"
	_forge.pressed.connect(func() -> void: _requests.forge(_selected))
	_forge_row.add_child(_forge)
	var forge_price := _resource_row(_forge_row, "ForgePrice")
	forge_price.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	forge_price.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ResourceAmounts.set_resource_line(
		forge_price, ResourceAmounts.resource_price(BuildingLevels.FORGE_PRICE)
	)
	_panel.register_action(_forge)
	_slots = Label.new()
	rows.add_child(_slots)
	_pending = _resource_row(rows, "Stockpile")
	_collect = Button.new()
	_collect.name = "CollectProduction"
	_collect.text = "Collect"
	_collect.pressed.connect(func() -> void: _requests.collect_production(_selected))
	rows.add_child(_collect)
	_panel.register_action(_collect)
	rows.add_child(_travel)
	_travel.build(get_node("../../World/CastleTravel"), _panel)
	_siege = Button.new()
	_siege.name = "DeclareSiege"
	_siege.pressed.connect(func() -> void: _sieges.declare(_selected))
	rows.add_child(_siege)
	_panel.register_action(_siege)
	_panel.hide()
	get_parent().add_child.call_deferred(_panel)
	var land: LandScore = $"../../World/LandScore"
	land.defense_tapped.connect(_inspect_defense)


static func _resource_row(rows: Container, row_name: String) -> RichTextLabel:
	var row := ResourceAmounts.resource_line(10)
	row.name = row_name
	row.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	rows.add_child(row)
	return row


func _unhandled_input(event: InputEvent) -> void:
	if not is_instance_valid(_interaction.player):
		return
	if event is InputEventScreenTouch and not event.pressed and not event.canceled:
		if _interaction.touch_on_hud(event.position):
			return
		var entry := StructureTap.placement_at(_map, _interaction.to_world(event.position))
		if entry.get("name") != BuildCosts.CASTLE:
			_selected = entry["id"] if _can_inspect(entry) else 0


func _inspect_defense(entry: Dictionary) -> void:
	_selected = entry["id"] if _can_inspect(entry) else 0


func _can_inspect(entry: Dictionary) -> bool:
	var kind: String = entry.get("name", "")
	if not BuildingLevels.has_forge(kind):
		return BuildingLevels.supports(kind)
	return (
		not _interaction.build.tracks_pointer()
		and (kind == BuildCosts.CASTLE or _interaction.mode == Interaction.Mode.INTERACT)
		and (entry["owner"] == multiplayer.get_unique_id() or SiegeWindows.is_home(entry))
	)


func shows_barracks_at(anchor: Vector2i) -> bool:
	if not is_instance_valid(_panel) or not _panel.visible:
		return false
	var entry: Dictionary = _requests.placement(_selected)
	return entry.get("name") == "barracks" and entry.get("anchor") == anchor


func _process(_delta: float) -> void:
	var entry: Dictionary = _requests.placement(_selected)
	if not _can_inspect(entry):
		_selected = 0
		_travel.present(0)
		_panel.hide()
		return
	var kind: String = entry["name"]
	var peer_id := multiplayer.get_unique_id()
	if not _requests.within_reach(entry, peer_id):
		_travel.present(0)
		_panel.hide()
		return
	var upgrade := int(entry.get("upgrade_level", 0))
	var can_forge := BuildingLevels.can_forge(kind, upgrade)
	_forging = kind != "castle" and can_forge
	var price := BuildingLevels.FORGE_PRICE if _forging else BuildingLevels.price(kind, upgrade + 1)
	var health: PlayerHealth
	if is_instance_valid(_interaction.player):
		health = _interaction.player.get_node_or_null("Health") as PlayerHealth
	var armour_full := health != null and health.armour >= PlayerHealth.MAX_ARMOUR
	var full := _forging and armour_full
	_title.text = kind.capitalize()
	_level.text = "Lv %d" % (upgrade + 1)
	_upgrade.text = "Forge armour" if _forging else "Upgrade"
	_upgrade.visible = entry["owner"] == peer_id and price != Vector2i.ZERO
	_next.visible = _upgrade.visible if BuildingLevels.has_forge(kind) else price != Vector2i.ZERO
	var funds := BuildCosts.balance(_inventory)
	_forge_row.visible = kind == "castle" and can_forge and entry["owner"] == peer_id
	_forge.text = "Armour full" if armour_full else "Forge armour"
	_forge.disabled = armour_full or funds.x < BuildingLevels.FORGE_PRICE.x
	var short := (price - funds).max(Vector2i.ZERO)
	_upgrade.disabled = full or short != Vector2i.ZERO
	var castle_owned: bool = kind == "castle" and entry["owner"] == peer_id
	var choose_perk := castle_owned and CastleProgression.tier_choice_bit(upgrade + 1) != 0
	_garrison.visible = choose_perk
	_garrison.disabled = _upgrade.disabled
	if choose_perk:
		_upgrade.text = "Upgrade · Logistics"
	_castle_perks.visible = castle_owned and (choose_perk or upgrade >= 5)
	if choose_perk:
		_castle_perks.text = "Logistics +1 slot per producer\nGarrison +2 slots per nearby barracks"
	elif _castle_perks.visible:
		var perks := CastleProgression.tier_perks(entry)
		_castle_perks.text = "Logistics %d · Garrison %d" % [perks.x, perks.y]
	_shortage.visible = _upgrade.visible and _upgrade.disabled
	if _next.visible:
		ResourceAmounts.set_resource_line(_next, ResourceAmounts.resource_price(price))
	if _shortage.visible:
		var status := (
			["Armour full"] if full else ["Short "] + ResourceAmounts.resource_price(short)
		)
		ResourceAmounts.set_resource_line(_shortage, status)
	var info: Array
	_slots.visible = BuildingLevels.is_producer(kind) and entry["owner"] == peer_id
	if BuildingLevels.is_producer(kind):
		var sticker := "stone" if kind == "mine" else "log"
		var producer: RefCounted = (
			_map.mine_production if kind == "mine" else _map.sawmill_production
		)
		var factor: float = producer.output_factor(_selected)
		var rate := BuildingLevels.per_minute(kind, upgrade) * factor
		info = _rate(sticker, rate)
		if _slots.visible:
			var slots := ProducerSlots.status(_map, StringName(kind), peer_id)
			_slots.text = "Slots %d/%d" % [slots.x, slots.y]
		if _next.visible and factor == 1.0:
			var gain := BuildingLevels.per_minute(kind, upgrade + 1) - rate
			info.append_array(["   "] + _rate(sticker, gain, "+"))
	elif kind == "castle" and can_forge:
		info = ["+%d maximum HP" % BuildingLevels.CASTLE_HP_PER_UPGRADE] if _upgrade.visible else []
	elif kind != "castle" or castle_owned:
		info = ["+1 shield heart"] if _forging else ["Unlocks armour forging"]
	var pending: Vector2i = _requests.stockpile_for(peer_id)
	_pending.visible = entry["owner"] == peer_id and BuildingLevels.is_producer(kind)
	_collect.visible = _pending.visible
	_collect.disabled = pending == Vector2i.ZERO
	_siege.visible = SiegeWindows.is_home(entry) and entry["owner"] == peer_id
	if _siege.visible:
		var mins := ceili(_sieges.remaining(entry["anchor"]) / 60.0)
		_siege.disabled = mins > 0
		_siege.text = "Siege open · %d min" % mins if mins > 0 else "Open 30 min siege"
	if _pending.visible:
		ResourceAmounts.set_resource_line(
			_pending,
			(
				["Stockpile  "]
				+ ResourceAmounts.resource_amount(
					"log", "%d/%d" % [pending.x, Tuning.PRODUCTION_STOCKPILE_CAP.x]
				)
				+ ["   "]
				+ ResourceAmounts.resource_amount(
					"stone", "%d/%d" % [pending.y, Tuning.PRODUCTION_STOCKPILE_CAP.y]
				)
			)
		)
	_info.visible = not info.is_empty()
	ResourceAmounts.set_resource_line(_info, info)
	_update_siege_status(entry)
	_panel.visible = not _menu.is_open() and not HudLayoutVisual.blocks_hud_actions()
	var travel_origin := _selected if _panel.visible and castle_owned else 0
	_travel.present(travel_origin, upgrade + 1)
	if _panel.visible:
		var target := _map.get_global_transform_with_canvas() * _map.map_to_local(entry["anchor"])
		_panel.place_at(target)


func _update_siege_status(entry: Dictionary) -> void:
	var status := ""
	if SiegeWindows.is_home(entry):
		var seconds := ceili(_sieges.remaining(entry["anchor"]))
		if seconds > 0:
			status = (
				"Under siege: %02d:%02d left, castle can be captured"
				% [floori(seconds / 60.0), seconds % 60]
			)
		elif _sieges.home_protected(entry):
			status = (
				"Protected: %d of %d raid damage left"
				% [_sieges.raid_damage_left(entry["owner"]), SiegeWindows.RAID_BUDGET]
			)
	_siege_status.text = status
	_siege_status.visible = not status.is_empty()


static func _rate(sticker: String, per_minute: float, prefix := "") -> Array:
	var digits := ("%.1f" % per_minute).trim_suffix(".0")
	return ResourceAmounts.resource_amount(sticker, "%s%s/min" % [prefix, digits])


func _open_guide() -> void:
	var entry: Dictionary = _requests.placement(_selected)
	var page := &"sieges" if SiegeWindows.is_home(entry) else StringName(entry.get("name", ""))
	_menu.open_contextual_guide(page)


func _request_selected() -> void:
	if _forging:
		_requests.forge(_selected)
	else:
		_requests.upgrade(_selected)
