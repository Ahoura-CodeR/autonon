class_name Hud
extends CanvasLayer
## Dark technical HUD built in code: top bar, event feed, inspector, charts, report and event panels.

signal speed_requested(index: int)
signal action_requested(action: String)
signal event_requested(type: String)
signal level_requested(bus: String, value: float)

const SPEED_LABELS := ["II", "1x", "2x", "5x", "10x", "20x"]

var world: World
var root: Control
var time_label: Label
var chips: Dictionary = {}
var speed_buttons: Array = []
var level_sliders: Dictionary = {}
var feed: RichTextLabel
var news: RichTextLabel
var _news_lines: Array = []
var _news_snapshot: Array = []
var feed_lines: Array = []
var inspector_box: VBoxContainer
var inspector_panel: PanelContainer
var chart: MiniChart
var chart_panel: PanelContainer
var report_panel: PanelContainer
var report_text: RichTextLabel
var events_panel: PanelContainer
var toast_box: VBoxContainer
var day_card: PanelContainer
var day_card_box: VBoxContainer
var _day_highlights: Array = []
var banner: Label
## One-line subtitle for whatever the camera is looking at (phase 5). Off with S.
var caption: Label
var caption_on := true
var _caption_left := 0.0
var selected_citizen: int = -1
var selected_building: int = -1
var _timer: Timer
var city_panel: PanelContainer
var _top_bar: PanelContainer
var _ctrl_bar: PanelContainer
var _feed_panel: PanelContainer
var city_box: VBoxContainer


func _ready() -> void:
	layer = 10
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UiTheme.make()
	add_child(root)
	_build_top_bar()
	_build_control_bar()
	_build_feed()
	_build_inspector()
	_build_chart()
	_build_report()
	_build_events_panel()
	_build_city_panel()
	_build_day_card()
	_build_toasts()
	_build_caption()
	root.resized.connect(_layout)
	_layout.call_deferred()
	_timer = Timer.new()
	_timer.wait_time = 0.25
	_timer.autostart = true
	_timer.timeout.connect(refresh)
	add_child(_timer)


## A 9:16 frame is the delivery format for clips, and the fixed landscape offsets leave the control
## bar and feed stranded mid-frame there. Narrow the top readouts and let both bars span the width.
func _layout() -> void:
	if root == null or root.size.x <= 1.0:
		return
	var sz := root.size
	var portrait := sz.x < sz.y * 1.2
	for k in ["jobs", "money", "food", "mood"]:
		if chips.has(k):
			chips[k].visible = not portrait
	time_label.custom_minimum_size = Vector2(120 if portrait else 175, 0)
	_top_bar.offset_bottom = 86 if portrait else 100
	_feed_panel.offset_left = 14
	_feed_panel.offset_right = sz.x - 14 if portrait else 350
	_ctrl_bar.offset_left = -sz.x * 0.5 + 14 if portrait else -370
	_ctrl_bar.offset_right = sz.x * 0.5 - 14 if portrait else 370
	if caption != null:
		var r := caption_rect(sz)
		caption.position = r.position
		caption.size = r.size
		caption.add_theme_font_size_override("font_size", 18 if portrait else 22)


## Where the subtitle sits: centred just above the control bar, which is anchored to the bottom edge
## (-76 to -14) in both formats. Portrait gets wider side margins and smaller type because the same
## sentence has far less room across a 9:16 frame. Pure so the test can check both formats.
static func caption_rect(sz: Vector2) -> Rect2:
	var portrait := sz.x < sz.y * 1.2
	var margin := sz.x * 0.18 if portrait else sz.x * 0.1
	var height := 64.0 if portrait else 52.0
	return Rect2(margin, sz.y - 84.0 - height, sz.x - margin * 2.0, height)


func _build_caption() -> void:
	caption = UiTheme.label("", 22, UiTheme.TEXT)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caption.set_anchors_preset(Control.PRESET_TOP_LEFT)
	caption.add_theme_constant_override("outline_size", 6)
	caption.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.92))
	caption.visible = false
	# Child of the layer, not of `root`, so hide_panels() can hide every panel and leave the subtitle up.
	# It no longer inherits root's theme, so hand it over (the Persian font lives there).
	caption.theme = root.theme
	add_child(caption)


## Show one line of narration under the shot. `seconds` is how long it stays up.
func show_caption(text: String, seconds: float = 6.0) -> void:
	if caption == null or text.strip_edges() == "":
		return
	caption.text = text
	caption.visible = caption_on
	_caption_left = seconds


