## Application shell: top bar, global collapsible pixel trading floor banner,
## navigation sidebar, feature screens, start overlay, dialogue overlay and toast.
## Screens are rebuilt on locale/theme changes and only mutate state via Game.
class_name SmaMain
extends Control

const NAV_ITEMS := [
	["dashboard", "nav.dashboard"],
	["market", "nav.market"],
	["watchlist", "nav.watchlist"],
	["screener", "nav.screener"],
	["etf", "nav.etf"],
	["trade", "nav.trade"],
	["options", "nav.options"],
	["futures", "nav.futures"],
	["multiasset", "nav.multiasset"],
	["news", "nav.news"],
	["earnings", "nav.earnings"],
	["macro", "nav.macro"],
	["portfolio", "nav.portfolio"],
	["academy", "nav.academy"],
	["challenges", "nav.challenges"],
	["flash_trainer", "nav.flashTrainer"],
	["career", "nav.career"],
	["fund", "nav.fund"],
	["quant", "nav.quant"],
	["tax", "nav.tax"],
	["history", "nav.history"],
	["replay", "nav.replay"],
	["statements", "statements.title"],
	["glossary", "nav.glossary"],
	["sandbox", "nav.sandbox"],
	["settings", "nav.settings"],
	["story", "nav.story"],
]
const CORE_NAV := ["dashboard", "market", "trade", "portfolio", "story", "fund", "quant", "career"]
const NAV_GROUPS := [
	{"id": "desk", "titleKey": "", "items": CORE_NAV},
	{"id": "research", "titleKey": "nav.group.research", "items": [
		"watchlist", "screener", "earnings", "statements", "macro", "etf", "options",
		"futures", "multiasset", "news",
	]},
	{"id": "archive", "titleKey": "nav.group.archive", "items": [
		"academy", "challenges", "flash_trainer", "history", "replay", "tax",
		"sandbox", "glossary", "settings",
	]},
]
const NAV_TOGGLE_ID := 1000
const COMPACT_WIDTH := 1360.0
const MOBILE_WIDTH := 960.0
const COMPACT_HEIGHT := 740.0
const PIXEL_OFFICE_COMPACT_SCREENS := ["trade", "market", "portfolio", "earnings",
	"fund", "options", "futures", "quant", "screener", "statements"]
const PIXEL_OFFICE_MODES := ["auto", "expanded", "hidden"]
const TOAST_QUEUE_LIMIT := 5
const TOAST_HISTORY_LIMIT := 20

var _screens: Dictionary = {}
var _nav_buttons: Dictionary = {}
var _group_open := {"desk": true, "research": false, "archive": false}
var _group_boxes: Dictionary = {}
var _group_headers: Dictionary = {}
var _screen_group: Dictionary = {}
var _current_screen := "market"
var _career_preset := "standard"
var _daily_invite_shown := false
var _screen_host: Control
var _office_banner: SmaPixelOfficeBanner
var _office_toggle: MenuButton
var _topbar: Control
var _sidebar: Control
var _nav_menu: MenuButton
var _nav_mode_button: Button
var _nav_menu_entries: Array[int] = []
var _nav_submenus: Dictionary = {}
var _speed_box: HBoxContainer
var _speed_picker: OptionButton
var _dialogue: SmaDialoguePanel
var _ceremonies: Array[Dictionary] = []
var _ceremony: SmaMilestoneCeremonyDialog
var _start_overlay: Control
var _start_overlay_mobile := false
var _start_card: PanelContainer
var _ff_overlay: Control
var _ff_bar: ProgressBar
var _ff_percent: Label
var _ff_card: PanelContainer
var _toast_panel: PanelContainer
var _headline_banner: SmaHeadlineBanner
var _toast_label: Label
var _toast_queue: Array[String] = []
var _recent_toasts: Array[String] = []
var _toast_overflow := 0
var _active_toast := ""
var _toast_elapsed := 0.0
var _toast_history: AcceptDialog
var _pixel_fx: SmaPixelFx
var _last_peak_order := ""
var _last_xp := -1
var _help_dialog: AcceptDialog

var _cash_label: Label
var _equity_label: Label
var _pnl_label: Label
var _day_label: Label
var _clock_dot: Label
var _clock_label: Label
var _story_badge: Label
var _pause_button: Button
var _minute_button: Button
var _day_button: Button
var _jump_button: Button
var _topbar_divider: Control
var _brand_label: Label
var _wallet_caption: Label
var _speed_buttons: Dictionary = {}
var _step_buttons: Array[Button] = []
var _start_continue: Button
var _font_quick_btn: Button
var _palette_btn: Button
var _top_metrics: Dictionary = {}
var _top_metric_pills: Dictionary = {}
var _top_metric_icons: Array[TextureRect] = []
var _metric_style: StyleBox
var _compact_metric_style: StyleBox
var _brand_version: Label
var _save_button: Button
var _notifications_button: Button
var _topbar_groups: Array[Control] = []
var _topbar_mobile_hidden: Array[Control] = []
var _native_trade_scale := false
var _previous_scale_mode: Window.ContentScaleMode
var _previous_scale_size: Vector2i
var _previous_web_scale_factor := 1.0


class SmaCrtScanlines extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		z_index = 90
	func _draw() -> void:
		var line_col := Color(0.0, 0.0, 0.0, 0.045 if SmaUiTheme.mode == "light" else 0.075)
		var y := 0.0
		while y < size.y:
			draw_rect(Rect2(0.0, y, size.x, 1.0), line_col)
			y += 3.0


class SmaPixelWorkspaceBg extends Control:
	const PX := 4
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		if size.x <= 4.0 or size.y <= 4.0:
			return
		var mode := SmaUiTheme.mode
		if mode == "light":
			# Kairosoft Warm Cream Tatami / Parchment Pixel Weave (Style B)
			draw_rect(Rect2(Vector2.ZERO, size), Color("#e8d3ab"))
			var dot := Color("#dcc090")
			var y := 0.0
			var row_idx := 0
			while y < size.y:
				var x := 0.0 if (row_idx % 2 == 0) else 8.0
				while x < size.x:
					draw_rect(Rect2(x, y, 4.0, 2.0), dot)
					x += 16.0
				y += 8.0
				row_idx += 1
			return
		if mode == "dark":
			# PC-98 Midnight Cyber-Indigo Pixel Matrix (Style A)
			draw_rect(Rect2(Vector2.ZERO, size), Color("#080d1a"))
			var grid_dot := Color("#152442")
			var y := 0.0
			while y < size.y:
				var x := 0.0
				while x < size.x:
					draw_rect(Rect2(x, y, 2.0, 2.0), grid_dot)
					x += 20.0
				y += 20.0
			return
		# Default "pixel" (Style A+B Hybrid): Warm 16-bit Oak-Wood Trader Desk Planks!
		var base := Color("#54331d")
		var hi := Color("#6b4227")
		var grain := Color("#5e3a22")
		var seam_sh := Color("#361f10")
		var ink := Color("#1c0f08")
		draw_rect(Rect2(Vector2.ZERO, size), base)
		var plank_h := 28.0
		var py := 0.0
		var row := 0
		while py < size.y:
			draw_rect(Rect2(0.0, py, size.x, 4.0), hi)
			draw_rect(Rect2(0.0, py + 12.0, size.x, 2.0), grain)
			draw_rect(Rect2(0.0, py + plank_h - 6.0, size.x, 4.0), seam_sh)
			draw_rect(Rect2(0.0, py + plank_h - 2.0, size.x, 2.0), ink)
			var offset := float((row * 76) % 164)
			var jx := offset + 48.0
			while jx < size.x:
				draw_rect(Rect2(jx, py, 2.0, plank_h - 2.0), ink)
				draw_rect(Rect2(jx + 2.0, py + 4.0, 2.0, plank_h - 10.0), hi)
				jx += 164.0
			py += plank_h
			row += 1


class SmaPixelStartBackdrop extends Control:
	var clock := 0.0
	var frame := 0
	func _process(delta: float) -> void:
		if not is_visible_in_tree() or Game.settings.reducedMotion: return
		clock += delta
		if int(clock*5) != frame:
			frame = int(clock*5)
			queue_redraw()

	const PX := 4
	const BAYER := [
		[0, 8, 2, 10],
		[12, 4, 14, 6],
		[3, 11, 1, 9],
		[15, 7, 13, 5],
	]
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var gw := int(ceil(size.x / float(PX)))
		var gh := int(ceil(size.y / float(PX)))
		if gw <= 4 or gh <= 4:
			return
		var bands := [
			Color("#050814"),
			Color("#0c1631"),
			Color("#1b2654"),
			Color("#36265e"),
			Color("#6e3562"),
			Color("#b85d48"),
		]
		var nb := bands.size() - 1
		for gy in gh:
			var t := float(gy) / float(maxi(1, gh - 1)) * float(nb)
			var bi := mini(nb - 1, int(floor(t)))
			var frac := t - float(bi)
			var ca: Color = bands[bi]
			var cb: Color = bands[bi + 1]
			var brow: Array = BAYER[gy % 4]
			var thresh := int(frac * 16.0)
			var run_col := cb if int(brow[0]) < thresh else ca
			var run_start := 0
			for gx in gw:
				var c := cb if int(brow[gx % 4]) < thresh else ca
				if c != run_col:
					draw_rect(Rect2(run_start * PX, gy * PX, (gx - run_start) * PX, PX), run_col)
					run_col = c
					run_start = gx
			draw_rect(Rect2(run_start * PX, gy * PX, (gw - run_start) * PX, PX), run_col)

		# Pixel stars in upper sky
		for si in 42:
			var sx := ((si * 73 + 19) % maxi(10, gw - 4)) + 2
			var sy := ((si * 37 + 7) % maxi(6, int(gh * 0.48))) + 2
			var scol := Color("#fef08a") if (si % 5 == 0) else Color("#93c5fd")
			draw_rect(Rect2(sx * PX, sy * PX, PX, PX), scol)

		# Panoramic 16-bit financial district skyline silhouettes
		var back_x := 0
		var bi_idx := 0
		while back_x < gw:
			var bw := 10 + (bi_idx * 7) % 12
			var bh := int(gh * 0.22) + (bi_idx * 13) % maxi(8, int(gh * 0.24))
			draw_rect(Rect2(back_x * PX, (gh - bh) * PX, bw * PX, bh * PX), Color("#111730"))
			back_x += bw + 1
			bi_idx += 1

		var fx := 2
		var fi := 0
		while fx < gw:
			var fw := 12 + (fi * 9) % 14
			var fh := int(gh * 0.16) + (fi * 17 + 5) % maxi(10, int(gh * 0.28))
			var fy := gh - fh
			draw_rect(Rect2(fx * PX, fy * PX, fw * PX, fh * PX), Color("#080d1d"))
			draw_rect(Rect2(fx * PX, fy * PX, 2 * PX, fh * PX), Color("#1e2d4d"))
			if fi % 2 == 0 and fy > 6:
				draw_rect(Rect2((fx + int(fw / 2)) * PX, (fy - 5) * PX, PX, 5 * PX), Color("#38bdf8"))
			for wy in range(fy + 3, gh - 3, 4):
				for wx in range(fx + 3, fx + fw - 2, 3):
					if ((wx * 3 + wy + fi) % 4) == 0:
						var lit := Color("#fbbf24") if ((wx + fi) % 3 != 0) else Color("#5eead4")
						lit.a = 0.72 + 0.28*sin(clock*1.3+wx+wy)
						draw_rect(Rect2(wx * PX, wy * PX, PX, 2 * PX), lit)
			fx += fw + 4
			fi += 1
		# Subtle vignette overlay so center Start Card pops cleanly
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.04, 0.09, 0.29))
		for x in range(0,gw+8,8):
			var pos := (x-frame%8)*PX
			var index := (x+frame/8*8)/8
			var tint := Color("#55cfb9") if index%3 else Color("#fa9068")
			draw_rect(Rect2(pos,size.y-16,4+(index*5)%18,4),tint)


