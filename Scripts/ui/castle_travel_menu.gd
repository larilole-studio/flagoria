class_name CastleTravelMenu
extends VBoxContainer

var _travel: CastleTravel
var _origin := 0
var _expanded := false
var _seen: Dictionary[int, bool] = {}
var _shown_options: Array = []
var _toggle: Button
var _actions := HBoxContainer.new()
var _destination: OptionButton
var _travel_button: Button
var _status: Label


func build(travel: CastleTravel, tooltip: WorldTooltip) -> void:
	_travel = travel
	name = "CastleTravel"
	_toggle = Button.new()
	_toggle.name = "ShowTravel"
	_toggle.text = "Castle Warp"
	_toggle.pressed.connect(_toggle_travel)
	add_child(_toggle)
	tooltip.register_action(_toggle)
	_actions.name = "Actions"
	add_child(_actions)
	_destination = OptionButton.new()
	_destination.name = "Destination"
	_destination.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_actions.add_child(_destination)
	tooltip.register_action(_destination)
	_travel_button = Button.new()
	_travel_button.name = "Warp"
	_travel_button.text = "Warp"
	_travel_button.pressed.connect(_begin_warp)
	_actions.add_child(_travel_button)
	tooltip.register_action(_travel_button)
	_status = Label.new()
	_status.name = "TravelStatus"
	_status.custom_minimum_size.x = 150
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_status)
	hide()


func present(origin: int, level := 0) -> void:
	if origin != _origin:
		if _origin > 0 and not _toggle.disabled:
			_seen[_origin] = true
		_origin = origin
		_expanded = false
		_shown_options = []
		_travel.inspect(0)
	visible = origin > 0
	if not visible:
		return
	_toggle.disabled = level < CastleTravelState.MIN_LEVEL
	if _toggle.disabled:
		_toggle.text = "Warp requires Lv %d" % CastleTravelState.MIN_LEVEL
	else:
		_toggle.text = "Warp unlocked" if not _seen.has(origin) else "Castle Warp"
	_actions.visible = _expanded
	if not _expanded:
		_status.hide()
		return
	var report := _travel.offer()
	var options: Array = report.get("options", [])
	if options != _shown_options:
		_update_destinations(options)
	_destination.visible = not options.is_empty()
	var seconds := int(report.get("seconds", 0))
	var reason := _refusal(report, options)
	_travel_button.disabled = seconds > 0 or not reason.is_empty()
	_status.text = "Warping · %d s" % seconds if seconds > 0 else str(report.get("notice", ""))
	if _status.text.is_empty():
		_status.text = reason
	_status.visible = not _status.text.is_empty()


func _toggle_travel() -> void:
	_expanded = not _expanded
	_seen[_origin] = true
	_travel.inspect(_origin if _expanded else 0)


func _update_destinations(options: Array) -> void:
	var active := _destination.get_selected_id()
	_destination.clear()
	for row: Array in options:
		_destination.add_item("Castle %s" % row[1], row[0])
		if row[0] == active:
			_destination.select(_destination.item_count - 1)
	if _destination.selected < 0 and _destination.item_count > 0:
		_destination.select(0)
	_shown_options = options


func _refusal(report: Dictionary, options: Array) -> String:
	if report.is_empty():
		return "Checking castle routes"
	if options.is_empty():
		return "Own another Lv 6 castle to warp"
	if _destination.selected < 0:
		return "Choose a destination"
	return options[_destination.selected][2]


func _begin_warp() -> void:
	if _destination.selected >= 0:
		_travel.begin(_origin, _destination.get_selected_id())