## --hideui=1: hide every panel, toast and day card but not the subtitle (which sits beside `root`).
## H and the thumbnail mode still hide the whole layer, subtitle included.
func hide_panels(on: bool = true) -> void:
	if root != null:
		root.visible = not on


func toggle_caption() -> bool:
	caption_on = not caption_on
	if caption != null and not caption_on:
		caption.visible = false
	return caption_on


func _process(delta: float) -> void:
	if _caption_left <= 0.0:
		return
	_caption_left -= delta
	if _caption_left <= 0.0 and caption != null:
		caption.visible = false


func set_world(w: World) -> void:
	if world != null and world.event_logged.is_connected(_on_event):
		world.event_logged.disconnect(_on_event)
	world = w
	world.event_logged.connect(_on_event)
	feed_lines.clear()
	feed.text = ""
	_day_highlights.clear()
	if day_card != null:
		day_card.visible = false
	selected_citizen = -1
	selected_building = -1
	refresh()


# ------------------------------------------------------------------ construction
func _build_top_bar() -> void:
	var p := PanelContainer.new()
	_top_bar = p
	root.add_child(p)
	p.set_anchors_preset(Control.PRESET_TOP_WIDE)
	p.offset_left = 14
	p.offset_right = -14
	p.offset_top = 12
	p.offset_bottom = 100
	p.add_theme_stylebox_override("panel", UiTheme.box(Color("#101d22", 0.96), Color("#36564c"), 16, 12, 1))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 7)
	p.add_child(v)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	v.add_child(h)
	var mark := TextureRect.new()
	mark.texture = _icon("city", 27)
	mark.custom_minimum_size = Vector2(27, 27)
	mark.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mark.modulate = UiTheme.ACCENT
	h.add_child(mark)
	var brand := VBoxContainer.new()
	brand.add_theme_constant_override("separation", 0)
	brand.add_child(UiTheme.label("C I V I T A S", 17, Color("#f4f1df")))
	brand.add_child(UiTheme.label("شهر زنده  ·  هر شهروند، یک داستان", 10, Color("#9ab6a7")))
	h.add_child(brand)
	h.add_child(VSeparator.new())
	time_label = UiTheme.label("روز ۱  ·  ۰۶:۰۰", 15, Color("#f2d28a"))
	time_label.custom_minimum_size = Vector2(175, 0)
	h.add_child(time_label)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(spacer)
	for key in [["pop", "people"], ["jobs", "city"], ["money", "money"], ["food", "food"], ["treasury", "money"], ["mood", "mood"]]:
		var chip := HBoxContainer.new()
		chip.add_theme_constant_override("separation", 4)
		var ic := TextureRect.new()
		ic.texture = _icon(str(key[1]), 13)
		ic.custom_minimum_size = Vector2(13, 13)
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.modulate = Color("#9ab6a7")
		chip.add_child(ic)
		var l := UiTheme.label("", 11, UiTheme.TEXT)
		l.add_theme_color_override("font_color", Color("#d8e7dc"))
		chip.add_child(l)
		h.add_child(chip)
		chips[key[0]] = l
	banner = UiTheme.label("", 12, UiTheme.WARN)
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(banner)


func _build_control_bar() -> void:
	var p := PanelContainer.new()
	_ctrl_bar = p
	root.add_child(p)
	p.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	p.offset_left = -530
	p.offset_right = 530
	p.offset_top = -76
	p.offset_bottom = -14
	p.add_theme_stylebox_override("panel", UiTheme.box(Color("#101d22", 0.97), Color("#49675b"), 18, 8, 1))
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 6)
	p.add_child(h)
	var group := ButtonGroup.new()
	for i in SPEED_LABELS.size():
		var b := Button.new()
		b.text = ["||", "۱×", "۲×", "۵×", "۱۰×", "۲۰×"][i]
		b.tooltip_text = ["توقف", "سرعت عادی", "دو برابر", "پنج برابر", "ده برابر", "بیست برابر"][i]
		b.toggle_mode = true
		b.button_group = group
		b.custom_minimum_size = Vector2(46, 38)
		b.pressed.connect(func(): speed_requested.emit(i))
		h.add_child(b)
		speed_buttons.append(b)
	speed_buttons[1].button_pressed = true
	h.add_child(VSeparator.new())
	for pair in [["رویداد", "events"], ["آمار", "charts"], ["گزارش", "report"], ["ذخیره", "save"], ["بارگذاری", "load"], ["شهر تازه", "new"]]:
		var b2 := Button.new()
		b2.text = " " + str(pair[0])
		b2.icon = _icon(str(pair[1]), 15)
		b2.expand_icon = false
		b2.add_theme_constant_override("h_separation", 6)
		b2.custom_minimum_size = Vector2(78, 38)
		var act: String = pair[1]
		b2.pressed.connect(func(): action_requested.emit(act))
		h.add_child(b2)
	# Three bus sliders: the brief asks for separate music / ambient / sfx levels, and they stay
	# in sync with the M mute key because both drive the same AudioServer bus.
	h.add_child(VSeparator.new())
	var bus_icon := TextureRect.new()
	bus_icon.texture = _icon("charts", 15)
	bus_icon.custom_minimum_size = Vector2(15, 15)
	bus_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	bus_icon.modulate = Color("#9ab6a7")
	h.add_child(bus_icon)
	for bus_row in [["Music", -14], ["Ambient", -14], ["SFX", -10]]:
		var bname := str(bus_row[0])
		var s := HSlider.new()
		s.min_value = 0.0
		s.max_value = 1.0
		s.step = 0.05
		s.value = 1.0
		s.custom_minimum_size = Vector2(46, 20)
		s.tooltip_text = Fa.t("vol_" + bname)
		s.value_changed.connect(func(v: float): level_requested.emit(bname, v))
		h.add_child(s)
		level_sliders[bname] = s