func _ready() -> void:
	add_to_group("main")
	Game.state_changed.connect(_on_state_changed)
	Game.tick.connect(_on_tick)
	Game.story_changed.connect(_on_story_changed)
	Game.film_changed.connect(func(_id:String):
		if _dialogue != null:
			_dialogue.refresh()
		_sync_music_mood())
	Game.toast_requested.connect(show_toast)
	Game.headline_requested.connect(show_headline)
	Game.sound_requested.connect(_play_sound)
	Game.institutional_honor.connect(func(key: String):
		if Game.is_fast_forwarding() or Game.settings.get("reducedMotion",false) or DisplayServer.get_name()=="headless": return
		_play_sound("award_fanfare")
		if _pixel_fx: _pixel_fx.spawn_honor(I18n.t(key))
		if _office_banner: _office_banner._honor_left = 1.4)
	Game.game_started.connect(_on_game_started)
	Game.game_loaded.connect(_on_game_loaded)
	Game.fast_forward_started.connect(_on_fast_forward_started)
	Game.fast_forward_progress.connect(_on_fast_forward_progress)
	Game.fast_forward_finished.connect(_on_fast_forward_finished)
	Game.academy_changed.connect(_on_academy_changed)
	I18n.locale_changed.connect(_on_locale_changed)
	Game.layout_changed.connect(_on_layout_changed)
	Game.theme_changed.connect(_on_theme_changed)
	Game.trade_filled.connect(_on_stock_fill)
	Game.trade_book_requested.connect(func(ticker: String):
		open_ticker(ticker)
		if _screens.get("trade") != null:
			_screens.trade._switch_book(Game.active_trade_book)
		_layout_active_toast())
	Game.institutional_trade_filled.connect(func(fill: Dictionary):
		if _pixel_fx != null and not Game.is_fast_forwarding():
			_pixel_fx.spawn_trade_fill(fill))
	Game.order_rejected.connect(func(_error): _play_sound("reject"))
	Game.day_closed.connect(func(_day):
		if Game.is_jumping_to_event():
			return
		_refresh_nav()
		if Game.pending_close_recap_dialog():
			_open_automatic_report.call_deferred(_day))
	Game.quant_bot_filled.connect(func(event: Dictionary):
		if _pixel_fx != null and is_instance_valid(_office_banner) and _office_banner.visible:
			_pixel_fx.spawn_burst(_office_banner.global_position + _office_banner.size * Vector2(0.74,0.55),
				SmaUiTheme.GOLD if event.get("pnl",0) > 0 else SmaUiTheme.ACCENT, 10))
	Game.achievement_unlocked.connect(func(ids: Array):
		_play_sound("achievement")
		if _pixel_fx != null and not ids.is_empty():
			_pixel_fx.spawn_honor(I18n.t("achievement.%s.title" % String(ids[0]))))
	Game.margin_call_triggered.connect(func():
		_play_sound("margin_call")
		if _pixel_fx != null:
			_pixel_fx.spawn_risk_pulse())
	Game.close_feedback.connect(func(n: int, realized: float, who: String):
		if _office_banner: _office_banner.show_close_coach(who)
		if _pixel_fx: _pixel_fx.spawn_streak(n,realized)
		if not n or Game.settings.reducedMotion: show_toast(I18n.t("streak."+who)))
	Game.gap_advanced.connect(_gap_feedback)
	Game.fund_launched.connect(func(data): _queue_ceremony("fund_launch",data))
	Game.season_award_earned.connect(func(data): _queue_ceremony("season_award",data))
	Game.career_promoted.connect(func(rank: int):
		_queue_ceremony("promotion", {"rank":rank})
		_play_sound("promotion")
		if _pixel_fx != null:
			var rdef: Dictionary = SmaCareer.rank_def(rank)
			_pixel_fx.spawn_honor(I18n.t("career.rankWithTitle", {
				"rank": rank, "title": I18n.t(String(rdef["titleKey"])),
			})))
	Game.challenge_finished.connect(func(status, _id):
		_play_sound("achievement" if status == "completed" else "reject"))
	Game.price_alert_triggered.connect(func(_count): _play_sound("alert"))
	Game.game_started.connect(func(): _play_sound("story"))
	Game.game_loaded.connect(func(): _play_sound("story"))
	resized.connect(_sync_compact_layout)
	get_window().size_changed.connect(_sync_compact_layout)
	_build_ui()
	if not Game.started:
		_show_start_overlay()
	else:
		_offer_shared_daily.call_deferred()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		Game.save_before_exit()


# ---------------------------------------------------------------------------
# Layout
# ---------------------------------------------------------------------------

func _build_ui() -> void:
	if DisplayServer.get_name() != "headless" and not OS.has_feature("web"):
		DisplayServer.window_set_title(I18n.t("app.title"))
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if SmaUiTheme.is_pixel() \
		else CanvasItem.TEXTURE_FILTER_LINEAR
	theme = SmaUiTheme.build()
	_start_overlay = null
	_ff_overlay = null
	_ff_bar = null
	_ff_percent = null
	_ff_card = null
	_dialogue = null
	_office_banner = null
	_office_toggle = null
	_toast_panel = null
	_toast_label = null
	_toast_history = null
	_pixel_fx = null
	_help_dialog = null
	_minute_button = null
	_day_button = null
	_jump_button = null
	_topbar_divider = null
	_brand_label = null
	_wallet_caption = null
	_nav_buttons.clear()
	_nav_menu_entries.clear()
	_nav_submenus.clear()
	_group_boxes.clear()
	_group_headers.clear()
	_screen_group.clear()
	_speed_buttons.clear()
	_step_buttons.clear()
	_top_metrics.clear()
	_top_metric_pills.clear()
	_top_metric_icons.clear()
	_topbar_groups.clear()
	_topbar_mobile_hidden.clear()
	SmaKit.clear_children(self)
	var background := SmaPixelWorkspaceBg.new()
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)

	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 0)
	add_child(root)
	_topbar = _build_topbar()
	root.add_child(_topbar)

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 0)
	root.add_child(body)
	_sidebar = _build_sidebar()
	body.add_child(_sidebar)

	var right_col := VBoxContainer.new()
	right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_col.add_theme_constant_override("separation", 0)
	body.add_child(right_col)

	if SmaUiTheme.is_pixel():
		_office_banner = SmaPixelOfficeBanner.new()
		_office_banner.setup(Game)
		_office_banner.hotspot_clicked.connect(_on_office_hotspot)
		_office_banner.expand_requested.connect(_set_office_mode.bind("expanded"))
		right_col.add_child(_office_banner)

	var content_margin := MarginContainer.new()
	content_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for side in ["left", "right"]:
		content_margin.add_theme_constant_override("margin_%s" % side, 14)
	for side in ["top", "bottom"]:
		content_margin.add_theme_constant_override("margin_%s" % side, 12)
	right_col.add_child(content_margin)
	_screen_host = Control.new()
	_screen_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_screen_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content_margin.add_child(_screen_host)

	_build_screens()
	_dialogue = SmaDialoguePanel.new()
	var cinema := SmaCutscenePlayer.new()
	cinema.name = "CutscenePlayer"
	add_child(cinema)
	cinema.finished.connect(func(_id, skipped): Game.dismiss_cutscene(skipped))
	_dialogue.setup(Game)
	add_child(_dialogue)
	_build_fast_forward_overlay()
	_build_toast()
	_headline_banner = SmaHeadlineBanner.new()
	_headline_banner.navigate_requested.connect(navigate)
	add_child(_headline_banner)
	_pixel_fx = SmaPixelFx.new()
	_pixel_fx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_pixel_fx)
	if SmaUiTheme.is_pixel() and not bool(Game.settings.get("reducedMotion", false)):
		var crt := SmaCrtScanlines.new()
		crt.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(crt)
	_sync_compact_layout()
	_update_topbar()
	_refresh_nav()
	_sync_music_mood()


func _build_topbar() -> Control:
	var bar := PanelContainer.new()
	var light_mode := SmaUiTheme.mode == "light"
	var style := StyleBoxFlat.new()
	style.anti_aliasing = false
	style.bg_color = Color("#f3dfc0") if light_mode else Color("#0b1324")
	style.border_color = Color("#1c0f08")
	style.border_width_bottom = 3
	style.set_content_margin_all(0)
	bar.add_theme_stylebox_override("panel", style)

	var margin := MarginContainer.new()
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_%s" % side, 8)
	for side in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_%s" % side, 5)
	bar.add_child(margin)
	var toolbar := SmaKit.flow(4)
	toolbar.name = "TopbarFlow"
	margin.add_child(toolbar)
	var row := SmaKit.flow(4)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	toolbar.add_child(row)
	_topbar_groups.append(row)

	_nav_menu = MenuButton.new()
	_nav_menu.text = I18n.t("nav.menu")
	_nav_menu.focus_mode = Control.FOCUS_ALL
	var popup := _nav_menu.get_popup()
	popup.id_pressed.connect(_select_nav_item)
	for section in NAV_GROUPS:
		var gid := String(section["id"])
		if gid == "desk":
			continue
		var submenu := PopupMenu.new()
		submenu.name = gid
		submenu.id_pressed.connect(_select_nav_item)
		popup.add_child(submenu)
		_nav_submenus[gid] = submenu
	row.add_child(_nav_menu)

	if SmaUiTheme.is_pixel():
		var logo := SmaKit.icon_rect("logo", Vector2(22, 22))
		logo.mouse_filter = Control.MOUSE_FILTER_PASS
		logo.tooltip_text = I18n.t("app.title")
		logo.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(logo)
		_topbar_mobile_hidden.append(logo)

	var brand := VBoxContainer.new()
	brand.add_theme_constant_override("separation", 0)
	_brand_label = SmaKit.label(
		I18n.t("app.title"),
		16, SmaUiTheme.GOLD if SmaUiTheme.is_pixel() else SmaUiTheme.ACCENT)
	brand.add_child(_brand_label)
	var version := String(ProjectSettings.get_setting("application/config/version", ""))
	_brand_version = SmaKit.caption(version)
	brand.add_child(_brand_version)
	row.add_child(brand)
	_topbar_mobile_hidden.append(brand)
	_topbar_divider = _vertical_divider()
	row.add_child(_topbar_divider)
	_topbar_mobile_hidden.append(_topbar_divider)

	var clock_pill := PanelContainer.new()
	clock_pill.add_theme_stylebox_override("panel", SmaUiTheme.readout_style(6, 3))
	var clock_row := SmaKit.hbox(4)
	clock_pill.add_child(clock_row)
	if SmaUiTheme.is_pixel():
		var cal_icon := SmaKit.icon_rect("calendar", Vector2(16, 16))
		cal_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		clock_row.add_child(cal_icon)
	var clock_box := VBoxContainer.new()
	clock_box.add_theme_constant_override("separation", 0)
	_day_label = SmaKit.label("—", 10, SmaUiTheme.MUTED)
	var time_row := SmaKit.hbox(3)
	_clock_dot = SmaKit.label("●", 10, SmaUiTheme.POSITIVE)
	_clock_label = SmaKit.label("09:30:00", 13, SmaUiTheme.ACCENT if SmaUiTheme.is_pixel() else SmaUiTheme.TEXT)
	time_row.add_child(_clock_dot)
	time_row.add_child(_clock_label)
	clock_box.add_child(_day_label)
	clock_box.add_child(time_row)
	clock_row.add_child(clock_box)
	row.add_child(clock_pill)

	_metric_style = SmaUiTheme.readout_style(5, 3)
	_compact_metric_style = SmaUiTheme.readout_style(4, 2)
	for spec in [
		["cash", "header.cash", "cash", Vector2(18, 14)],
		["equity", "header.equity", "equity", Vector2(16, 16)],
		["wallet", "wallet.title", "fund", Vector2(16, 16)],
		["pnl", "header.day_pnl", "pnl", Vector2(14, 14)],
	]:
		var metric_pill := PanelContainer.new()
		metric_pill.add_theme_stylebox_override("panel", _metric_style)
		var m_row := SmaKit.hbox(3)
		metric_pill.add_child(m_row)
		if SmaUiTheme.is_pixel():
			var m_icon := SmaKit.icon_rect(String(spec[2]), spec[3])
			m_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			m_row.add_child(m_icon)
			_top_metric_icons.append(m_icon)
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 0)
		var cap := SmaKit.caption(I18n.t(String(spec[1])))
		if String(spec[0]) == "wallet":
			_wallet_caption = cap
		box.add_child(cap)
		var val_col := SmaUiTheme.POSITIVE if (SmaUiTheme.is_pixel() and String(spec[0]) == "cash") else SmaUiTheme.TEXT
		var value := SmaKit.label("—", 13, val_col)
		box.add_child(value)
		_top_metrics[String(spec[0])] = value
		_top_metric_pills[String(spec[0])] = metric_pill
		m_row.add_child(box)
		row.add_child(metric_pill)
	_cash_label = _top_metrics["cash"]
	_equity_label = _top_metrics["equity"]
	_pnl_label = _top_metrics["pnl"]

	var actions := SmaKit.flow(3)
	toolbar.add_child(actions)
	_topbar_groups.append(actions)
	_speed_box = HBoxContainer.new()
	_speed_box.add_theme_constant_override("separation", 3)
	var group := ButtonGroup.new()
	for value in Game.SPEEDS:
		var button := SmaKit.toggle("%d×" % value, group)
		button.custom_minimum_size.x = 36
		SmaKit.set_small_font(button, 11)
		button.pressed.connect(_on_speed.bind(int(value)))
		_speed_buttons[int(value)] = button
		_speed_box.add_child(button)
	actions.add_child(_speed_box)

	_speed_picker = OptionButton.new()
	SmaKit.set_small_font(_speed_picker, 11)
	for value in Game.SPEEDS:
		_speed_picker.add_item("%d×" % value)
	_speed_picker.item_selected.connect(func(index): _on_speed(int(Game.SPEEDS[index])))
	actions.add_child(_speed_picker)

	_pause_button = SmaKit.arcade_button(I18n.t("header.pause"), "amber", _toggle_pause, 11)
	SmaUiTheme.apply_arcade_button(_pause_button, "amber", 6)
	_pause_button.custom_minimum_size.x = 54
	actions.add_child(_pause_button)

	_minute_button = SmaKit.button(I18n.t("header.step_minute"), _step_minute)
	_minute_button.tooltip_text = I18n.t("header.step_minute")
	SmaKit.set_small_font(_minute_button, 11)
	_step_buttons.append(_minute_button)
	actions.add_child(_minute_button)

	_day_button = SmaKit.button(I18n.t("header.step_day"), _step_day)
	_day_button.tooltip_text = I18n.t("header.step_day")
	SmaKit.set_small_font(_day_button, 11)
	_step_buttons.append(_day_button)
	actions.add_child(_day_button)
	_jump_button = SmaKit.button(I18n.t("jump.button"), func(): Game.jump_to_next_event())
	_jump_button.name = "JumpToEvent"
	_jump_button.tooltip_text = I18n.t("jump.button")
	SmaKit.set_small_font(_jump_button, 11)
	_step_buttons.append(_jump_button)
	actions.add_child(_jump_button)

	if SmaUiTheme.is_pixel():
		_office_toggle = MenuButton.new()
		_office_toggle.name = "PixelOfficeMode"
		_office_toggle.flat = false
		_office_toggle.icon = SmaPixelArt.icon("office")
		SmaKit.set_small_font(_office_toggle, 11)
		var modes := _office_toggle.get_popup()
		for id in PIXEL_OFFICE_MODES.size():
			modes.add_radio_check_item(I18n.t("pixelOffice.mode." + PIXEL_OFFICE_MODES[id]), id)
		modes.id_pressed.connect(func(id: int): _set_office_mode(PIXEL_OFFICE_MODES[id]))
		actions.add_child(_office_toggle)

	_save_button = SmaKit.button(I18n.t("header.save"), func(): Game.save_game(true))
	_save_button.tooltip_text = I18n.t("header.save")
	SmaKit.set_small_font(_save_button, 11)
	actions.add_child(_save_button)

	_notifications_button = SmaKit.button(I18n.t("toast.historyButton"), _open_toast_history)
	_notifications_button.name = "ToastHistoryButton"
	_notifications_button.tooltip_text = I18n.t("toast.historyTitle")
	SmaKit.set_small_font(_notifications_button, 11)
	actions.add_child(_notifications_button)

	_palette_btn = SmaKit.button("⌘K" if OS.get_name() == "macOS" else "Ctrl+K", open_command_palette)
	_palette_btn.tooltip_text = I18n.t("palette.title")
	SmaKit.set_small_font(_palette_btn, 11)
	actions.add_child(_palette_btn)
	_topbar_mobile_hidden.append(_palette_btn)

	_font_quick_btn = SmaKit.button("A+", _cycle_font_scale)
	_font_quick_btn.tooltip_text = I18n.t("settings.fontScaleTitle")
	SmaKit.set_small_font(_font_quick_btn, 11)
	actions.add_child(_font_quick_btn)

	var language := SmaKit.button("中/EN", _toggle_language)
	SmaKit.set_small_font(language, 11)
	actions.add_child(language)
	return bar


