extends RefCounted
## Inline resource stickers and digits for HUD labels and world prompts.


static func resource_amount(sprite: String, amount: String) -> Array:
	return [RoundHudStyle.texture(sprite), " " + amount]


static func trade_offer(price: Vector2i) -> Array:
	return resource_amount("log", str(price.x)) + [" → "] + resource_amount("stone", str(price.y))


static func resource_price(amount: Vector2i, prefix := "") -> Array:
	var parts: Array = []
	if amount.x != 0 or amount.y == 0:
		parts.append_array(resource_amount("log", prefix + str(amount.x)))
	if amount.y != 0:
		if not parts.is_empty():
			parts.append(" + ")
		parts.append_array(resource_amount("stone", prefix + str(amount.y)))
	return parts


static func resource_line(font_size: int) -> RichTextLabel:
	var line := RichTextLabel.new()
	line.fit_content = true
	line.scroll_active = false
	line.autowrap_mode = TextServer.AUTOWRAP_OFF
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.texture_filter = RoundHudStyle.FILTER
	line.add_theme_font_size_override("normal_font_size", font_size)
	return line


static func resource_button_line(button: Button) -> RichTextLabel:
	var line := resource_line(button.get_theme_font_size("font_size"))
	line.name = "ResourceAmounts"
	line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	line.add_theme_color_override("default_color", button.get_theme_color("font_color"))
	button.add_child(line)
	line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return line


static func set_resource_line(line: RichTextLabel, parts: Array) -> void:
	if line.get_meta(&"resource_parts", []) == parts:
		return
	line.set_meta(&"resource_parts", parts)
	line.clear()
	var icon_size := line.get_theme_font_size("normal_font_size") + 2
	for part: Variant in parts:
		if part is Texture2D:
			line.add_image(part, icon_size, icon_size, Color.WHITE, INLINE_ALIGNMENT_CENTER)
		else:
			line.add_text(part)