func _build_feed() -> void:
	var p := PanelContainer.new()
	_feed_panel = p
	root.add_child(p)
	p.anchor_top = 1.0
	p.anchor_bottom = 1.0
	p.offset_left = 14
	p.offset_right = 350
	p.offset_top = -245
	p.offset_bottom = -92
	var v := VBoxContainer.new()
	p.add_child(v)
	v.add_child(UiTheme.label(Fa.t("live_feed"), 11, UiTheme.ACCENT))
	feed = RichTextLabel.new()
	feed.language = "fa"
	feed.bbcode_enabled = true
	feed.scroll_following = true
	feed.size_flags_vertical = Control.SIZE_EXPAND_FILL
	feed.add_theme_font_size_override("normal_font_size", 12)
	v.add_child(feed)
	news = RichTextLabel.new()
	news.language = "fa"
	news.bbcode_enabled = true
	news.scroll_following = true
	news.fit_content = false
	news.custom_minimum_size = Vector2(0, 34)
	news.add_theme_font_size_override("normal_font_size", 11)
	v.add_child(news)


func _build_inspector() -> void:
	inspector_panel = PanelContainer.new()
	root.add_child(inspector_panel)
	inspector_panel.anchor_left = 1.0
	inspector_panel.anchor_right = 1.0
	inspector_panel.anchor_bottom = 0.0
	inspector_panel.offset_left = -326
	inspector_panel.offset_right = -14
	inspector_panel.offset_top = 112
	inspector_panel.grow_vertical = Control.GROW_DIRECTION_END
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	inspector_panel.add_child(sc)
	inspector_box = VBoxContainer.new()
	inspector_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inspector_box.add_theme_constant_override("separation", 4)
	sc.add_child(inspector_box)


func _build_chart() -> void:
	chart_panel = PanelContainer.new()
	root.add_child(chart_panel)
	chart_panel.anchor_left = 0.5
	chart_panel.anchor_right = 0.5
	chart_panel.anchor_top = 1.0
	chart_panel.anchor_bottom = 1.0
	chart_panel.offset_left = -300
	chart_panel.offset_right = 300
	chart_panel.offset_top = -210
	chart_panel.offset_bottom = -10
	chart_panel.visible = false
	var v := VBoxContainer.new()
	chart_panel.add_child(v)
	v.add_child(UiTheme.label(Fa.t("trends"), 11, UiTheme.MUTED))
	chart = MiniChart.new()
	chart.custom_minimum_size = Vector2(580, 160)
	v.add_child(chart)


func _build_report() -> void:
	report_panel = PanelContainer.new()
	root.add_child(report_panel)
	report_panel.set_anchors_preset(Control.PRESET_CENTER)
	report_panel.offset_left = -420
	report_panel.offset_right = 420
	report_panel.offset_top = -330
	report_panel.offset_bottom = 330
	report_panel.visible = false
	var v := VBoxContainer.new()
	report_panel.add_child(v)
	var top := HBoxContainer.new()
	v.add_child(top)
	var t := UiTheme.label(Fa.t("report_title"), 13, UiTheme.ACCENT)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(t)
	var export_btn := Button.new()
	export_btn.text = Fa.t("export_md")
	export_btn.pressed.connect(func(): action_requested.emit("export_report"))
	top.add_child(export_btn)
	var close := Button.new()
	close.text = Fa.t("close")
	close.pressed.connect(func(): report_panel.visible = false)
	top.add_child(close)
	report_text = RichTextLabel.new()
	report_text.language = "fa"
	report_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	report_text.selection_enabled = true
	report_text.add_theme_font_size_override("normal_font_size", 12)
	v.add_child(report_text)