func _cycle_font_scale() -> void:
	var presets := SmaUiTheme.FONT_PRESETS
	var cur := maxi(0, presets.find(SmaUiTheme.font_preset))
	var next_preset: String = String(presets[(cur + 1) % presets.size()])
	Game.set_font_scale(next_preset)
	show_toast("★ %s · %s" % [I18n.t("settings.fontScaleTitle"), I18n.t("settings.fontScale.%s" % next_preset)])


func _layout_viewport() -> Vector2i:
	var window := get_window()
	var viewport := SmaWebIo.viewport_css_size(window.size)
	if DisplayServer.get_name() == "headless" and viewport == Vector2i(64, 64):
		return window.content_scale_size
	return viewport


func _set_office_mode(mode: String) -> void:
	Game.set_pixel_office_mode(mode)
	_sync_compact_layout()


func _sync_compact_layout() -> void:
	if _sidebar == null or not is_inside_tree():
		return
	var window := get_window()
	var display := _layout_viewport()
	var mobile := float(display.x) < MOBILE_WIDTH if display.x > 1 else size.x < MOBILE_WIDTH
	var needs_native_scale := mobile
	if needs_native_scale and not _native_trade_scale:
		_previous_scale_mode = window.content_scale_mode
		_previous_scale_size = window.content_scale_size
		_native_trade_scale = true
		if SmaWebIo.is_web():
			_previous_web_scale_factor = window.content_scale_factor
		else:
			window.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	elif not needs_native_scale and _native_trade_scale:
		_native_trade_scale = false
		window.content_scale_mode = _previous_scale_mode
		window.content_scale_size = _previous_scale_size
		if SmaWebIo.is_web():
			window.content_scale_factor = _previous_web_scale_factor
	if needs_native_scale and SmaWebIo.is_web() and display.x > 1:
		# The desktop magnification otherwise makes 390 CSS pixels narrower in Godot units.
		if not is_equal_approx(window.content_scale_factor, 1.0):
			_previous_web_scale_factor = window.content_scale_factor
			window.content_scale_factor = 1.0
		if window.content_scale_size != display:
			window.content_scale_size = display
	var compact := mobile or size.x < COMPACT_WIDTH or (display.x > 1 and display.x < COMPACT_WIDTH)
	var width_now := float(display.x) if display.x > 1 else size.x
	var tight_desktop := not mobile and width_now < 1560.0
	var compact_desktop := not mobile and width_now < COMPACT_WIDTH
	var use_speed_menu := compact or size.x < 1680.0 or SmaUiTheme.font_scale >= 1.15
	var in_scenario: bool = Game.opening_gap_active or Game.black_friday_active or Game.scenario_drill_active
	_topbar.visible = not in_scenario
	_sidebar.visible = not compact and not in_scenario
	_nav_menu.visible = compact
	_speed_box.visible = not use_speed_menu
	_speed_picker.visible = use_speed_menu
	for key in ["cash", "pnl"]:
		_top_metric_pills[key].visible = not mobile
	for group in _topbar_groups:
		group.custom_minimum_size.x = maxf(0.0, size.x - 28.0) if needs_native_scale else 0.0
	if _ff_card != null:
		_ff_card.custom_minimum_size.x = minf(480.0, maxf(0.0, size.x - 28.0))
	for control in _topbar_mobile_hidden:
		control.visible = not mobile
	if _topbar_divider != null:
		_topbar_divider.visible = not mobile and not tight_desktop
	if _brand_label != null:
		_brand_label.visible = not compact_desktop or not SmaUiTheme.is_pixel()
		_brand_label.text = I18n.t("app.titleShort" if tight_desktop else "app.title")
		_brand_version.visible = not compact_desktop
	for icon in _top_metric_icons:
		icon.visible = not compact_desktop
	var metric_style := _compact_metric_style if compact_desktop else _metric_style
	for pill: PanelContainer in _top_metric_pills.values():
		if pill.get_theme_stylebox("panel") != metric_style:
			pill.add_theme_stylebox_override("panel", metric_style)
	_save_button.text = I18n.t("header.saveShort" if compact_desktop else "header.save")
	_notifications_button.text = I18n.t("toast.historyButtonShort" if compact_desktop else "toast.historyButton")
	if _wallet_caption != null:
		_wallet_caption.text = I18n.t("wallet.titleShort" if tight_desktop else "wallet.title")
	var use_short_steps := mobile or tight_desktop
	if _minute_button != null:
		_minute_button.text = I18n.t("header.step_minuteShort" if use_short_steps else "header.step_minute")
	if _day_button != null:
		_day_button.text = I18n.t("header.step_dayShort" if use_short_steps else "header.step_day")
	if _jump_button != null:
		_jump_button.text = I18n.t("jump.buttonShort" if use_short_steps else "jump.button")
	var office_mode := Game.pixel_office_mode()
	if _office_toggle != null:
		_office_toggle.text = "" if (mobile or tight_desktop) else I18n.t("pixelOffice.toggle")
		_office_toggle.tooltip_text = "%s · %s" % [I18n.t("pixelOffice.toggle"),
			I18n.t("pixelOffice.mode." + office_mode)]
		var modes := _office_toggle.get_popup()
		for index in PIXEL_OFFICE_MODES.size():
			modes.set_item_checked(index, PIXEL_OFFICE_MODES[index] == office_mode)
	SmaKit.set_touch_targets(_topbar, mobile)
	if _font_quick_btn != null:
		_font_quick_btn.visible = not compact and size.x >= 1600.0
	if _office_banner != null:
		_office_banner.compact_mode = office_mode == "auto" and (mobile \
			or _current_screen in PIXEL_OFFICE_COMPACT_SCREENS \
			or (display.y > 1 and display.y < COMPACT_HEIGHT))
		_office_banner.visible = Game.started and office_mode != "hidden" and not in_scenario
	for screen in _screens.values():
		if screen != null and screen.has_method("set_mobile_layout"):
			screen.set_mobile_layout(mobile)
	if not _active_toast.is_empty():
		_layout_active_toast()

	if _dialogue != null:
		_dialogue.set_mobile_layout(mobile, display.x)
	if is_instance_valid(_start_overlay) and _start_overlay.visible:
		if _start_overlay_mobile != mobile:
			_show_start_overlay()
		elif mobile:
			_start_card.custom_minimum_size.x = clampf(display.x - 40.0, 215.0, 560.0)


func _build_sidebar() -> Control:
	var panel := PanelContainer.new()
	var light_mode := SmaUiTheme.mode == "light"
	var style := StyleBoxFlat.new()
	style.anti_aliasing = false
	style.bg_color = Color("#ebd3ac") if light_mode else Color("#0c1528")
	style.border_color = Color("#1c0f08")
	style.border_width_right = 3
	style.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", style)
	panel.custom_minimum_size.x = int(round(212.0 * clampf(SmaUiTheme.font_scale, 1.0, 1.24)))

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)
	var nav_scroll := ScrollContainer.new()
	nav_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	nav_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(nav_scroll)
	var nav_box := VBoxContainer.new()
	nav_box.add_theme_constant_override("separation", 4)
	nav_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nav_scroll.add_child(nav_box)
	var group := ButtonGroup.new()
	var header_col := SmaUiTheme.GOLD if SmaUiTheme.is_pixel() else SmaUiTheme.DIM
	for section in NAV_GROUPS:
		var gid := String(section["id"])
		var expanded: bool = _group_open[gid] or Game.settings.get("navMode") == "full"
		_group_open[gid] = expanded
		var header := Button.new()
		header.flat = true
		header.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if SmaUiTheme.is_pixel():
			var hf := SmaUiTheme.resolve_font(12, true)
			header.add_theme_font_override("font", hf["font"])
			header.add_theme_font_size_override("font_size", int(hf["size"]))
		else:
			header.add_theme_font_size_override("font_size", 11)
		header.add_theme_color_override("font_color", header_col)
		header.text = "%s %s" % ["▾" if expanded else "▸", I18n.t(String(section["titleKey"]))]
		var items_box := SmaKit.vbox(3)
		items_box.visible = expanded
		header.pressed.connect(func():
			var next := not bool(_group_open.get(gid, true))
			_group_open[gid] = next
			items_box.visible = next
			header.text = "%s %s" % ["▾" if next else "▸", I18n.t(String(section["titleKey"]))])
		nav_box.add_child(header)
		nav_box.add_child(items_box)
		_group_headers[gid] = header
		_group_boxes[gid] = items_box
		for screen_id: String in section["items"]:
			var label_key := _nav_label_key(screen_id)
			_screen_group[screen_id] = gid
			var button := SmaKit.toggle(I18n.t(label_key), group)
			button.alignment = HORIZONTAL_ALIGNMENT_LEFT
			button.custom_minimum_size.y = 32
			if SmaUiTheme.is_pixel():
				button.icon = SmaPixelArt.icon("trade" if screen_id == "flash_trainer" else screen_id)
			button.pressed.connect(func(): navigate(screen_id))
			_nav_buttons[screen_id] = button
			items_box.add_child(button)
	_story_badge = SmaKit.caption("")
	nav_box.add_child(_story_badge)
	_nav_mode_button = SmaKit.button("", _toggle_nav_mode)
	box.add_child(_nav_mode_button)
	return panel


