extends Control

signal closed

const GuideData := preload("res://Scripts/shell/player_guide_data.gd")
const MENU_THEME := preload("res://art/ui/main_menu_theme.tres")
const PANEL_WIDTH := 360.0
const INSET := 12.0

var _pages := GuideData.pages()
var _panel: PanelContainer
var _close_button: Button
var _back: Button
var _search: LineEdit
var _scroll: ScrollContainer
var _results: VBoxContainer
var _article: VBoxContainer
var _article_category: Label
var _article_title: Label
var _article_body: Label
var _page_id: StringName


func _ready() -> void:
	name = "PlayerGuide"
	add_to_group("ui_menu")
	theme = MENU_THEME
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(0.078, 0.106, 0.106, 0.72)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_panel = PanelContainer.new()
	_panel.theme_type_variation = &"KeyboardPanel"
	add_child(_panel)
	resized.connect(_fit_panel)
	_fit_panel()

	var margin := MarginContainer.new()
	_panel.add_child(margin)
	var rows := VBoxContainer.new()
	margin.add_child(rows)
	var header := HBoxContainer.new()
	rows.add_child(header)
	var title := _label("Player Guide", 22)
	title.theme_type_variation = &"TitleLabel"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	_close_button = _button("GuideClose", "Close", close)
	header.add_child(_close_button)

	_search = LineEdit.new()
	_search.name = "GuideSearch"
	_search.placeholder_text = "Search guide"
	_search.clear_button_enabled = true
	_search.custom_minimum_size.y = 25.0
	_search.add_theme_font_size_override("font_size", 13)
	_search.text_changed.connect(_refresh_results)
	rows.add_child(_search)
	_back = _button("GuideBack", "Back to guide", navigate_back)
	_back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_back.hide()
	rows.add_child(_back)

	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.follow_focus = true
	rows.add_child(_scroll)
	_results = VBoxContainer.new()
	_results.name = "GuideResults"
	_results.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_results)
	_article = VBoxContainer.new()
	_article.name = "GuideArticle"
	_article.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_article.hide()
	_scroll.add_child(_article)
	_article_category = _label("", 12)
	_article_category.modulate = Color(0.78, 0.84, 0.8)
	_article.add_child(_article_category)
	_article_title = _label("", 18)
	_article_title.name = "GuideArticleTitle"
	_article.add_child(_article_title)
	_article_body = _label("", 13)
	_article_body.name = "GuideArticleBody"
	_article_body.add_theme_font_override("font", ThemeDB.fallback_font)
	_article_body.add_theme_constant_override("line_spacing", 3)
	_article_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_article.add_child(_article_body)

	_refresh_results("")
	_close_button.grab_focus()


func open_page(page_id: StringName) -> bool:
	if not _pages.has(page_id):
		return false
	var page: Dictionary = _pages[page_id]
	_page_id = page_id
	_article_category.text = page["category"]
	_article_title.text = page["title"]
	_article_body.text = page["body"]
	_show_article(true)
	_back.grab_focus()
	return true


func navigate_back() -> void:
	if not _article.visible:
		close()
		return
	_show_article(false)
	var page_button := _results.find_child("GuidePage_" + String(_page_id), true, false) as Button
	if page_button != null:
		page_button.grab_focus()
	else:
		_close_button.grab_focus()


func close() -> void:
	hide()
	closed.emit()


func _fit_panel() -> void:
	var width := minf(PANEL_WIDTH, size.x - 2.0 * INSET)
	_panel.position = Vector2((size.x - width) / 2.0, INSET)
	_panel.size = Vector2(width, size.y - 2.0 * INSET)


func _show_article(active: bool) -> void:
	_search.visible = not active
	_results.visible = not active
	_back.visible = active
	_article.visible = active
	_scroll.scroll_vertical = 0


func _refresh_results(text: String) -> void:
	for child in _results.get_children():
		child.free()
	var query := text.strip_edges().to_lower()
	for category in GuideData.CATEGORIES:
		var group := VBoxContainer.new()
		group.add_theme_constant_override("separation", 3)
		var heading := _label(category, 13)
		group.add_child(heading)
		for page_id: StringName in _pages:
			var page: Dictionary = _pages[page_id]
			if page["category"] != category:
				continue
			if query.is_empty() or _matches(page, query):
				var button := _button(
					"GuidePage_" + String(page_id), page["title"], open_page.bind(page_id)
				)
				button.alignment = HORIZONTAL_ALIGNMENT_LEFT
				group.add_child(button)
		if group.get_child_count() == 1:
			if not query.is_empty():
				group.free()
				continue
			heading.modulate = Color(0.7, 0.7, 0.7)
		_results.add_child(group)
	if _results.get_child_count() == 0:
		var empty := _label("No pages match your search.", 13)
		empty.name = "GuideEmpty"
		_results.add_child(empty)
	_scroll.scroll_vertical = 0


static func _matches(page: Dictionary, query: String) -> bool:
	return page["title"].to_lower().contains(query) or page["body"].to_lower().contains(query)


static func _button(node_name: String, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = text
	button.custom_minimum_size.y = 24.0
	button.add_theme_font_size_override("font_size", 13)
	button.pressed.connect(action)
	return button


static func _label(text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	return label