func _build_events_panel() -> void:
	events_panel = PanelContainer.new()
	root.add_child(events_panel)
	events_panel.anchor_left = 0.0
	events_panel.offset_left = 14
	events_panel.offset_top = 112
	events_panel.offset_right = 310
	events_panel.visible = false
	var v := VBoxContainer.new()
	events_panel.add_child(v)
	v.add_child(UiTheme.label(Fa.t("crisis_title"), 11, UiTheme.MUTED))
	v.add_child(UiTheme.label(Fa.t("crisis_hint"), 11, UiTheme.MUTED))


func fill_events_panel() -> void:
	var v: VBoxContainer = events_panel.get_child(0)
	while v.get_child_count() > 2:
		var ch := v.get_child(2)
		v.remove_child(ch)
		ch.queue_free()
	for key in world.cfg["events"]:
		var d: Dictionary = world.cfg["events"][key]
		var b := Button.new()
		b.text = Fa.digits("%s  (%d %s)" % [Fa.event_label(str(d["label"])), int(d["duration_days"]), Fa.t("days_short")])
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var k: String = key
		b.pressed.connect(func(): event_requested.emit(k))
		v.add_child(b)


## Who runs the city right now: mayor, tax, next election, who is in jail. Reads World.state only.
func _build_city_panel() -> void:
	city_panel = PanelContainer.new()
	root.add_child(city_panel)
	city_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	city_panel.offset_left = 14
	city_panel.offset_right = 300
	city_panel.offset_top = 112
	city_panel.add_theme_stylebox_override("panel", UiTheme.box(Color("#101d22", 0.92), Color("#36564c"), 14, 8, 1))
	city_box = VBoxContainer.new()
	city_box.add_theme_constant_override("separation", 2)
	city_panel.add_child(city_box)
	city_panel.visible = false


func fill_city_panel() -> void:
	if world == null or not city_panel.visible:
		return
	for ch in city_box.get_children():
		city_box.remove_child(ch)
	var mayor_id := int(world.gov.get("mayor", -1))
	_line_in(city_box, Fa.t("mayor"), UiTheme.MUTED, 11)
	if mayor_id >= 0:
		var mayor: Citizen = world.citizens.get(mayor_id)
		_line_in(city_box, Fa.digits("%s  ·  مالیات %d%%" % [Fa.person(mayor.name) if mayor != null else "؟", int(round(float(world.gov.get("tax", 0.0)) * 100.0))]), Color("#f2d28a"), 13)
		var day_elected := int(world.gov.get("elected_day", 0))
		_line_in(city_box, Fa.digits("دوره از روز %d  ·  انتخابات بعدی روز %d" % [day_elected, day_elected + Society.ELECTION_EVERY_DAYS]), UiTheme.TEXT, 11)
		var votes: Array = world.gov.get("votes", [])
		if votes.size() == 3:
			_line_in(city_box, Fa.digits("آرا  %d / %d / %d" % [int(votes[0]), int(votes[1]), int(votes[2])]), UiTheme.TEXT, 11)
	else:
		_line_in(city_box, "هنوز انتخاباتی برگزار نشده", UiTheme.MUTED, 11)
	var jailed: Array = []
	var now := world.tick
	for c in world.citizen_list:
		if c.alive and c.jail_until > now:
			jailed.append(Fa.digits("%s (%.1f روز)" % [Fa.person(c.name), float(c.jail_until - now) / float(World.TICKS_PER_DAY)]))
	_line_in(city_box, Fa.digits("%s  %d/%d" % [Fa.t("jail"), jailed.size(), Society.MAX_JAILED]), UiTheme.MUTED, 11)
	_line_in(city_box, "، ".join(jailed) if jailed.size() > 0 else Fa.t("empty"), UiTheme.BAD if jailed.size() > 0 else UiTheme.GOOD, 11)


## SVG icon in assets/icons, tinted by the caller through modulate. Missing file = no icon, no error.
func _icon(name: String, px: int = 16) -> Texture2D:
	var path := "res://assets/icons/%s.svg" % name
	if not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D