func _vertical_divider() -> Control:
	var line := ColorRect.new()
	line.color = SmaUiTheme.BORDER
	line.custom_minimum_size.x = 2 if SmaUiTheme.is_pixel() else 1
	line.custom_minimum_size.y = 34
	return line


func _build_screens() -> void:
	_screens.clear()
	_screens["dashboard"] = SmaDashboardScreen.new()
	_screens["opening_gap"] = SmaOpeningGapScreen.new()
	_screens["black_friday"] = SmaBlackFridayScreen.new()
	_screens["drill"] = SmaDrillScreen.new()
	_screens["market"] = SmaMarketScreen.new()
	_screens["watchlist"] = SmaWatchlistScreen.new()
	_screens["screener"] = SmaScreenerScreen.new()
	_screens["etf"] = SmaEtfScreen.new()
	_screens["trade"] = SmaTradeScreen.new()
	_screens["options"] = SmaOptionsScreen.new()
	_screens["futures"] = SmaFuturesScreen.new()
	_screens["multiasset"] = SmaMultiAssetScreen.new()
	_screens["news"] = SmaNewsScreen.new()
	_screens["earnings"] = SmaEarningsCenterScreen.new()
	_screens["macro"] = SmaMacroScreen.new()
	_screens["portfolio"] = SmaPortfolioScreen.new()
	_screens["academy"] = SmaAcademyScreen.new()
	_screens["challenges"] = SmaChallengesScreen.new()
	_screens["flash_trainer"] = SmaFlashTrainerScreen.new()
	_screens["career"] = SmaCareerScreen.new()
	_screens["fund"] = SmaFundScreen.new()
	_screens["quant"] = SmaQuantScreen.new()
	_screens["tax"] = SmaTaxScreen.new()
	_screens["history"] = SmaHistoryScreen.new()
	_screens["replay"] = SmaReplayScreen.new()
	_screens["statements"] = SmaStatementsScreen.new()
	_screens["glossary"] = SmaGlossaryScreen.new()
	_screens["sandbox"] = SmaSandboxScreen.new()
	_screens["roadmap"] = SmaRoadmapScreen.new()
	_screens["boundaries"] = SmaBoundariesScreen.new()
	_screens["settings"] = SmaSettingsScreen.new()
	_screens["story"] = SmaStoryScreen.new()
	var mobile := float(_layout_viewport().x) < MOBILE_WIDTH
	for id in _screens.keys():
		var screen: SmaScreen = _screens[id]
		screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_screen_host.add_child(screen)
		screen.set_mobile_layout(mobile)
		screen.setup(Game)
		screen.visible = false
	navigate(_current_screen, false)


func _build_toast() -> void:
	_toast_panel = PanelContainer.new()
	_toast_panel.name = "ToastPanel"
	_toast_panel.add_theme_stylebox_override("panel",
		SmaUiTheme.panel_style(SmaUiTheme.PANEL_ALT, SmaUiTheme.GOLD if SmaUiTheme.is_pixel() else SmaUiTheme.ACCENT_DARK, 10, false))
	_toast_panel.visible = false
	_toast_panel.z_index = 60
	_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_label = SmaKit.label("", 12)
	_toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_panel.add_child(_toast_label)
	add_child(_toast_panel)
	set_process(not _active_toast.is_empty())


# ---------------------------------------------------------------------------
# Navigation and refresh
# ---------------------------------------------------------------------------

func navigate(screen_id: String, force: bool = false) -> void:
	if not _screens.has(screen_id):
		return
	if screen_id == "opening_gap":
		if not Game.enter_opening_gap():
			return
	elif Game.opening_gap_active:
		Game.leave_opening_gap()
	if screen_id == "black_friday":
		if not Game.enter_black_friday():
			return
		_play_sound("crisis_alarm")
	elif Game.black_friday_active:
		Game.leave_black_friday()
	Game.scenario_drill_active = screen_id == "drill"
	if Game.started and not force:
		if screen_id == "macro" and (SmaAcademy.is_unit_complete(Game.academy, "u13") or Game.get_day() >= SmaAcademy.MULTIASSET_UNLOCK_DAY):
			Game.record_research()
		elif screen_id == "statements" and not Game.statement_history(Game.selected_ticker, 1).is_empty():
			Game.record_research(Game.selected_ticker)
	if screen_id=="story" and Game.started and _screens.story.current_tab=="quests":
		Game.career.quests.unread=false
	var switched := screen_id != _current_screen
	_current_screen = screen_id
	var gid := String(_screen_group.get(screen_id, ""))
	if gid != "" and _group_boxes.has(gid) and not bool(_group_open.get(gid, false)):
		_group_open[gid] = true
		_group_boxes[gid].visible = true
		if _group_headers.has(gid):
			for section in NAV_GROUPS:
				if String(section["id"]) == gid:
					_group_headers[gid].text = "▾ %s" % I18n.t(String(section["titleKey"]))
					break
	for id in _screens.keys():
		_screens[id].visible = id == screen_id
	_refresh_nav()
	var screen: SmaScreen = _screens[screen_id]
	if force or not screen.built:
		screen.setup(Game)
	else:
		screen.refresh("nav")
	if switched and DisplayServer.get_name() != "headless" and not bool(Game.settings.get("reducedMotion", false)):
		screen.modulate.a = 0.84
		var tw := screen.create_tween()
		tw.tween_property(screen, "modulate:a", 1.0, 0.11).set_ease(Tween.EASE_OUT)
	if _office_banner != null:
		_office_banner.refresh_state()
	_sync_compact_layout()
	_sync_music_mood()


func open_ticker(ticker: String, screen_id: String = "trade") -> void:
	Game.select_ticker(ticker)
	var target: SmaScreen = _screens.get(screen_id)
	if target != null and target.has_method("select_ticker"):
		target.select_ticker(ticker)
	navigate(screen_id)


func _nav_badge_for(screen_id: String) -> String:
	if not Game.started or Game.exchange == null:
		return ""
	match screen_id:
		"career":
			if bool(Game.career_progress().get("ready", false)):
				return I18n.t("nav.badge.promote")
		"fund":
			if Game.show_opening_mandate_card() or not Game.active_fund_event().is_empty() \
					or bool(Game.season_two_view().get("hasAction", false)):
				return "●"
			var fstatus := String(Game.fund.get("status", "none"))
			if Game.fund_unlocked() and fstatus == "none":
				return I18n.t("nav.badge.foundFund")
			if fstatus == "active":
				var pending_red := 0
				for req in Game.fund.get("redemptions", []):
					if String(req.get("status", "pending")) == "pending":
						pending_red += 1
				if pending_red > 0:
					return I18n.t("nav.badge.redemption", {"count": pending_red})
		"earnings":
			var er_today := 0
			for item in Game.exchange.news_today():
				if String(item.get("kind", "")) == "earnings":
					er_today += 1
			if er_today > 0:
				return "[%d]" % er_today
		"news":
			if Game.has_pending_market_event():
				return I18n.t("nav.badge.event")
		"quant":
			var bsum: Dictionary = Game.quant_bots_summary()
			var act_bots := int(bsum.get("activeCount", 0))
			if act_bots > 0:
				return I18n.t("nav.badge.bots", {"count": act_bots})
		"story":
			if Game.career.quests.unread:
				return "★"
			if Game.narrative != null and Game.narrative.is_active():
				return "●"
	return ""


func _toggle_nav_mode() -> void:
	Game.set_nav_mode("guided" if Game.settings.get("navMode") == "full" else "full")


func _nav_label_key(screen_id: String) -> String:
	for item in NAV_ITEMS:
		if item[0] == screen_id:
			return String(item[1])
	return ""


func _select_nav_item(id: int) -> void:
	if id == NAV_TOGGLE_ID:
		_toggle_nav_mode()
	elif id >= 0 and id < NAV_ITEMS.size():
		navigate(String(NAV_ITEMS[id][0]))


func _nav_item_available(screen_id: String, full: bool) -> bool:
	if full or screen_id in CORE_NAV or Game.sandbox_mode:
		return true
	match screen_id:
		"options":
			return Game.academy_is_tool_unlocked("options.trade")
		"futures":
			return Game.academy_is_tool_unlocked("trade.futures")
		"multiasset", "macro":
			return Game.multiasset_unlocked()
		"quant":
			return Game.started and (Game.get_day() >= 10 or Game.is_unit_complete("u16"))
		"fund":
			return Game.fund_unlocked() or Game.is_fund_active() or Game.has_mandate_record()
	return true


func _refresh_nav() -> void:
	if _nav_mode_button == null:
		return
	var full: bool = Game.settings.get("navMode") == "full"
	var toggle_label := I18n.t("nav.showGuided" if full else "nav.showAll")
	_nav_mode_button.text = toggle_label
	var group_has_badge: Dictionary = {}
	var group_has_items: Dictionary = {}
	var entries: Array[int] = []
	for index in NAV_ITEMS.size():
		var id := String(NAV_ITEMS[index][0])
		var btn: Button = _nav_buttons.get(id)
		if btn == null:
			continue
		btn.visible = _nav_item_available(id, full)
		btn.set_pressed_no_signal(id == _current_screen)
		if not btn.visible:
			continue
		entries.append(index)
		var gid: String = _screen_group[id]
		group_has_items[gid] = true
		var base_label := I18n.t(String(NAV_ITEMS[index][1]))
		var badge := _nav_badge_for(id)
		btn.text = ("%s %s" % [base_label, badge]) if badge != "" else base_label
		if badge != "":
			group_has_badge[gid] = true
	for section in NAV_GROUPS:
		var gid := String(section["id"])
		var open_now := bool(_group_open.get(gid, true))
		var visible_group := bool(group_has_items.get(gid, false))
		_group_headers[gid].visible = gid != "desk" and visible_group
		_group_boxes[gid].visible = open_now and visible_group
		var dot := " ★" if not open_now and bool(group_has_badge.get(gid, false)) else ""
		_group_headers[gid].text = "%s %s%s" % [
			"▾" if open_now else "▸", I18n.t(String(section["titleKey"])), dot]
	var navigation := _nav_menu.get_popup()
	if entries != _nav_menu_entries:
		_nav_menu_entries = entries
		navigation.clear()
		for section in NAV_GROUPS:
			var gid := String(section["id"])
			var menu: PopupMenu = _nav_submenus.get(gid, navigation)
			if menu != navigation:
				menu.clear()
			for screen_id: String in section["items"]:
				for id in entries:
					if NAV_ITEMS[id][0] == screen_id:
						menu.add_radio_check_item(I18n.t(String(NAV_ITEMS[id][1])), id)
						break
			if menu != navigation and menu.item_count > 0:
				navigation.add_submenu_item(I18n.t(String(section["titleKey"])), menu.name,
					NAV_TOGGLE_ID + 1 + navigation.item_count)
		navigation.add_separator()
		navigation.add_item(toggle_label, NAV_TOGGLE_ID)
	else:
		navigation.set_item_text(navigation.get_item_index(NAV_TOGGLE_ID), toggle_label)
	var menus: Array = [navigation] + _nav_submenus.values()
	for menu: PopupMenu in menus:
		for index in menu.item_count:
			var id := menu.get_item_id(index)
			if menu.is_item_radio_checkable(index) and id in entries:
				menu.set_item_checked(index, NAV_ITEMS[id][0] == _current_screen)
	if _story_badge != null:
		var active := Game.started and Game.narrative != null and Game.narrative.is_active()
		_story_badge.text = "● %s" % I18n.t("story.active") if active else ""


