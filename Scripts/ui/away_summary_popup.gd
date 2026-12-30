class_name AwaySummaryPopup
extends PanelContainer

const ResourceAmounts := preload("res://Scripts/ui/resource_amounts.gd")


func show_report(report: Dictionary) -> void:
	if report.is_empty():
		queue_free()
		return
	name = "AwaySummary"
	z_index = 30
	theme = preload("res://art/ui/main_menu_theme.tres")
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	add_child(margin)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 8)
	margin.add_child(rows)
	_add_text(rows, "While you were away")

	var production := ResourceAmounts.resource_line(12)
	production.name = "AwayProduction"
	rows.add_child(production)
	var collected: Vector2i = report.get("collected", Vector2i.ZERO)
	ResourceAmounts.set_resource_line(
		production,
		(
			["Production collected  "] + ResourceAmounts.resource_price(collected)
			if collected != Vector2i.ZERO
			else ["No production collected"]
		)
	)
	_add_text(rows, _damage_line(report.get("damage", []))).name = "AwayDamage"
	_add_text(rows, _holdings_line("Lost", report.get("lost", {})))
	_add_text(rows, _holdings_line("Gained", report.get("gained", {})))

	var dismiss := Button.new()
	dismiss.name = "Dismiss"
	dismiss.text = "Done"
	dismiss.pressed.connect(queue_free)
	rows.add_child(dismiss)
	get_viewport().size_changed.connect(_place_report)
	_place_report.call_deferred()


func _place_report() -> void:
	var viewport := get_viewport_rect().size
	size = get_combined_minimum_size()
	var fit := (viewport - Vector2(24, 24)) / size
	scale = Vector2.ONE * minf(1.0, minf(fit.x, fit.y))
	position = (viewport - size * scale) * 0.5


static func _add_text(rows: VBoxContainer, value: String) -> Label:
	var label := Label.new()
	label.text = value
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = 280
	rows.add_child(label)
	return label


static func _damage_line(damage: Array) -> String:
	if damage.is_empty():
		return "No building damage"
	var amounts := {}
	for row: Variant in damage:
		if not row is Array or row.size() != 2 or not (row[1] is int or row[1] is float):
			continue
		var label := str(row[0]).replace("_", " ").capitalize()
		amounts[label] = amounts.get(label, 0) + int(row[1])
	var pieces := PackedStringArray()
	for label in amounts:
		pieces.append("%s %d HP" % [label, amounts[label]])
	return "Damage  " + ", ".join(pieces)


static func _holdings_line(verb: String, counts: Dictionary) -> String:
	if counts.is_empty():
		return "No holdings " + verb.to_lower()
	var pieces := PackedStringArray()
	for label in counts:
		pieces.append("%d %s%s" % [counts[label], label, "" if counts[label] == 1 else "s"])
	return verb + "  " + ", ".join(pieces)