static func _line_in(box: VBoxContainer, text: String, color: Color, size: int) -> void:
	var l := UiTheme.label(text, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(l)


func _build_day_card() -> void:
	day_card = PanelContainer.new()
	root.add_child(day_card)
	day_card.set_anchors_preset(Control.PRESET_CENTER_TOP)
	day_card.offset_left = -250
	day_card.offset_right = 250
	day_card.offset_top = 148
	day_card.offset_bottom = 320
	day_card.add_theme_stylebox_override("panel", UiTheme.box(Color("#0e1a1e", 0.94), UiTheme.WARN, 12, 12, 1))
	day_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	day_card.visible = false
	day_card_box = VBoxContainer.new()
	day_card_box.add_theme_constant_override("separation", 4)
	day_card_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	day_card.add_child(day_card_box)


## End-of-day card for narration: the three loudest things that happened, plus the day's numbers.
func _show_day_card(e: Dictionary) -> void:
	var top: Array = _day_highlights.duplicate()
	top.sort_custom(func(a, b): return int(a["score"]) > int(b["score"]))
	for ch in day_card_box.get_children():
		day_card_box.remove_child(ch)
		ch.queue_free()
	day_card_box.add_child(UiTheme.label(Fa.digits("پایان روز %d" % int(e.get("day", 0))), 15, UiTheme.WARN))
	var d: Dictionary = e.get("details", {})
	day_card_box.add_child(UiTheme.label(Fa.digits("جمعیت %d  ·  شاغل %d  ·  میانگین پول $%.0f  ·  گرسنه %d" % [
		int(d.get("population", 0)), int(d.get("employed", 0)), float(d.get("avg_money", 0.0)), int(d.get("starving", 0))]), 11, UiTheme.MUTED))
	var shown := 0
	for item in top:
		if shown >= 3:
			break
		var l := UiTheme.label("· " + str(item["text"]), 12, UiTheme.TEXT)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		day_card_box.add_child(l)
		shown += 1
	if shown == 0:
		day_card_box.add_child(UiTheme.label("• روز آرام و بیخبر", 12, UiTheme.MUTED))
	_day_highlights.clear()
	day_card.visible = true
	day_card.modulate.a = 1.0
	var tw := create_tween()
	tw.tween_interval(9.0)
	tw.tween_property(day_card, "modulate:a", 0.0, 0.8)
	tw.tween_callback(func(): day_card.visible = false)


func _build_toasts() -> void:
	toast_box = VBoxContainer.new()
	toast_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	toast_box.offset_left = -220
	toast_box.offset_right = 220
	toast_box.offset_top = 90
	toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(toast_box)


func toast(text: String, color: Color = UiTheme.ACCENT) -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiTheme.box(Color(0.05, 0.07, 0.1, 0.95), color, 8, 8, 1))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := UiTheme.label(text, 13, color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.add_child(l)
	toast_box.add_child(p)
	while toast_box.get_child_count() > 3:
		toast_box.get_child(0).queue_free()
		toast_box.remove_child(toast_box.get_child(0))
	var tw := create_tween()
	tw.tween_interval(3.5)
	tw.tween_property(p, "modulate:a", 0.0, 0.6)
	tw.tween_callback(p.queue_free)


# ------------------------------------------------------------------ selection
func select_citizen(id: int) -> void:
	selected_citizen = id
	selected_building = -1
	refresh()


func select_building(id: int) -> void:
	selected_building = id
	selected_citizen = -1
	refresh()


func clear_selection() -> void:
	selected_citizen = -1
	selected_building = -1
	refresh()


func toggle(panel: String) -> void:
	match panel:
		"charts":
			chart_panel.visible = not chart_panel.visible
		"events":
			events_panel.visible = not events_panel.visible
			if events_panel.visible:
				fill_events_panel()
		"report":
			report_panel.visible = not report_panel.visible
			if report_panel.visible and world != null:
				report_text.text = Report.build(world)
		"city":
			city_panel.visible = not city_panel.visible
			fill_city_panel()


func set_speed_button(index: int) -> void:
	speed_buttons[index].button_pressed = true


# ------------------------------------------------------------------ live updates
func refresh() -> void:
	if world == null or root == null:
		return
	time_label.text = Fa.digits("روز %d  ·  %s" % [world.day(), world.clock_string()])
	if news != null and world.recent_news != _news_snapshot:
		show_news(world.recent_news)
	var m := Report.metrics(world)
	chips["pop"].text = Fa.digits("جمعیت  %d" % int(m["pop"]))
	chips["jobs"].text = Fa.digits("شاغل  %d/%d" % [int(m["employed"]), int(m["pop"])])
	chips["money"].text = Fa.digits("میانگین پول  $%.0f" % float(m["avg_money"]))
	chips["food"].text = Fa.digits("غذا  %.0f" % float(m["food_total"]))
	chips["treasury"].text = Fa.digits("خزانه  $%.0f" % float(m["treasury"]))
	var mood_col := UiTheme.GOOD if float(m["avg_hunger"]) > 45.0 else (UiTheme.WARN if float(m["avg_hunger"]) > 25.0 else UiTheme.BAD)
	chips["mood"].text = Fa.digits("سیری  %.0f" % float(m["avg_hunger"]))
	chips["mood"].add_theme_color_override("font_color", mood_col)
	var evs: Array = []
	for ev in world.active_events:
		var left := float(int(ev["end"]) - world.tick) / float(World.TICKS_PER_DAY)
		evs.append(Fa.digits("%s (%.1f %s)" % [Fa.event_label(str(ev["label"])), left, Fa.t("days_left")]))
	banner.text = Fa.t("active") + ": " + "، ".join(evs) if evs.size() > 0 else ""
	if chart_panel.visible:
		_update_chart()
	if city_panel.visible:
		fill_city_panel()
	_update_inspector(m)


func _update_chart() -> void:
	var food: Array = []
	var jobs: Array = []
	var money: Array = []
	var hunger: Array = []
	for s in world.hourly:
		food.append(float(s["food_total"]))
		jobs.append(float(s["employed"]))
		money.append(float(s["avg_money"]))
		hunger.append(float(s["avg_hunger"]))
	chart.set_series([
		{"name": Fa.t("series_food"), "color": UiTheme.GOOD, "values": food},
		{"name": Fa.t("series_employed"), "color": UiTheme.ACCENT, "values": jobs},
		{"name": Fa.t("series_money"), "color": UiTheme.WARN, "values": money},
		{"name": Fa.t("series_hunger"), "color": UiTheme.BAD, "values": hunger},
	])


func _clear_inspector() -> void:
	for ch in inspector_box.get_children():
		inspector_box.remove_child(ch)
		ch.queue_free()


func _need_row(name: String, value: float, color: Color) -> void:
	var h := HBoxContainer.new()
	var l := UiTheme.label(name, 12, UiTheme.MUTED)
	l.custom_minimum_size = Vector2(62, 0)
	h.add_child(l)
	var b := UiTheme.bar(color)
	b.value = value
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(b)
	var v := UiTheme.label(Fa.digits("%.0f" % value), 12, UiTheme.TEXT)
	v.custom_minimum_size = Vector2(28, 0)
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(v)
	inspector_box.add_child(h)


func _line(text: String, color: Color = UiTheme.TEXT, size: int = 12) -> void:
	var l := UiTheme.label(text, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(300, 0)
	inspector_box.add_child(l)


func _update_inspector(m: Dictionary) -> void:
	if inspector_panel != null:
		inspector_panel.visible = selected_citizen >= 0 or selected_building >= 0
	_clear_inspector()
	if selected_citizen >= 0 and world.citizens.has(selected_citizen):
		_show_citizen(world.citizens[selected_citizen])
	elif selected_building >= 0 and world.buildings.has(selected_building):
		_show_building(world.buildings[selected_building])
	else:
		_show_overview(m)
	# shrink the panel to its content (the ScrollContainer alone reports zero height)
	var sc := inspector_box.get_parent() as ScrollContainer
	sc.custom_minimum_size.y = minf(inspector_box.get_combined_minimum_size().y + 8.0, get_viewport().get_visible_rect().size.y - 230.0)
	inspector_panel.reset_size()


func _name_of(id: int) -> String:
	return Fa.person(world.citizens[id].name) if world.citizens.has(id) else "؟"


func _place_name(id: int) -> String:
	return Fa.place(world.buildings[id].name) if world.buildings.has(id) else "-"


func _show_citizen(c: Citizen) -> void:
	_line("%s%s" % [Fa.person(c.name), "" if c.alive else "  (%s)" % Fa.t("deceased")], Color.WHITE, 17)
	_line(Fa.digits("%s  ·  %d ساله  ·  %s" % [Fa.tag(c.tag), c.age, Fa.job(c.occupation)]), UiTheme.ACCENT)
	var act_text: String = Fa.t("idle")
	if not c.act.is_empty():
		var act_name: String = Fa.activity(str(c.act["type"]))
		var bid: int = int(c.act["building"])
		var place_txt: String = "" if bid < 0 else " (%s)" % _place_name(bid)
		act_text = "%s: %s%s" % [Fa.t("heading_to"), act_name, place_txt] if str(c.act["phase"]) == "travel" else "در حال %s%s" % [act_name, place_txt]
	_line("%s: %s" % [Fa.t("action"), act_text])
	_line("%s: %s" % [Fa.t("goal"), Fa.goal(str(c.goal.get("type", "relax")))], UiTheme.VIOLET)
	_need_row(Fa.t("hunger"), c.hunger, UiTheme.GOOD if c.hunger > 35.0 else UiTheme.BAD)
	_need_row(Fa.t("energy"), c.energy, UiTheme.ACCENT)
	_need_row(Fa.t("social"), c.social, UiTheme.VIOLET)
	_need_row(Fa.t("health"), c.health, UiTheme.GOOD if c.health > 50.0 else UiTheme.BAD)
	_line(Fa.digits("پول $%.1f   غذا %d واحد   اجارهٔ عقب‌افتاده %.0f" % [c.money, c.edible(), c.arrears]))
	_line(Fa.t("personality"), UiTheme.MUTED, 11)
	for k in Citizen.TRAITS:
		_need_row(Fa.trait_name(str(k)), c.t(k) * 100.0, UiTheme.WARN)
	_line(Fa.t("relationships"), UiTheme.MUTED, 11)
	var ids: Array = c.rel.keys()
	ids.sort_custom(func(a, b): return absf(float(c.rel[a]["fr"])) + float(c.rel[a]["cf"]) > absf(float(c.rel[b]["fr"])) + float(c.rel[b]["cf"]))
	var shown := 0
	for oid in ids:
		var r: Dictionary = c.rel[oid]
		if float(r["fam"]) < 5.0:
			continue
		var fl: Dictionary = world.pair_flags.get(Social.pair_key(c.id, int(oid)), {})
		var word := "friend" if float(r["fr"]) >= 40.0 else ("rival" if float(r["cf"]) >= 40.0 else ("acquaintance" if float(r["fr"]) >= 10.0 else "stranger"))
		var wcol := UiTheme.GOOD if word == "friend" else (UiTheme.BAD if word == "rival" else UiTheme.TEXT)
		if bool(fl.get("love", false)):
			word = "partner"
			wcol = Color("#ff9dc4")
		elif bool(fl.get("feud", false)) or bool(fl.get("rivals", false)):
			word = "enemy"
			wcol = UiTheme.BAD
		_line(Fa.digits("%s - %s (دوستی %.0f، اعتماد %.0f، تعارض %.0f)" % [_name_of(int(oid)), Fa.relation(word), float(r["fr"]), float(r["tr"]), float(r["cf"])]), wcol)
		shown += 1
		if shown >= 5:
			break
	if shown == 0:
		_line(Fa.t("none_yet"), UiTheme.MUTED)
	_line(Fa.t("memories"), UiTheme.MUTED, 11)
	var mems: Array = c.memories.duplicate()
	mems.sort_custom(func(a, b): return int(a["t"]) > int(b["t"]))
	for i in mini(5, mems.size()):
		var m: Dictionary = mems[i]
		var who := "" if int(m["who"]) < 0 else " با " + _name_of(int(m["who"]))
		var at := "" if int(m["place"]) < 0 else " در " + _place_name(int(m["place"]))
		_line("%s%s%s" % [Fa.memory(str(m["k"])), who, at], UiTheme.GOOD if float(m["v"]) > 0.0 else UiTheme.BAD, 11)


func _show_building(b: Building) -> void:
	_line(Fa.place(b.name), Color.WHITE, 17)
	_line(Fa.building_type(b.type), UiTheme.ACCENT)
	if b.job_cap > 0:
		var open_state: String = Fa.t("shift_open") if b.present_workers > 0 else (Fa.t("shift_closed") if not b.in_shift(world.minute_of_day()) else Fa.t("shift_empty"))
		_line(Fa.digits("وضعیت: %s   شیفت %02d:00 تا %02d:00" % [open_state, b.shift_start / 60, b.shift_end / 60]))
		_line(Fa.digits("صندوق $%.0f   دستمزد %.2f در ساعت   فروش امروز $%.0f" % [b.cash, b.wage_rate, b.revenue_today]))
		_line(Fa.digits("شغل‌ها %d/%d (%s)" % [b.employees.size(), b.job_cap, Fa.job(b.job_title)]))
		for eid in b.employees:
			_line("  - %s" % _name_of(int(eid)), UiTheme.TEXT, 12)
	for k in b.stock:
		_line(Fa.digits("%s: %.0f" % [Fa.item(str(k)), b.stock_of(k)]))
	if b.type == "market" or b.type == "farm":
		_line(Fa.digits("قیمت: $%.2f" % Economy.unit_price(world, b)), UiTheme.WARN)
	if b.type == "cafe":
		_line(Fa.digits("قیمت غذا: $%.2f" % Economy.meal_price(world)), UiTheme.WARN)
	if b.type == "house":
		_line("ساکنان:")
		for rid in b.residents:
			_line("  - %s" % _name_of(int(rid)))
	if b.type == "townhall":
		_line(Fa.t("town_hall_note"), UiTheme.MUTED)


func _show_overview(m: Dictionary) -> void:
	_line(Fa.t("city_overview"), UiTheme.ACCENT, 14)
	_line(Fa.digits("بذر %d   ·   جمعیت %d   ·   شاغل %d" % [world.seed_value, int(m["pop"]), int(m["employed"])]), UiTheme.MUTED, 11)
	_line(Fa.digits("جمعیت %d   شاغل %d   بیکار %d" % [int(m["pop"]), int(m["employed"]), int(m["unemployed"])]))
	_line(Fa.digits("پول: میانگین %.0f  میانه %.0f  کمینه %.0f  ضریب جینی %.2f" % [float(m["avg_money"]), float(m["median_money"]), float(m["min_money"]), float(m["gini"])]))
	_line(Fa.digits("غذا: بازار %.0f  مزرعه %.0f  کافه %.0f  خانه‌ها %.0f" % [float(m["food_market"]), float(m["food_farm"]), float(m["food_cafe"]), float(m["food_homes"])]))
	_line(Fa.digits("قیمت بازار $%.2f   میانگین دستمزد %.2f در ساعت" % [float(m["market_price"]), float(m["avg_wage"])]))
	_line(Fa.digits("دوستی‌ها %d   رقابت‌ها %d   گرسنه‌ها %d   مرگ‌ها %d" % [int(m["friendships"]), int(m["rivalries"]), int(m["starving"]), int(m["deaths_total"])]))
	_line(Fa.t("employment"), UiTheme.MUTED, 11)
	for b in world.building_list:
		if b.job_cap > 0:
			_line(Fa.digits("%s: %d/%d  دستمزد %.2f" % [Fa.job(b.job_title), b.employees.size(), b.job_cap, b.wage_rate]))
	_line(Fa.t("help"), UiTheme.MUTED, 11)


# ------------------------------------------------------------------ event feed
func _on_event(e: Dictionary) -> void:
	var sev := str(e.get("severity", "info"))
	var ty := str(e["type"])
	if ty == "day_summary":
		_show_day_card(e)
	elif sev != "info" or ty == "social_event":
		_day_highlights.append({"score": 3 if sev == "critical" else 2, "text": describe(e)})
		if _day_highlights.size() > 24:
			_day_highlights.pop_front()
	var col := "#c9d4e0"
	if ty == "social_event":
		col = "#7dd3fc"
	elif ty == "economic_event" or ty == "financial_event":
		col = "#c4b5fd"
	elif ty == "resource_shortage":
		col = "#fbbf24"
	if sev == "warn":
		col = "#fbbf24"
	elif sev == "critical":
		col = "#f87171"
	if ty == "day_summary":
		col = "#5b6b7f"
	var line := "[color=#6b7a8c]%s[/color] [color=%s]%s[/color]" % [Fa.digits("روز %d  %s" % [int(e["day"]), str(e["time"])]), col, describe(e)]
	feed_lines.append(line)
	if feed_lines.size() > 80:
		feed_lines = feed_lines.slice(feed_lines.size() - 60)
	feed.text = "\n".join(feed_lines)
	if sev == "critical" or ty == "world_event":
		toast(describe(e), UiTheme.BAD if sev == "critical" else UiTheme.WARN)


## The HUD has no news feed although the sim spreads rumours; show the last few, and say plainly
## when a rumour named the wrong person (spread_news fakes 15% of them on purpose).
func show_news(items: Array) -> void:
	_news_snapshot = items.duplicate(true)
	_news_lines.clear()
	for n in items:
		var badge := "[color=#f87171]؟[/color] " if bool(n.get("wrong", false)) else ""
		_news_lines.append("%s[color=#8ea3b8]%s[/color]" % [badge, Fa.news_line(str(n.get("subject", "")), str(n.get("kind", "")), false)])
	news.text = "\n".join(_news_lines)


static func describe(e: Dictionary) -> String:
	return Fa.describe(e)