func _on_state_changed(reason: String) -> void:
	if Game.is_jumping_to_event():
		return
	if reason == "display":
		_sync_compact_layout()
	_update_topbar()
	if reason == "nav_mode":
		for group in _group_open:
			_group_open[group] = group == "desk" or Game.settings.get("navMode") == "full"
	_refresh_nav()
	if reason == "nav_mode" and _current_screen != "settings":
		return
	if _office_banner != null:
		_office_banner.refresh_state()
	if _screens.has(_current_screen):
		_screens[_current_screen].refresh(reason)


func _on_tick() -> void:
	_update_topbar()
	if Game.is_fast_forwarding():
		return
	if _screens.has(_current_screen):
		_screens[_current_screen].on_tick()


func _on_story_changed() -> void:
	_sync_music_mood()
	_refresh_nav()
	if _dialogue != null:
		_dialogue.refresh()
	if _screens.has(_current_screen):
		_screens[_current_screen].refresh("story")
	if not Game.shared_daily_code.is_empty():
		_offer_shared_daily.call_deferred()


func _current_xp() -> int:
	return int(SmaAcademy.level_info(Game.academy).get("xp", 0)) if Game.started else -1


func _on_academy_changed() -> void:
	var now_xp := _current_xp()
	if Game.is_jumping_to_event():
		_last_xp = now_xp
		return
	if _last_xp >= 0 and now_xp > _last_xp and _pixel_fx != null:
		_pixel_fx.spawn_xp_gain(now_xp - _last_xp)
	_last_xp = now_xp
	_refresh_nav()
	if _screens.has("academy"):
		_screens["academy"].refresh("academy")


func _on_game_started() -> void:
	_ceremonies.clear()
	_clear_toasts()
	if _headline_banner != null:
		_headline_banner.dismiss()
	_last_xp = _current_xp()
	if Game.has_opening_desk():
		_group_open["research"] = false
		_group_open["archive"] = false
	_refresh_nav()
	if _start_overlay != null:
		_start_overlay.visible = false
	_sync_compact_layout()
	navigate("dashboard" if Game.has_intro_task() else "market")
	_offer_shared_daily.call_deferred()


func _on_game_loaded() -> void:
	_ceremonies.clear()
	_clear_toasts()
	_last_xp = _current_xp()
	if _start_overlay != null:
		_start_overlay.visible = false
	# A save carries its own theme and layout, so rebuild before showing it.
	_build_ui()
	navigate("dashboard" if Game.has_opening_desk() or Game.has_intro_task() or Game.opening_gap_unlocked() else "market")
	_offer_shared_daily.call_deferred()


func _offer_shared_daily() -> void:
	if _daily_invite_shown or not Game.started or Game.shared_daily_code.is_empty() \
			or Game.daily_sprint_active or Game.is_story_paused():
		return
	_daily_invite_shown = true
	navigate("challenges")
	var challenges: SmaChallengesScreen = _screens["challenges"]
	challenges.prefill_daily_code(Game.shared_daily_code)
	show_toast(I18n.t("daily.sharedInvite", {"code": Game.shared_daily_code}))


func _open_automatic_report(day: int) -> void:
	if Game.pending_close_recap_dialog() and Game.get_day() == day and not trade_shortcuts_blocked():
		open_close_recap()


func open_close_recap() -> void:
	if Game.last_close_recap.is_empty() or Game.is_cutscene_active() or Game.narrative.is_active():
		return
	for child in get_children():
		if (child is SmaCloseRecapDialog or child is SmaFloorActorDialog) and child.visible:
			return
	var dialog := SmaCloseRecapDialog.new()
	add_child(dialog)
	dialog.setup(Game.last_close_recap)


func follow_guidance(step: Dictionary) -> void:
	if step.has("bond"):
		Game.launch_bond_story(step.bond)
	elif step.has("story") and step.story in Game.narrative.queue and not Game.narrative.is_active():
		Game.narrative.queue.erase(step.story)
		Game.narrative.start_story(step.story)
	elif step.get("ticker","")!="":
		open_ticker(step.ticker)
	else:
		navigate(step.target)
		if step.get("mandate",false):
			_screens.dashboard.show_mandate()
		elif step.target=="story":
			_screens.story.select_tab("quests")


func open_floor_team() -> void:
	_screens.fund._active_tab="clients"
	navigate("fund",true)


func open_floor_actor(id: String) -> void:
	if id not in SmaFloorDirector.CAST or Game.is_story_paused(): return
	var dialog:=SmaFloorActorDialog.new()
	add_child(dialog)
	dialog.setup(id)


func _on_office_hotspot(kind: String, payload: Dictionary) -> void:
	match kind:
		"actor": open_floor_actor(payload.id)
		"specialist":
			var role:String=payload.role
			var result:=Game.cast_floor_specialist_skill(role)
			if result.ok:
				if _pixel_fx!=null: _pixel_fx.spawn_burst(payload.pos,SmaUiTheme.ACCENT,12)
				show_toast(_screens.fund._format_staff_intel(role,Game.staff_skill_intel(role)))
			else:
				show_toast(I18n.t("floor.skill",{"n":result.get("days",0)})+" · "+I18n.t("floor.team"))
				open_floor_team()
		"quant_rack":
			_play_sound("pixel_click")
			_screens.quant.select_rack(true)
			navigate("quant")
		"quest":
			navigate("story")
			_screens.story.select_tab("bonds")
			if payload.get("id","") != "":
				Game.launch_bond_story(payload.id)
			else:
				Game.toast_requested.emit(I18n.t(SmaDeskBonds.contextual_quote("lao_chen",Game.live_bond_context(),0)))
		"intel":
			var page := String(payload.get("page", "dashboard"))
			navigate(page)
			if page == "dashboard":
				_screens["dashboard"].show_rival_leaderboard()
		"mentor":
			_play_sound("story")
			var dlg := SmaOfficePopupDialog.new()
			add_child(dlg)
			dlg.navigate_requested.connect(func(dest: String): navigate(dest))
			dlg.setup(Game, "mentor", String(payload.get("mentor", "lin_lan")))
		"shop":
			_play_sound("story")
			var dlg := SmaOfficePopupDialog.new()
			add_child(dlg)
			dlg.navigate_requested.connect(func(dest: String): navigate(dest))
			dlg.setup(Game, "shop")
		"honors":
			_play_sound("achievement")
			var dlg := SmaOfficePopupDialog.new()
			add_child(dlg)
			dlg.navigate_requested.connect(func(dest: String): navigate(dest))
			dlg.setup(Game, "honors")
		"coffee":
			_play_sound("pixel_coffee")
			if _pixel_fx != null:
				_pixel_fx.spawn_burst(payload.get("pos", size * 0.5), SmaUiTheme.GOLD, 8)
			var perks: Dictionary = Game.office_perks()
			if bool(perks.get("hasDailyCoffee", false)):
				var cres: Dictionary = Game.claim_office_interaction("coffee")
				if bool(cres.get("ok", false)):
					show_toast(I18n.t("office.coffeeClaimed", {"xp": int(cres.get("xp", 20))}))
					return
			show_toast("♦ " + String(payload.get("quip", "")))
		"visitor":
			_play_sound("story")
			if _pixel_fx != null:
				_pixel_fx.spawn_burst(payload.get("pos", size * 0.5), SmaUiTheme.ACCENT, 10)
			var vres: Dictionary = Game.claim_office_interaction("visitor")
			var quip := String(payload.get("quip", ""))
			if bool(vres.get("ok", false)):
				show_toast("%s (+%d XP)" % [quip, int(vres.get("xp", 12))])
			else:
				show_toast(quip)
		"pet":
			var pres: Dictionary = Game.pet_desk_cat()
			if bool(pres.get("ok", false)):
				if _pixel_fx != null:
					_pixel_fx.spawn_burst(payload.get("pos", size * 0.5), Color("#f472b6"), 10)
			else:
				var pdlg := SmaOfficePopupDialog.new()
				add_child(pdlg)
				pdlg.navigate_requested.connect(func(dest: String): navigate(dest))
				pdlg.setup(Game, "visitor")
		"guest":
			_play_sound("visitor_knock")
			if _pixel_fx != null:
				_pixel_fx.spawn_burst(payload.get("pos", size * 0.5), SmaUiTheme.GOLD, 12)
			var gdlg := SmaOfficePopupDialog.new()
			add_child(gdlg)
			gdlg.navigate_requested.connect(func(dest: String): navigate(dest))
			gdlg.setup(Game, "visitor")
		"ticker":
			_play_sound("pixel_click")
			var sym := String(payload.get("ticker", "APLA"))
			open_ticker(sym, "etf" if SmaEtfs.is_etf(sym) else "trade")


func open_poster(daily_info: Dictionary = {}) -> SmaReportPoster:
	_play_sound("achievement")
	var poster := SmaReportPoster.new()
	add_child(poster)
	poster.setup(Game, daily_info)
	return poster


func open_command_palette() -> SmaCommandPalette:
	if not Game.started:
		return null
	for child in get_children():
		if child is SmaCommandPalette:
			return child as SmaCommandPalette
	_play_sound("pixel_click")
	var pal := SmaCommandPalette.new()
	add_child(pal)
	pal.ticker_selected.connect(func(tk: String):
		open_ticker(tk, "etf" if SmaEtfs.is_etf(tk) else "trade"))
	pal.screen_selected.connect(func(sid: String):
		navigate(sid))
	pal.action_selected.connect(_on_palette_action)
	pal.drill_selected.connect(func(id: String):
		var origin := _current_screen if _current_screen != "drill" else "challenges"
		navigate("drill")
		_screens["drill"].open_drill(id, origin))
	pal.term_selected.connect(func(id: String):
		var glossary := SmaGlossaryDialog.new()
		add_child(glossary)
		glossary.setup(Game, id)
		Game.academy_record_glossary(id))
	pal.setup(Game, NAV_ITEMS)
	return pal


func _on_palette_action(aid: String) -> void:
	match aid:
		"flash_trainer":
			navigate("flash_trainer")
		"office_shop":
			_on_office_hotspot("shop", {})
		"step_day":
			_step_day()
		"toggle_pause":
			Game.toggle_pause()
			_update_topbar()
		"save":
			Game.save_game(true)


func _build_fast_forward_overlay() -> void:
	_ff_overlay = Control.new()
	_ff_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ff_overlay.z_index = 45
	_ff_overlay.visible = false
	_ff_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_ff_overlay)
	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.04, 0.07, 0.72)
	_ff_overlay.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ff_overlay.add_child(center)
	_ff_card = SmaKit.card(16)
	center.add_child(_ff_card)
	var box := SmaKit.vbox(10)
	_ff_card.add_child(box)
	box.add_child(SmaKit.title(I18n.t("fast_forward.title"), 20))
	var hint := SmaKit.muted(I18n.t("fast_forward.hint"))
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(hint)
	_ff_bar = ProgressBar.new()
	_ff_bar.min_value = 0
	_ff_bar.max_value = 100
	_ff_bar.value = 0
	_ff_bar.show_percentage = false
	_ff_bar.custom_minimum_size.y = 14
	box.add_child(_ff_bar)
	_ff_percent = SmaKit.caption("0%")
	box.add_child(_ff_percent)
	var cancel := SmaKit.button(I18n.t("jump.cancel"), Game.cancel_fast_forward)
	cancel.name = "JumpCancel"
	box.add_child(cancel)


func _on_fast_forward_started() -> void:
	if _ff_overlay != null:
		_ff_overlay.visible = true
		_ff_bar.value = 0
		_ff_percent.text = "0%"
	if _toast_panel != null:
		_toast_panel.visible = false
	_update_topbar()


func _on_fast_forward_progress(value: float) -> void:
	if _ff_bar == null:
		return
	var percent := clampf(value, 0.0, 1.0)
	_ff_bar.value = percent * 100.0
	_ff_percent.text = "%d%%" % int(round(percent * 100.0))


func _on_fast_forward_finished() -> void:
	if _ff_overlay != null:
		_ff_overlay.visible = false
	if not _active_toast.is_empty():
		_layout_active_toast()
	_update_topbar()


func _update_topbar() -> void:
	if not Game.started or Game.exchange == null:
		_day_label.text = "—"
		_clock_label.text = "09:30:00"
		_cash_label.text = "—"
		_equity_label.text = "—"
		_top_metrics["wallet"].text = "—"
		_pnl_label.text = "—"
		_sync_music_mood()
		return
	var day := int(Game.exchange.state["dayIndex"])
	_day_label.text = "%s · %s" % [
		I18n.t("header.dayCount", {"day": "%02d" % (day + 1)}), SmaCalendar.format_date(day, I18n.locale),
	]
	if _clock_dot != null:
		_clock_dot.text = "⏸" if Game.paused else "●"
		_clock_dot.add_theme_color_override("font_color",
			SmaUiTheme.WARNING if Game.paused else SmaUiTheme.POSITIVE)
	_clock_label.text = SmaCalendar.session_clock(int(Game.exchange.state["second"]))
	var cash := float(Game.exchange.state["account"]["cash"])
	var equity := Game.exchange.equity()
	var pnl := equity - _day_start_equity()
	_cash_label.text = SmaFormat.money(cash)
	_equity_label.text = SmaFormat.money(equity)
	_top_metrics["wallet"].text = SmaFormat.money(float(Game.wallet["cash"]))
	_pnl_label.text = SmaFormat.signed_money(pnl)
	_pnl_label.add_theme_color_override("font_color", SmaKit.value_color(pnl))
	_pause_button.text = I18n.t("header.play") if Game.paused else I18n.t("header.pause")
	var fast_forwarding: bool = Game.is_fast_forwarding()
	var blocked: bool = Game.is_story_paused() or fast_forwarding or Game.is_career_suspended()
	_pause_button.disabled = blocked
	for value in _speed_buttons.keys():
		_speed_buttons[value].button_pressed = int(Game.speed) == int(value)
		_speed_buttons[value].disabled = fast_forwarding
	_speed_picker.select(Game.SPEEDS.find(int(Game.speed)))
	_speed_picker.disabled = fast_forwarding
	for button in _step_buttons:
		button.disabled = blocked
	_sync_music_mood()


func _day_start_equity() -> float:
	var history: Array = Game.exchange.state["account"]["equityHistory"]
	var day := int(Game.exchange.state["dayIndex"])
	var value := float(Game.exchange.state["account"]["initialCash"])
	for point in history:
		if int(point.get("day", 0)) < day:
			value = float(point.get("equity", value))
	return value


# ---------------------------------------------------------------------------
# Header actions
# ---------------------------------------------------------------------------

func _on_speed(value: int) -> void:
	Game.set_speed(value)
	if Game.paused and not Game.is_story_paused():
		Game.set_paused(false)
	_update_topbar()


func _toggle_pause() -> void:
	Game.toggle_pause()
	_update_topbar()


func _step_minute() -> void:
	Game.step_minute()
	_update_topbar()


func _step_day() -> void:
	Game.step_day()
	_update_topbar()


func _toggle_language() -> void:
	Game.set_locale("en" if I18n.locale == "zh_CN" else "zh_CN")
	Game.academy_mark_language_switched()


func _on_locale_changed(_locale: String) -> void:
	var start_visible := _start_overlay != null and _start_overlay.visible
	var previous := _screens.get(_current_screen) as SmaScreen
	var draft := previous.capture_draft() if previous != null and not start_visible else {}
	_build_ui()
	if not Game.started or start_visible:
		_show_start_overlay()
	elif not draft.is_empty():
		var current := _screens.get(_current_screen) as SmaScreen
		if current != null:
			current.restore_draft(draft)


func _on_layout_changed() -> void:
	var start_visible := _start_overlay != null and _start_overlay.visible
	_build_ui()
	if not Game.started or start_visible:
		_show_start_overlay()


func _on_theme_changed() -> void:
	var start_visible := _start_overlay != null and _start_overlay.visible
	var previous := _screens.get(_current_screen) as SmaScreen
	var draft := previous.capture_draft() if previous != null and not start_visible else {}
	_build_ui()
	if not Game.started or start_visible:
		_show_start_overlay()
	elif not draft.is_empty():
		var current := _screens.get(_current_screen) as SmaScreen
		if current != null:
			current.restore_draft(draft)


# ---------------------------------------------------------------------------
# Start overlay and toast
# ---------------------------------------------------------------------------

func return_to_title() -> void:
	if not Game.return_to_title():
		return
	_clear_toasts()
	_build_ui()
	_show_start_overlay()


func quit_game(force: bool = false) -> void:
	if SmaWebIo.is_web():
		return
	if force or Game.save_before_exit():
		get_tree().quit()
		return
	var dialog := ConfirmationDialog.new()
	dialog.name = "ForceQuitDialog"
	dialog.title = I18n.t("app.quit")
	dialog.dialog_text = I18n.t("settings.quitSaveFailed")
	dialog.ok_button_text = I18n.t("settings.quitAnyway")
	dialog.get_cancel_button().text = I18n.t("start.cancel")
	dialog.get_label().autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dialog.confirmed.connect(func():
		dialog.queue_free()
		quit_game(true))
	dialog.canceled.connect(dialog.queue_free)
	add_child(dialog)
	dialog.popup_centered(Vector2i(mini(420, get_window().size.x - 40), 0))
	dialog.get_cancel_button().grab_focus()


func _show_start_overlay() -> void:
	var mobile := float(_layout_viewport().x) < MOBILE_WIDTH
	if is_instance_valid(_start_overlay):
		if _start_overlay_mobile == mobile and _start_overlay.visible:
			return
		remove_child(_start_overlay)
		_start_overlay.queue_free()
	_start_overlay_mobile = mobile
	_start_overlay = Control.new()
	_start_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_start_overlay.z_index = 40
	add_child(_start_overlay)
	var bg := SmaPixelStartBackdrop.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_start_overlay.add_child(bg)
	var center := SmaKit.scroll_center(_start_overlay)
	var panel := PanelContainer.new()
	panel.name = "StartCard"
	_start_card = panel
	panel.add_theme_stylebox_override("panel", SmaUiTheme.panel_style(
		SmaUiTheme.PANEL, SmaUiTheme.GOLD, 12 if mobile else 22, true))
	panel.custom_minimum_size.x = clampf(_layout_viewport().x - 40,215,560) if mobile else 784
	center.add_child(panel)
	var title := SmaKit.adaptive_stack(mobile, 8 if mobile else 24)
	title.name = "StartTitleView"
	panel.add_child(title)
	var portrait := SmaKit.cast_portrait("protagonist","calm",78 if mobile else 192)
	if not mobile:
		var column := SmaKit.vbox(10)
		column.size_flags_horizontal = SIZE_SHRINK_CENTER
		column.size_flags_vertical = SIZE_SHRINK_CENTER
		title.add_child(column)
		var frame := SmaKit.card(5)
		column.add_child(frame)
		frame.add_child(portrait)
		var desk := SmaKit.label("F A R V I E W    /    0 4",14,SmaUiTheme.GOLD)
		desk.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(desk)
	else:
		title.add_child(portrait)
	var box := SmaKit.vbox(5 if mobile else 8)
	title.add_child(box)
	box.add_child(SmaKit.wrapped(I18n.t("start.title"), 23 if mobile else 34, SmaUiTheme.TEXT))
	box.add_child(SmaKit.wrapped(I18n.t("start.dawn"),13,SmaUiTheme.GOLD))
	if not mobile: box.add_child(SmaKit.wrapped(I18n.t("start.subtitle"),14,SmaUiTheme.MUTED))
	_start_continue = SmaKit.arcade_button("⏵ " + I18n.t("start.continue"), "amber", _continue_game, 17 if mobile else 20)
	_start_continue.name = "StartContinueCareer"
	_start_continue.custom_minimum_size.y = 46
	_start_continue.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_start_continue.disabled = not Game.has_save()
	box.add_child(_start_continue)
	var slot_box := SmaKit.vbox(4)
	slot_box.add_child(SmaKit.caption(I18n.t("start.saveSlotTitle")))
	var slot_row := GridContainer.new()
	slot_row.columns = 2 if mobile else 4
	var slot_group := ButtonGroup.new()
	var slot_info := SmaKit.wrapped("",13,SmaUiTheme.ACCENT)
	slot_info.name = "StartSummary"
	var no_save_label := SmaKit.caption(I18n.t("start.no_save"))
	var refresh_slot_ui := func():
		var active_path := Game.save_path if Game.save_path != "" else ""
		var summary := SmaSaveService.slot_summary(Game.active_slot, active_path)
		if bool(summary.get("exists", false)):
			var era := str(summary.presetId)
			if not Game.CAREER_PRESETS.has(era): era = "standard"
			var player := str(summary.playerName)
			slot_info.text = I18n.t("start.record", {"slot":Game.active_slot,
				"name":player if not player.is_empty() else I18n.t("player.defaultName"),
				"day":summary.day, "era":I18n.t("start.presetShort."+era), "equity":SmaFormat.money(summary.equity)})
		else:
			slot_info.text = I18n.t("start.slotEmpty", {"slot": Game.active_slot})
		var has_active := Game.has_save()
		if _start_continue != null:
			_start_continue.disabled = not has_active
		no_save_label.visible = not has_active
	for slot in range(1, SmaSaveService.SLOT_COUNT + 1):
		var slot_file := Game.save_path if slot == Game.active_slot else ""
		var s_summary := SmaSaveService.slot_summary(slot, slot_file)
		var badge := "●" if bool(s_summary.get("exists", false)) else "○"
		var btn := SmaKit.toggle("%s %s" % [badge, I18n.t("settings.slotLabel", {"slot": slot})], slot_group)
		btn.button_pressed = slot == Game.active_slot
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(func():
			Game.select_save_slot(slot)
			refresh_slot_ui.call())
		slot_row.add_child(btn)
	slot_box.add_child(slot_row)
	box.add_child(slot_info)
	box.add_child(no_save_label)
	var setup := SmaKit.arcade_button("★ " + I18n.t("start.new_game"),"buy",open_start_setup,17)
	setup.name = "StartOpenSetup"
	setup.custom_minimum_size.y = 46
	box.add_child(setup)
	box.add_child(slot_box)

	var leg_cycle := int(Game.legacy.get("cycle", 0))
	var leg_endings := (Game.legacy.get("unlockedEndings", []) as Array).size()
	if leg_cycle > 0 or leg_endings > 0:
		var leg_panel := PanelContainer.new()
		leg_panel.name = "StartLegacyBadge"
		leg_panel.add_theme_stylebox_override("panel",
			SmaUiTheme.panel_style(SmaUiTheme.PANEL_ALT, SmaUiTheme.GOLD, 8, false))
		var leg_lbl := SmaKit.label(I18n.t("start.legacyBanner", {
			"cycle": leg_cycle,
			"done": leg_endings,
			"total": SmaEndgame.ENDINGS.size(),
			"trophies": int(Game.legacy.get("totalTrophies", 0)),
			"bonus": SmaFormat.money(SmaEndgame.ng_plus_wallet_bonus(Game.legacy)),
		}), 11, SmaUiTheme.GOLD)
		leg_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		leg_panel.add_child(leg_lbl)
		box.add_child(leg_panel)

	refresh_slot_ui.call()
	box.add_child(SmaKit.separator())
	var footer := SmaKit.flow(5)
	footer.add_child(SmaKit.caption(I18n.t("app.version", {
		"version": String(ProjectSettings.get_setting("application/config/version", "dev")),
	})))
	var modes := ["pixel", "light", "dark"]
	var cur_idx := maxi(0, modes.find(SmaUiTheme.mode))
	var next_mode: String = modes[(cur_idx + 1) % modes.size()]
	var theme_btn := SmaKit.button(I18n.t("start.theme."+SmaUiTheme.mode), func(): Game.set_theme(next_mode))
	footer.add_child(theme_btn)
	footer.add_child(SmaKit.button(
		"A+ " + I18n.t("settings.fontScaleShort.%s" % SmaUiTheme.font_preset),
		_cycle_font_scale))
	footer.add_child(SmaKit.button("中 / EN", _toggle_language))
	box.add_child(footer)
	if not SmaWebIo.is_web():
		var quit := SmaKit.button(I18n.t("app.quit"), quit_game)
		quit.name = "StartQuitGame"
		footer.add_child(quit)
	var disclaimer := SmaKit.caption(I18n.t("app.disclaimer"))
	disclaimer.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(disclaimer)

	var form := SmaKit.vbox(7 if mobile else 16)
	form.name = "StartSetupView"
	panel.add_child(form)
	form.hide()
	var back := SmaKit.button(I18n.t("start.backTitle"), _switch_start.bind(false))
	back.name = "StartBackToTitle"
	back.size_flags_horizontal = SIZE_SHRINK_BEGIN
	form.add_child(back)
	var columns := SmaKit.adaptive_stack(mobile,10 if mobile else 24)
	form.add_child(columns)
	var identity := SmaKit.vbox(6)
	columns.add_child(identity)
	var preview := SmaKit.hbox(12)
	identity.add_child(preview)
	preview.add_child(SmaKit.cast_portrait("protagonist","calm",42 if mobile else 78))
	preview.add_child(SmaKit.wrapped(I18n.t("start.profile"),17,SmaUiTheme.GOLD))
	var name_row := SmaKit.adaptive_stack(mobile, 4)
	name_row.add_child(SmaKit.label(I18n.t("start.playerNameLabel"), 12, SmaUiTheme.MUTED))
	var name_edit := LineEdit.new()
	name_edit.name = "StartPlayerName"
	name_edit.placeholder_text = I18n.t("start.playerNamePlaceholder")
	name_edit.text = String(Game.settings.get("playerName", ""))
	name_edit.max_length = 24
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_edit.text_changed.connect(func(v: String): Game.settings["playerName"] = v.strip_edges().substr(0, 24))
	name_row.add_child(name_edit)
	identity.add_child(name_row)
	var picker := SmaKit.flow(3)
	picker.name = "StartOriginPicker"
	var origin_group := ButtonGroup.new()
	var trait_label := SmaKit.wrapped(I18n.t("trait."+Game.selected_origin),12,SmaUiTheme.ACCENT)
	trait_label.name = "OriginTrait"
	var desc := SmaKit.caption(I18n.t(SmaProtagonist.origin_def(Game.selected_origin).descKey))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for id in SmaProtagonist.ORIGINS:
		var def := SmaProtagonist.origin_def(id)
		var choice := SmaKit.button(I18n.t(def.titleKey), func():
			Game.selected_origin = id
			trait_label.text = I18n.t("trait."+id)
			desc.text = I18n.t(def.descKey))
		choice.add_theme_stylebox_override("pressed", SmaUiTheme.panel_style(Color("#123d48"),Color("#ffcb61"),6,false))
		choice.add_theme_color_override("font_pressed_color",Color("#fff2b3"))
		choice.add_theme_color_override("font_hover_pressed_color",Color("#fff2b3"))
		choice.add_theme_stylebox_override("hover_pressed",choice.get_theme_stylebox("pressed"))
		choice.toggle_mode = true
		choice.button_group = origin_group
		choice.button_pressed = id == Game.selected_origin
		choice.add_theme_font_size_override("font_size", 12)
		choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		picker.add_child(choice)
	identity.add_child(picker)
	identity.add_child(trait_label)
	identity.add_child(desc)

	var era_box := SmaKit.vbox(7)
	columns.add_child(era_box)
	era_box.add_child(SmaKit.wrapped(I18n.t("start.eraCard"),17,SmaUiTheme.GOLD))
	var preset_button := SmaKit.button(I18n.t("start.presets"))
	preset_button.name = "CareerPresetToggle"
	preset_button.toggle_mode = true
	era_box.add_child(preset_button)
	var preset_box := SmaKit.vbox(5)
	var rule_label := SmaKit.wrapped(I18n.t("rules."+_career_preset),12,SmaUiTheme.INFO)
	rule_label.name = "RunRules"
	var preset_choices := OptionButton.new()
	preset_choices.name = "StartPreset"
	preset_choices.fit_to_longest_item = false
	preset_choices.clip_text = true
	var preset_ids: Array = Game.CAREER_PRESETS.keys()
	for id: String in preset_ids:
		preset_choices.add_item(("★ " if id in Game.legacy.unlockedEraMedals else "")+I18n.t("start.presetShort."+id)+" · $"+SmaFormat.compact(Game.CAREER_PRESETS[id].cash))
	preset_choices.selected = maxi(0, preset_ids.find(_career_preset))
	var preset_desc := SmaKit.caption(I18n.t("start.presetDesc." + _career_preset))
	preset_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	preset_choices.item_selected.connect(func(index: int):
		_career_preset = preset_ids[index]
		rule_label.text = I18n.t("rules."+_career_preset)
		preset_desc.text = I18n.t("start.presetDesc." + _career_preset))
	preset_box.add_child(preset_choices)
	preset_box.add_child(preset_desc)
	preset_button.button_pressed = true
	preset_button.toggled.connect(preset_box.set_visible)
	era_box.add_child(preset_box)
	era_box.add_child(rule_label)

	_build_modifier_drawer(era_box, identity, preset_button, preset_box, rule_label, mobile)

	var enter := SmaKit.arcade_button(I18n.t("start.enter"),"buy",_start_new_game,17)
	enter.name = "StartNewCareer"
	enter.custom_minimum_size.y = 46
	form.add_child(enter)
	if mobile: form.move_child(enter, 1)
	SmaKit.mobile_page(_start_overlay, mobile)


func _build_modifier_drawer(era: VBoxContainer, identity: VBoxContainer, presets: Button,
		preset_box: VBoxContainer, rules: Label, mobile: bool) -> void:
	var unlocked := SmaChallengeModifiers.is_unlocked_in_legacy(Game.legacy)
	if not unlocked: Game.selected_modifiers.clear()
	var toggle := SmaKit.button(I18n.t("mods.title" if unlocked else "mods.lock"))
	toggle.name = "ChallengeModifiersToggle"
	toggle.toggle_mode = true
	SmaKit.set_small_font(toggle,12)
	era.add_child(toggle)
	var drawer := SmaKit.vbox(5)
	drawer.name = "ChallengeModifiersBox"
	era.add_child(drawer)
	drawer.hide()
	var reward := SmaKit.wrapped("",13,SmaUiTheme.speaker_color(SmaUiTheme.GOLD))
	reward.name = "ModifierReward"
	drawer.add_child(reward)
	var update := func():
		var selected := Game.selected_modifiers
		var tier := SmaChallengeModifiers.tier_for_count(selected.size())
		var factor: float = SmaChallengeModifiers.combined_mutators(selected).scoreMult
		var summary := I18n.t("mods.reward", {"factor":"%.2f" % factor,
			"tier":I18n.t("mods."+tier) if tier != "" else I18n.t("mods.none")})
		reward.text = summary if unlocked else I18n.t("mods.preview")
		if unlocked: toggle.text = I18n.t("mods.title") + ("  ×%.2f" % factor if selected.size() else "")
	for id in SmaChallengeModifiers.ids():
		var opt := SmaKit.button(I18n.t("mods."+id)+"  +%d%%" % roundi(100*SmaChallengeModifiers.MODIFIERS[id].xpBonus))
		opt.name = "Modifier_"+id
		opt.toggle_mode = true
		opt.button_pressed = id in Game.selected_modifiers
		opt.disabled = not unlocked
		SmaKit.set_small_font(opt,12)
		opt.add_theme_stylebox_override("pressed", SmaUiTheme.panel_style(Color("#123d48"),Color("#ffcb61"),5,false))
		opt.add_theme_color_override("font_pressed_color",Color("#fff2b3"))
		opt.toggled.connect(func(on: bool):
			if not unlocked: return
			if on: Game.selected_modifiers.append(id)
			else: Game.selected_modifiers.erase(id)
			Game.selected_modifiers = SmaChallengeModifiers.normalize_list(Game.selected_modifiers)
			update.call())
		drawer.add_child(opt)
		drawer.add_child(SmaKit.wrapped(I18n.t("mods."+id+".desc"),11))
	update.call()
	toggle.toggled.connect(func(open: bool):
		drawer.visible = open
		if mobile: identity.visible = not open
		presets.visible = not open
		preset_box.visible = not open and presets.button_pressed
		rules.visible = not open
		if mobile:
			var sc := _start_card.get_parent().get_parent() as ScrollContainer
			sc.set_deferred("scroll_vertical",0))


func open_start_setup() -> void:
	_switch_start(true)


func _switch_start(setup: bool) -> void:
	var title := _start_card.get_node("StartTitleView") as Control
	var form := _start_card.get_node("StartSetupView") as Control
	title.visible = not setup
	form.visible = setup
	var target := form if setup else title
	Game.sound_requested.emit("card_flip")
	if not Game.settings.reducedMotion:
		target.modulate.a = 0.4
		target.create_tween().tween_property(target,"modulate:a",1.0,0.16)
	var scroll := _start_card.get_parent().get_parent() as ScrollContainer
	scroll.scroll_vertical = 0


func _start_new_game() -> void:
	if Game.has_save():
		var dialog := ConfirmationDialog.new()
		dialog.title = I18n.t("start.replaceTitle")
		dialog.dialog_text = I18n.t("start.replaceMessage")
		dialog.ok_button_text = I18n.t("start.new_game")
		dialog.get_cancel_button().text = I18n.t("start.cancel")
		dialog.canceled.connect(dialog.queue_free)
		dialog.confirmed.connect(func():
			dialog.queue_free()
			Game.new_game_preset(_career_preset))
		add_child(dialog)
		dialog.popup_centered()
		dialog.get_cancel_button().grab_focus()
		return
	Game.new_game_preset(_career_preset)


func _continue_game() -> void:
	if Game.load_game() and _start_overlay != null:
		_start_overlay.visible = false


func _unhandled_input(event: InputEvent) -> void:
	if Game.is_cutscene_active():
		return
	var key_event := event as InputEventKey
	if key_event == null or not key_event.pressed or key_event.echo:
		return
	if not SmaWebIo.is_web() and (key_event.keycode == KEY_F11 or (
			key_event.alt_pressed and key_event.keycode in [KEY_ENTER, KEY_KP_ENTER])):
		var fullscreen: bool = Game.settings["displayMode"] == "fullscreen"
		Game.set_display_mode("windowed" if fullscreen else "fullscreen")
		get_viewport().set_input_as_handled()
		return
	var ctrl: bool = key_event.ctrl_pressed or key_event.meta_pressed
	if key_event.keycode == KEY_F1:
		_toggle_shortcuts()
		get_viewport().set_input_as_handled()
		return
	if ctrl and key_event.keycode == KEY_S:
		Game.save_game(true)
		get_viewport().set_input_as_handled()
		return
	if ctrl and key_event.keycode == KEY_K:
		open_command_palette()
		get_viewport().set_input_as_handled()
		return
	if key_event.keycode == KEY_ESCAPE and _help_dialog != null \
			and is_instance_valid(_help_dialog) and _help_dialog.visible:
		_help_dialog.hide()
		get_viewport().set_input_as_handled()
		return
	if ctrl or key_event.alt_pressed or _shortcuts_blocked():
		return
	var speeds := [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5]
	var speed_index := speeds.find(key_event.keycode)
	if speed_index >= 0:
		_on_speed(int(Game.SPEEDS[speed_index]))
		get_viewport().set_input_as_handled()
		return
	match key_event.keycode:
		KEY_SPACE:
			Game.toggle_pause()
			_update_topbar()
		KEY_N:
			Game.step_day()
			_update_topbar()
		KEY_M:
			Game.step_minute()
			_update_topbar()
		_:
			return
	get_viewport().set_input_as_handled()


func trade_shortcuts_blocked() -> bool:
	if is_instance_valid(_ceremony): return true
	if not Game.started or Game.is_fast_forwarding() or Game.is_story_paused() \
			or (Game.narrative != null and Game.narrative.is_active()) \
			or Game.opening_gap_active or Game.black_friday_active or Game.scenario_drill_active \
			or (_start_overlay != null and _start_overlay.visible) \
			or (_ff_overlay != null and _ff_overlay.visible):
		return true
	for child in get_children():
		if child is Window and child.visible:
			return true
		if (child is SmaCloseRecapDialog or child is SmaFloorActorDialog or child is SmaCommandPalette or child is SmaReportPoster) and child.is_visible_in_tree():
			return true
	return false


func _shortcuts_blocked() -> bool:
	if trade_shortcuts_blocked():
		return true
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit or focus is BaseButton or focus is HSlider:
		return true
	return false


func _toggle_shortcuts() -> void:
	if _help_dialog != null and is_instance_valid(_help_dialog):
		if _help_dialog.visible:
			_help_dialog.hide()
		else:
			_help_dialog.popup_centered()
		return
	var dialog := AcceptDialog.new()
	dialog.title = I18n.t("shortcuts.title")
	dialog.ok_button_text = I18n.t("common.close")
	var lines: Array[String] = [
		I18n.t("shortcuts.pause"),
		I18n.t("shortcuts.day"),
		I18n.t("shortcuts.minute"),
		I18n.t("shortcuts.speed"),
		I18n.t("shortcuts.save"),
		I18n.t("shortcuts.tradeSide"),
		I18n.t("shortcuts.tradeTicker"),
		I18n.t("shortcuts.tradeLimit"),
		I18n.t("shortcuts.tradeSubmit"),
		I18n.t("shortcuts.tradeCancel"),
	]
	if not SmaWebIo.is_web():
		lines.append(I18n.t("shortcuts.fullscreen"))
	lines.append_array([
		I18n.t("shortcuts.help"),
		"",
		I18n.t("shortcuts.hint"),
	])
	dialog.dialog_text = "\n".join(lines)
	dialog.min_size = Vector2i(mini(520, maxi(240, int(_layout_viewport().x) - 40)), 0)
	dialog.get_label().autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dialog.confirmed.connect(func(): dialog.queue_free())
	dialog.close_requested.connect(func(): dialog.queue_free())
	add_child(dialog)
	_help_dialog = dialog
	dialog.popup_centered()


func _sync_music_mood() -> void:
	var audio := get_node_or_null("/root/Sfx")
	if audio == null: return
	var crisis: bool = Game.black_friday_active or Game.opening_gap_active
	if not crisis and Game.started and Game.exchange != null:
		crisis = Game.exchange.state["account"]["margin"].get("call", null) != null
	var story_id: String = Game.narrative.active_id if Game.narrative else ""
	var room := _current_screen
	if room in ["dashboard", "fund"] and Game.started and Game.career.get("seasonTwo", {}).get("apexCompleted", false):
		room = "apex"
	audio.set_ambient_mood(audio.resolve_ambient(SmaUiTheme.is_pixel(), Game.started, Game.paused,
		crisis, room, Game.film_id if Game.is_cutscene_active() else story_id))
	if Game.is_cutscene_active(): return
	if story_id=="ch3_protagonist_past":
		audio.set_music_mood("pixel_prologue")
		return
	if story_id in ["s2_rival_fund_launch", "s2_sovereign_pitch", "s2_apex_summit"]:
		audio.set_music_mood("pixel_apex")
		return
	var mood := String(audio.resolve_mood(
		SmaUiTheme.is_pixel() or Game.black_friday_active, Game.started, Game.paused, crisis,
		_current_screen, _current_screen == "challenges" and not Game.active_rival_duel().is_empty(),
		bool(Game.season_two_view().get("unlocked", false))))
	audio.set_music_mood(mood)


func _on_stock_fill(trade: Dictionary) -> void:
	if _pixel_fx == null or Game.exchange == null:
		return
	if Game.is_fast_forwarding() or DisplayServer.get_name() == "headless":
		return
	var closing: bool = trade.get("action") in ["closeLong", "closeShort"]
	var realized := float(trade.get("realized", 0.0)) - float(trade.get("fee", 0.0))
	var order_id := String(trade.get("orderId", ""))
	var review: Dictionary = Game.last_stock_close_review
	if review.get("orderId") == order_id and review.get("exchangeId") == Game.exchange.get_instance_id() \
			and review.get("exitDay") == int(trade.get("day", -1)):
		realized = float(review["netPnl"])
	var key := "%d/%s" % [Game.exchange.get_instance_id(), order_id]
	var liquidations: Array = Game.exchange.state["account"]["margin"]["forcedLiquidations"]
	var forced := liquidations.any(func(entry): return entry.get("orderId") == order_id)
	if forced:
		Game.sound_requested.emit("crisis_klaxon")
		_pixel_fx.spawn_risk_pulse()
	elif closing and key != _last_peak_order:
		if realized > 0.0 and (realized >= 3000.0 or realized >= Game.get_equity() * 0.03):
			if _pixel_fx.spawn_peak_fill("profit", realized):
				_last_peak_order = key
				_play_sound("peak_profit")
				return
		elif realized < 0.0 and trade.get("exitTrigger") in ["stop", "stopLimit", "trailing"]:
			if _pixel_fx.spawn_peak_fill("shield", realized):
				_last_peak_order = key
				_play_sound("stop_shield")
				return
	_play_sound("fill")
	_pixel_fx.spawn_trade_fill(trade)


func _play_sound(sound: String) -> void:
	var audio := get_node_or_null("/root/Sfx")
	if audio != null and audio.has_method("play"):
		audio.play(sound)


func show_headline(payload: Dictionary) -> void:
	if _headline_banner == null or payload.is_empty():
		return
	if _start_overlay != null and _start_overlay.visible:
		return
	if Game.opening_gap_active or Game.black_friday_active or Game.scenario_drill_active:
		return
	if payload.get("titleKey") == "headline.fundBearWave.title" and _pixel_fx != null:
		_pixel_fx.spawn_risk_pulse()
	var vw := size.x if size.x > 100.0 else float(_layout_viewport().x)
	_headline_banner.show_headline(payload, vw)
	var audio := get_node_or_null("/root/Sfx")
	if audio != null:
		var cue := String(payload.get("sound", ""))
		if cue == "":
			cue = audio.headline_sound(String(payload.get("tone", "milestone")))
		_play_sound(cue)


func _clear_toasts() -> void:
	_toast_queue.clear()
	_recent_toasts.clear()
	_active_toast = ""
	_toast_overflow = 0
	_toast_elapsed = 0.0
	set_process(false)
	if _toast_panel != null:
		_toast_panel.hide()
		_reserve_toast_space(0.0)
	if is_instance_valid(_toast_history):
		_toast_history.hide()
		_toast_history.queue_free()
		_toast_history = null


func show_toast(message: String) -> void:
	if _toast_panel == null or message.strip_edges().is_empty() or Game.is_jumping_to_event():
		return
	if message == _active_toast or _toast_queue.has(message):
		return
	if _toast_overflow > 0 and _recent_toasts.has(message):
		return
	_recent_toasts.append(message)
	if _recent_toasts.size() > TOAST_HISTORY_LIMIT:
		_recent_toasts.pop_front()
	if _toast_queue.size() < TOAST_QUEUE_LIMIT and _toast_overflow == 0:
		_toast_queue.append(message)
	else:
		_toast_overflow += 1
	if _active_toast.is_empty():
		_show_next_toast()


func _show_next_toast() -> void:
	_active_toast = ""
	if not _toast_queue.is_empty():
		_active_toast = _toast_queue.pop_front()
	elif _toast_overflow > 0:
		_active_toast = I18n.t("toast.moreUpdates", {"count": _toast_overflow})
		_toast_overflow = 0
	_toast_elapsed = 0.0
	_toast_panel.modulate = Color.WHITE
	set_process(not _active_toast.is_empty())
	_layout_active_toast()


func _gap_feedback(stage: int, exceeded: bool) -> void:
	match stage:
		SmaOpeningGap.Stage.OPEN:
			Game.sound_requested.emit("market_open_bell")
		SmaOpeningGap.Stage.INTRADAY:
			Game.sound_requested.emit("crisis_klaxon")
			if exceeded and _pixel_fx: _pixel_fx.spawn_risk_pulse()
		SmaOpeningGap.Stage.CLOSED:
			Game.sound_requested.emit("stamp_slam")
			var seal := _screens.opening_gap.find_child("GapSeal",true,false) as Control
			if seal: SmaPixelFx.slam(seal, "C" if exceeded else "A", false)


func _queue_ceremony(kind: String, payload: Dictionary) -> void:
	if DisplayServer.get_name() == "headless" or Game._fast_forward_active or Game.sandbox_mode: return
	_ceremonies.append({"kind":kind,"payload":payload})


func _present_ceremony() -> void:
	if trade_shortcuts_blocked() or Game.is_cutscene_active() or Game._fast_forward_active: return
	for child in get_children():
		if child is Control and child.visible and child.z_index >= 40 and child.mouse_filter == MOUSE_FILTER_STOP:
			return
	var item: Dictionary = _ceremonies.pop_front()
	_ceremony = SmaMilestoneCeremonyDialog.open_on(self, item.kind, item.payload)


func _process(delta: float) -> void:
	if not _ceremonies.is_empty(): _present_ceremony()
	if _active_toast.is_empty() or Game.is_fast_forwarding():
		return
	_toast_elapsed += delta
	var hold := 1.8 if not _toast_queue.is_empty() or _toast_overflow > 0 else 2.6
	var fade := 0.0 if bool(Game.settings.get("reducedMotion", false)) else 0.35
	if _toast_elapsed >= hold + fade:
		_show_next_toast()
	elif fade > 0.0:
		_toast_panel.modulate.a = 1.0 - clampf((_toast_elapsed - hold) / fade, 0.0, 1.0)


func _reserve_toast_space(height: float) -> void:
	# Reward notifications can outlive a story and cover the next gallery or inspection action.
	for id in ["story", "quant"]:
		if _screens.has(id):
			_screens[id].offset_bottom = -height


func _layout_active_toast() -> void:
	if _toast_panel == null:
		return
	_toast_panel.visible = not _active_toast.is_empty() and not Game.is_fast_forwarding()
	if not _toast_panel.visible:
		_reserve_toast_space(0.0)
		return
	var paragraph := TextParagraph.new()
	paragraph.width = clampf(size.x - 48.0, 1.0, 580.0)
	paragraph.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	paragraph.add_string(_active_toast, _toast_label.get_theme_font("font"), _toast_label.get_theme_font_size("font_size"))
	var lines := PackedStringArray()
	for index in paragraph.get_line_count():
		var span := paragraph.get_line_range(index)
		lines.append(_active_toast.substr(span.x, span.y - span.x).strip_edges())
	_toast_label.text = "\n".join(lines)
	_toast_panel.reset_size()
	_toast_panel.position = Vector2(size.x * 0.5 - _toast_panel.size.x * 0.5,
		size.y - maxf(76.0, _toast_panel.size.y + 18.0))
	_reserve_toast_space(size.y - _toast_panel.position.y)
	if _current_screen=="trade" and Game.active_trade_book!="personal" and size.x<MOBILE_WIDTH:
		_toast_panel.position.y = 6


func _open_toast_history() -> void:
	if is_instance_valid(_toast_history):
		return
	var dialog := AcceptDialog.new()
	dialog.name = "ToastHistory"
	dialog.title = I18n.t("toast.historyTitle")
	dialog.ok_button_text = I18n.t("common.close")
	var dialog_theme := theme.duplicate() as Theme
	dialog_theme.set_stylebox("panel", "AcceptDialog",
		SmaUiTheme.panel_style(SmaUiTheme.PANEL, SmaUiTheme.BORDER, 12, false))
	dialog.theme = dialog_theme
	var display := _layout_viewport()
	var close_button := dialog.get_ok_button()
	SmaKit.set_small_font(close_button, 12)
	SmaUiTheme.apply_arcade_button(close_button)
	if display.x < MOBILE_WIDTH:
		close_button.custom_minimum_size.y = 36.0
	var width := clampi(display.x - 40, 1, 480)
	if _recent_toasts.is_empty():
		dialog.dialog_text = I18n.t("toast.historyEmpty")
		dialog.get_label().autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	else:
		var history_height := minf(_recent_toasts.size() * 28.0, minf(240.0, display.y * 0.45))
		var scroll := SmaKit.scroll(history_height)
		var rows := SmaKit.vbox(8)
		rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for index in range(_recent_toasts.size() - 1, -1, -1):
			var entry := SmaKit.label(_recent_toasts[index], 12)
			entry.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			rows.add_child(entry)
		scroll.add_child(rows)
		dialog.add_child(scroll)
	dialog.confirmed.connect(dialog.queue_free)
	dialog.close_requested.connect(dialog.queue_free)
	add_child(dialog)
	_toast_history = dialog
	dialog.popup_centered(Vector2i(width, 0))
