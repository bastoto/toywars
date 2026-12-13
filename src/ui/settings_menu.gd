class_name SettingsMenu
extends Control
## The full settings screen (main menu and pause menu). Tabs: Display, Graphics, Audio, Controls,
## Gameplay, Accessibility, Language. Gamepad / keyboard / mouse:
##   up/down rows · left/right change · A/Enter activate · LB/RB or Q/E tabs · B/Esc back.
## Changes preview live (volume, brightness, FOV, graphics...). Apply saves them; window mode /
## monitor / resolution are applied on Apply with a 15 s "Keep these display settings?" check.
## Revert restores the values from when the screen opened (or the last Apply).

signal closed

const TABS := ["Display", "Graphics", "Audio", "Controls", "Gameplay", "Accessibility", "Language"]
const TAB_KEYS := {
	"Display": ["window_mode", "monitor", "resolution", "vsync", "max_fps", "render_scale", "upscaler", "fsr_sharpness",
		"brightness", "gamma", "fov", "ui_scale", "show_fps"],
	"Graphics": ["gfx_preset", "quality", "shadow_quality", "shadow_atlas_size", "sdfgi", "ssao", "ssil", "volumetric_fog", "glow", "decals",
		"particle_density", "msaa", "post_aa", "anisotropic", "gpu_index", "gpu_name", "rendering_driver", "rendering_method"],
	"Audio": ["master_volume", "music_volume", "sfx_volume", "voice_volume", "chatter", "ambience_volume", "radio_volume", "radio_auto",
		"output_device", "mute_unfocused"],
	"Controls": ["mouse_sensitivity", "pad_look_speed", "invert_y", "deadzone", "vibration", "sprint_toggle", "default_fps",
		"pad_prompts", "bindings"],
	"Gameplay": ["player_name", "crosshair_style", "crosshair_color", "crosshair_size", "hud_scale", "kill_feed", "hit_markers", "button_hints"],
	"Accessibility": ["colorblind", "screen_shake", "reduced_flashing", "large_text"],
	"Language": ["language"],
}
const RESOLUTIONS := [Vector2i(1280, 720), Vector2i(1280, 800), Vector2i(1366, 768), Vector2i(1440, 900), Vector2i(1600, 900),
	Vector2i(1680, 1050), Vector2i(1920, 1080), Vector2i(1920, 1200), Vector2i(2560, 1080), Vector2i(2560, 1440),
	Vector2i(3440, 1440), Vector2i(3840, 2160)]
const NAME_IDEAS := ["Sarge", "Rookie", "Ace", "Captain Crayon", "Major Mayhem", "Private Pudding", "Bolt", "Rocket",
	"Ziggy", "Nova", "Pixel", "Buttons", "Dash", "Gizmo"]
const MOUSE_UNIT := 0.0004     ## mouse slider 1.0 = 0.0004 rad per pixel (default 5.5)

var in_game := false
var input_filter: Callable       ## split-screen pause: only the pausing player's device drives the menu
var start_tab := 0
var _tab := 0
var _snapshot := {}
var _display_applied := {}
var _tab_buttons: Array[Button] = []
var _body: VBoxContainer
var _scroll: ScrollContainer
var _desc_title: Label
var _desc_text: Label
var _desc_note: Label
var _desc_extra: Control
var _status: Label
var _rows := {}
var _hints: HintBar
var _gpu_row: Selector
var _gpu_wait := 0.0
var _capture: Control
var _restart_row: ActionRow
var _panel: PanelContainer
var _focus_index := -1
var _busy := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	_snapshot = Settings.snapshot()
	_display_applied = _display_values()
	_tab = start_tab
	_build()
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.18)


func _display_values() -> Dictionary:
	return {"window_mode": Settings.window_mode, "monitor": Settings.monitor, "resolution": Settings.resolution}


func _build() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_rows.clear()
	_tab_buttons.clear()
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.02, 0.08, 0.55 if in_game else 0.35)
	dim.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	dim.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(dim)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 44)
	for side in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 26)
	margin.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(margin)
	_panel = PanelContainer.new()
	var psb := UiTheme.panel_box(0.95)
	psb.content_margin_left = 28
	psb.content_margin_right = 28
	psb.content_margin_top = 16
	psb.content_margin_bottom = 14
	_panel.add_theme_stylebox_override("panel", psb)
	margin.add_child(_panel)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	_panel.add_child(root)
	# header: title + status
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 16)
	root.add_child(head)
	var title := UiTheme.label(40, HORIZONTAL_ALIGNMENT_LEFT, 8)
	title.text = "SETTINGS"
	title.add_theme_color_override("font_color", UiTheme.YELLOW)
	head.add_child(title)
	_status = UiTheme.label(18, HORIZONTAL_ALIGNMENT_RIGHT, 4, true)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_status.add_theme_color_override("font_color", UiTheme.DIM)
	head.add_child(_status)
	# tab strip
	var strip := HBoxContainer.new()
	strip.alignment = BoxContainer.ALIGNMENT_CENTER
	strip.add_theme_constant_override("separation", 6)
	root.add_child(strip)
	var lb := _tab_glyphs(true)
	strip.add_child(lb)
	for i in TABS.size():
		var b := Button.new()
		b.text = TABS[i]
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0, 40)
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var idx := i
		b.pressed.connect(func() -> void: _switch_tab(idx))
		strip.add_child(b)
		_tab_buttons.append(b)
	strip.add_child(_tab_glyphs(false))
	_style_tabs()
	# body: rows + description
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 18)
	root.add_child(body)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	body.add_child(_scroll)
	var pad := MarginContainer.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.add_theme_constant_override("margin_left", 16)
	pad.add_theme_constant_override("margin_right", 22)
	pad.add_theme_constant_override("margin_top", 6)
	pad.add_theme_constant_override("margin_bottom", 6)
	_scroll.add_child(pad)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 7)
	pad.add_child(_body)
	var desc := PanelContainer.new()
	desc.custom_minimum_size.x = 300
	desc.add_theme_stylebox_override("panel", UiTheme.box(Color(0.05, 0.03, 0.12, 0.55), 20, 2, Color(1, 1, 1, 0.12), Vector2(18, 14)))
	body.add_child(desc)
	var dv := VBoxContainer.new()
	dv.add_theme_constant_override("separation", 10)
	desc.add_child(dv)
	_desc_title = UiTheme.label(25, HORIZONTAL_ALIGNMENT_LEFT, 5)
	_desc_title.add_theme_color_override("font_color", UiTheme.YELLOW)
	_desc_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dv.add_child(_desc_title)
	_desc_text = UiTheme.para(18, UiTheme.CREAM)
	dv.add_child(_desc_text)
	_desc_note = UiTheme.para(16, UiTheme.ORANGE)
	dv.add_child(_desc_note)
	_desc_extra = VBoxContainer.new()
	_desc_extra.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dv.add_child(_desc_extra)
	# footer
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 12)
	root.add_child(foot)
	_hints = HintBar.make([HintBar.change(), HintBar.tabs(), HintBar.back()], 26)
	_hints.alignment = BoxContainer.ALIGNMENT_BEGIN
	_hints.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(_hints)
	var reset := MenuButtons.small_button("Reset tab", UiTheme.PINK, 150)
	reset.pressed.connect(_on_reset)
	foot.add_child(reset)
	var revert := MenuButtons.small_button("Revert", UiTheme.LILAC, 130)
	revert.pressed.connect(_on_revert)
	foot.add_child(revert)
	var apply := MenuButtons.small_button("Apply", UiTheme.GREEN, 150)
	apply.name = "Apply"
	apply.pressed.connect(_on_apply)
	foot.add_child(apply)
	var back := MenuButtons.small_button("Back", UiTheme.YELLOW, 130)
	back.name = "Back"
	back.pressed.connect(_on_back)
	foot.add_child(back)
	_fill_tab()


func _tab_glyphs(left: bool) -> Control:
	var hb := HBoxContainer.new()
	hb.mouse_filter = MOUSE_FILTER_IGNORE
	var g := InputGlyph.make("b:%d" % (JOY_BUTTON_LEFT_SHOULDER if left else JOY_BUTTON_RIGHT_SHOULDER), "", 28)
	var k := InputGlyph.make("k:%d" % (KEY_Q if left else KEY_E), "", 28)
	hb.add_child(g)
	hb.add_child(k)
	var upd := func(_p := false) -> void:
		g.visible = Settings.last_input_pad
		k.visible = not Settings.last_input_pad
		g.set_code(g.code, Settings.pad_style())
	upd.call()
	Settings.input_device_changed.connect(upd)
	return hb


func _style_tabs() -> void:
	for i in _tab_buttons.size():
		var b := _tab_buttons[i]
		var sel := i == _tab
		UiTheme.style_button(b, UiTheme.YELLOW if sel else Color(1, 1, 1, 0.1), 20, UiTheme.INK if sel else UiTheme.CREAM)
		if not sel:
			for st in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
				var sb := UiTheme.box(Color(1, 1, 1, 0.08 if st == "normal" else 0.18), 16, 0, Color.WHITE, Vector2(16, 4))
				b.add_theme_stylebox_override(st, sb)
		else:
			for st in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
				var sb := UiTheme.box(UiTheme.YELLOW, 16, 0, Color.WHITE, Vector2(16, 4))
				sb.border_width_bottom = 4
				sb.border_color = UiTheme.YELLOW.darkened(0.3)
				b.add_theme_stylebox_override(st, sb)


func _switch_tab(i: int) -> void:
	var n := posmod(i, TABS.size())
	if n == _tab:
		return
	_tab = n
	_focus_index = -1
	UiTheme.sound("ui_move", -6.0)
	_style_tabs()
	MenuButtons.pop(_tab_buttons[_tab], 0.1)
	_fill_tab()


func _fill_tab() -> void:
	for c in _body.get_children():
		_body.remove_child(c)
		c.queue_free()
	_rows.clear()
	_gpu_row = null
	_restart_row = null
	for c in _desc_extra.get_children():
		c.queue_free()
	match TABS[_tab]:
		"Display": _tab_display()
		"Graphics": _tab_graphics()
		"Audio": _tab_audio()
		"Controls": _tab_controls()
		"Gameplay": _tab_gameplay()
		"Accessibility": _tab_accessibility()
		"Language": _tab_language()
	_refresh_states()
	_update_status()
	_scroll.scroll_vertical = 0
	var rows := _focusables()
	var fi := clampi(_focus_index, 0, rows.size() - 1) if _focus_index >= 0 else 0
	_focus_index = -1
	if rows.size() > 0:
		(rows[fi] as Control).grab_focus.call_deferred()


func _focusables() -> Array:
	var out: Array = []
	for c in _body.get_children():
		if c is SettingRow:
			out.append(c)
	return out


# --- row factories --------------------------------------------------------------------------------------

func _add(row: SettingRow, key: String, desc: String) -> SettingRow:
	row.desc = desc
	if not (row is BindRow):
		row.title_width = 250.0
	if key in Settings.RESTART_KEYS:
		row.badge = "restart"
	elif key in Settings.NEXT_MATCH_KEYS:
		row.badge = "next"
	row.row_focused.connect(_on_row_focused)
	_body.add_child(row)
	if key != "":
		_rows[key] = row
	return row


func _sel(key: String, t: String, opts: Array, vals: Array, desc: String, apply := true, vw := 230.0) -> Selector:
	var s := Selector.make(t, opts, vals, Selector.closest(vals, Settings.get(key)))
	s.value_width = vw
	_add(s, key, desc)
	s.changed.connect(func(_i: int) -> void: _set_opt(key, s.value(), apply))
	return s


func _toggle(key: String, t: String, desc: String) -> Selector:
	var s := Selector.toggle(t, bool(Settings.get(key)))
	s.value_width = 230.0
	_add(s, key, desc)
	s.changed.connect(func(_i: int) -> void: _set_opt(key, s.value()))
	return s


func _slider(key: String, t: String, lo: float, hi: float, st: float, desc: String, fmt: Callable, to_ui := Callable(), from_ui := Callable()) -> SliderRow:
	var v := float(Settings.get(key))
	var s := SliderRow.make(t, lo, hi, st, to_ui.call(v) if to_ui.is_valid() else v, fmt)
	_add(s, key, desc)
	s.changed.connect(func(x: float) -> void: _set_opt(key, from_ui.call(x) if from_ui.is_valid() else x))
	return s


func _header(t: String) -> void:
	var l := UiTheme.label(20, HORIZONTAL_ALIGNMENT_LEFT, 4)
	l.text = t
	l.add_theme_color_override("font_color", UiTheme.TEAL)
	var hb := VBoxContainer.new()
	hb.add_theme_constant_override("separation", 2)
	var sp := Control.new()
	sp.custom_minimum_size.y = 8
	hb.add_child(sp)
	hb.add_child(l)
	var line := ColorRect.new()
	line.color = Color(1, 1, 1, 0.15)
	line.custom_minimum_size.y = 2
	hb.add_child(line)
	_body.add_child(hb)


func _set_opt(key: String, v: Variant, live := true) -> void:
	Settings.set(key, v)
	if live:
		Settings.apply_live(key)
	_refresh_states()
	_update_status()


static func _pct(v: float) -> String:
	return "%d%%" % roundi(v * 100.0)


# --- tabs ----------------------------------------------------------------------------------------------------

func _tab_display() -> void:
	_sel("window_mode", "Window mode", ["Windowed", "Borderless window", "Fullscreen", "Exclusive fullscreen"], [0, 1, 2, 3],
		"Windowed: a normal window.\nBorderless window: no frame, sized to the resolution below.\nFullscreen: covers the whole screen at its own resolution.\nExclusive fullscreen: same, with lower latency and variable refresh rate support.", false)
	var screens: Array = ["Current screen"]
	var svals: Array = [-1]
	for i in DisplayServer.get_screen_count():
		var ss := DisplayServer.screen_get_size(i)
		screens.append(tr("Screen %d") % (i + 1) + "  (%dx%d)" % [ss.x, ss.y])
		svals.append(i)
	_sel("monitor", "Monitor", screens, svals, "Which screen the game opens on.", false)
	var screen: int = Settings.window_plan().screen
	var ss := DisplayServer.screen_get_size(screen)
	var res: Array = []
	for r in RESOLUTIONS:
		if ss.x <= 0 or (r.x <= ss.x and r.y <= ss.y):
			res.append(r)
	if ss.x > 0 and not ss in res:
		res.append(ss)
	if not Settings.resolution in res:
		res.append(Settings.resolution)
	res.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x * a.y < b.x * b.y)
	_sel("resolution", "Resolution", res.map(func(r: Vector2i) -> String: return "%d x %d" % [r.x, r.y]), res,
		"Window size in windowed modes. Fullscreen always uses the screen's own resolution: lower Render scale instead to gain speed.", false)
	_sel("vsync", "V-Sync", ["Off", "On", "Adaptive", "Mailbox"], [0, 1, 2, 3],
		"Syncs frames to the screen to stop tearing.\nOn: smooth, slightly more input lag.\nAdaptive: tears only when the game can't keep up.\nMailbox: low lag without tearing (triple buffering).\nOff: lowest lag, may tear.")
	var fps_vals := [0, 30, 60, 75, 90, 120, 144, 165, 240]
	_sel("max_fps", "Max FPS", fps_vals.map(func(f: int) -> String: return tr("Unlimited") if f == 0 else str(f)), fps_vals,
		"Caps the frame rate to save power and heat (useful on laptops). Unlimited lets V-Sync decide.")
	var scales := [0.5, 0.58, 0.67, 0.75, 0.83, 1.0, 1.25, 1.5]
	_sel("render_scale", "Render scale", scales.map(func(s: float) -> String: return _pct(s)), scales,
		"Resolution of the 3D world relative to the window. Lower = faster but softer (use FSR to keep it sharp). Above 100% supersamples for extra crispness on strong GPUs.")
	_sel("upscaler", "Upscaler", ["Bilinear", "FSR 1.0", "FSR 2.2"], [0, 1, 2],
		"How a lowered render scale is stretched back to the screen.\nBilinear: simple and soft.\nFSR 1.0: sharpened spatial upscale.\nFSR 2.2: temporal upscale with its own anti-aliasing (replaces TAA), best at 58-77%.")
	_slider("fsr_sharpness", "FSR sharpness", 0.0, 2.0, 0.1,
		"Sharpening for the FSR upscalers. 0 = sharpest, 2 = softest.", func(v: float) -> String: return "%.1f" % v)
	_slider("brightness", "Brightness", 0.6, 1.4, 0.05, "Overall image brightness of the 3D world.", _pct)
	_slider("gamma", "Gamma", 0.7, 1.4, 0.05, "Brightens or darkens the mid-tones (shadows under the bed!) without washing out the highlights.",
		func(v: float) -> String: return "%.2f" % v)
	_slider("fov", "Field of view", 60.0, 100.0, 1.0, "How wide the camera sees (vertical degrees). Wider shows more of the room; narrower feels closer.",
		func(v: float) -> String: return "%d°" % roundi(v))
	var uis := [0.75, 0.85, 1.0, 1.15, 1.25, 1.5]
	_sel("ui_scale", "Interface scale", uis.map(func(s: float) -> String: return _pct(s)), uis, "Size of menus and the HUD.")
	_toggle("show_fps", "Show FPS counter", "Frame rate and frame time in the top-left corner.")


func _tab_graphics() -> void:
	var p := Selector.make("Quality preset", ["Low (Switch)", "Medium", "High", "Ultra", "Custom"], [0, 1, 2, 3, 4], Settings.detect_preset())
	p.value_width = 230.0
	_add(p, "gfx_preset", "Sets every option below at once.
Low: the Nintendo Switch profile, for weak or integrated GPUs.
Medium: no global illumination or fog.
High: the full look.
Ultra: sharper shadows, stronger AO and 4x MSAA for powerful GPUs.")
	p.changed.connect(func(_i: int) -> void:
		var v: int = p.value()
		if v < 4:
			Settings.apply_preset(v)
			_focus_index = 0
			_fill_tab()
			_update_status()
		else:
			Settings.gfx_preset = Settings.detect_preset()
			p.set_index(Settings.gfx_preset))
	_sel("quality", "World detail", ["Low", "Medium", "High"], [0, 1, 2],
		"Detail of the room and effects: decorations, dust motes, debris pieces and how many effects can play at once.")
	_sel("shadow_quality", "Shadows", ["Low", "Medium", "High", "Ultra"], [0, 1, 2, 3],
		"Resolution and softness of shadows. High adds more shadow detail near the camera; Ultra uses a 4x bigger shadow map and smoother edges.")
	_sel("shadow_atlas_size", "Sun shadow map", ["Automatic", "2048", "4096", "8192"], [0, 2048, 4096, 8192],
		"Size of the sunlight's shadow map. Automatic follows Shadows (2048 on Low, 4096 on Medium and High, 8192 on Ultra). Bigger is sharper but uses more video memory: 8 MB, 32 MB, 128 MB.")
	_toggle("sdfgi", "Global illumination", "Light bouncing around the room (SDFGI): warm sunlight spilling onto walls and under furniture. The most expensive effect.")
	_sel("ssao", "Ambient occlusion", ["Off", "Low", "Medium", "High"], [0, 1, 2, 3], "Soft contact shadows in corners and under toys (SSAO).")
	_sel("ssil", "Indirect light", ["Off", "Low", "Medium", "High"], [0, 1, 2, 3], "Coloured light bounced from nearby surfaces (SSIL).")
	_toggle("volumetric_fog", "Volumetric light", "Sunbeams through the window and a light haze in the air.")
	_toggle("glow", "Glow", "Bloom around bright lights, explosions and glowing objectives.")
	_toggle("decals", "Decals", "Scuffs, stickers and scorch marks on the floor and walls.")
	_sel("particle_density", "Particles", ["Low", "Medium", "High"], [0.5, 0.75, 1.0], "How many sparks, smoke puffs and splinters effects spawn.")
	_sel("msaa", "Anti-aliasing (MSAA)", ["Off", "2x", "4x", "8x"], [0, 1, 2, 3], "Smooths the edges of objects. Costs more at higher resolutions.")
	_sel("post_aa", "Post-process AA", ["Off", "FXAA", "SMAA", "TAA"], [0, 1, 2, 3],
		"Smooths remaining jaggies.\nFXAA: fastest, slightly blurry.\nSMAA: sharper.\nTAA: best on thin details and shimmering, can ghost a little.")
	_sel("anisotropic", "Texture filtering", ["Bilinear", "2x", "4x", "8x", "16x"], [0, 1, 2, 3, 4], "Keeps floor and wall textures sharp at grazing angles (anisotropic filtering).")
	_header("Graphics card")
	var cur := GpuInfo.current()
	var info := UiTheme.para(17, UiTheme.CREAM)
	info.text = "%s\n%s: %s  ·  %s\n%s: %s\n%s: %s\n%s: %s" % [cur.name, tr("Vendor"), cur.vendor, tr(cur.type), tr("Graphics API"), cur.api,
		tr("Driver"), cur.driver, tr("Renderer"), cur.method]
	info.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	var ibox := PanelContainer.new()
	ibox.add_theme_stylebox_override("panel", UiTheme.box(Color(1, 1, 1, 0.06), 14, 0, Color.WHITE, Vector2(14, 8)))
	ibox.add_child(info)
	_body.add_child(ibox)
	_gpu_row = _sel("gpu_index", "GPU", ["Automatic (best GPU)"], [-1],
		"Which graphics card runs the game on PCs with two GPUs (for example a laptop's integrated chip plus a dedicated card). Automatic picks the dedicated card. Needs a restart.", true, 280.0)
	_gpu_row.changed.connect(func(_i: int) -> void:
		var list: Variant = GpuInfo.cached(Settings.rendering_driver)
		Settings.gpu_name = ""
		if list is Array:
			for g: Dictionary in list:
				if g.index == Settings.gpu_index:
					Settings.gpu_name = g.name
		_update_status())
	_populate_gpus()
	var drv := _sel("rendering_driver", "Graphics API", ["Vulkan (default)", "Direct3D 12"], ["", "d3d12"],
		"Vulkan is the default. Try Direct3D 12 if your driver has trouble with Vulkan. On some PCs only Direct3D 12 can see both GPUs. Needs a restart.", false)
	drv.changed.connect(func(_i: int) -> void:
		Settings.gpu_index = -1
		Settings.gpu_name = ""
		_gpu_row.set_options(["Automatic (best GPU)"], [-1])
		_populate_gpus())
	_sel("rendering_method", "Renderer", ["Forward+ (best looking)", "Mobile (fastest)"], ["", "mobile"],
		"Forward+ has every effect. Mobile is the lightweight renderer used for the Switch profile: much faster on weak GPUs, without global illumination, fog, SSAO or SSIL. Needs a restart.", false)
	_restart_row = ActionRow.make("Restart to use the new GPU / renderer", "Restart now", UiTheme.ORANGE)
	_add(_restart_row, "", "Saves your settings and restarts the game with the chosen graphics card, API and renderer.")
	_restart_row.pressed.connect(func() -> void:
		var d := ToyDialog.ask(self, "Restart now?", "Your settings will be saved and the game will restart.", ["Restart", "Not now"], [UiTheme.ORANGE, UiTheme.LILAC], 1)
		d.device_filter = input_filter
		d.chosen.connect(func(i: int) -> void:
			if i == 0:
				_commit()
				Settings.restart_game()))


func _populate_gpus() -> void:
	GpuInfo.refresh(Settings.rendering_driver)
	_gpu_wait = 6.0
	_poll_gpus()


func _poll_gpus() -> void:
	if _gpu_row == null:
		return
	var list: Variant = GpuInfo.cached(Settings.rendering_driver)
	if list == null:
		_gpu_row.set_options([tr("Automatic (best GPU)") + "  …"], [-1])
		return
	_gpu_wait = 0.0
	var opts: Array = ["Automatic (best GPU)"]
	var vals: Array = [-1]
	for g: Dictionary in list:
		opts.append("#%d  %s" % [g.index, g.name])
		vals.append(g.index)
	if Settings.gpu_index >= 0 and not Settings.gpu_index in vals:
		opts.append("#%d  %s" % [Settings.gpu_index, Settings.gpu_name if Settings.gpu_name != "" else "?"])
		vals.append(Settings.gpu_index)
	_gpu_row.set_options(opts, vals, false)
	_gpu_row.set_index(maxi(vals.find(Settings.gpu_index), 0))


func _tab_audio() -> void:
	_slider("master_volume", "Master volume", 0.0, 1.0, 0.05, "Volume of everything.", _pct)
	_slider("music_volume", "Music", 0.0, 1.0, 0.05, "Menu and battle music.", _pct)
	_slider("sfx_volume", "Sound effects", 0.0, 1.0, 0.05, "Weapons, engines, explosions, footsteps and menu clicks.", _pct)
	_slider("voice_volume", "Voices", 0.0, 1.0, 0.05, "Story dialogue, the characters' chatter and the announcer (\"Fight!\", \"You win!\").", _pct)
	_sel("chatter", "Character chatter", ["Full", "Less", "Off"], [0, 1, 2], "What the toys and soldiers say while you play: kills, hits, idle jokes... Less keeps the big moments only.")
	_slider("ambience_volume", "Ambience", 0.0, 1.0, 0.05, "Room sounds: birds outside, ticking clocks, humming fridges, crackling fires.", _pct)
	_slider("radio_volume", "Radio", 0.0, 1.0, 0.05, "The car radio in vehicles (RC truck, plane, tank): five stations of toy-world music, DJs and ads.", _pct)
	_toggle("radio_auto", "Radio in vehicles", "Whether the radio is playing when you get into a vehicle. While driving, turn it on or off and change station with the radio buttons (Controls: T, comma / period or the mouse wheel; gamepad D-pad).")
	var devs: Array = AudioServer.get_output_device_list() if DisplayServer.get_name() != "headless" else ["Default"]
	if not "Default" in devs:
		devs.push_front("Default")
	if not Settings.output_device in devs:
		devs.append(Settings.output_device)
	var shown: Array = devs.map(func(d: String) -> String: return tr("System default") if d == "Default" else d)
	_sel("output_device", "Output device", shown, devs, "Speakers or headphones to play the game's sound on. System default follows Windows.", true, 280.0)
	_toggle("mute_unfocused", "Mute in background", "Silence the game while its window isn't focused.")


func _tab_controls() -> void:
	_slider("mouse_sensitivity", "Mouse sensitivity", 0.5, 12.0, 0.1, "How fast the camera turns with the mouse.",
		func(v: float) -> String: return "%.1f" % v, func(v: float) -> float: return v / MOUSE_UNIT, func(v: float) -> float: return v * MOUSE_UNIT)
	_slider("pad_look_speed", "Stick look speed", 1.5, 7.0, 0.1, "How fast the camera turns with the right stick at full tilt.",
		func(v: float) -> String: return "%.1f" % v)
	_toggle("invert_y", "Invert look up/down", "Pushing up looks down, like a plane's control stick. Mouse and sticks.")
	_slider("deadzone", "Stick dead zone", 0.05, 0.4, 0.01, "Ignores small stick movements so a worn stick doesn't drift. Raise it if the camera creeps on its own.", _pct)
	_toggle("vibration", "Vibration", "Controller rumble when you get hit or knocked out.")
	_sel("sprint_toggle", "Sprint / boost", ["Hold", "Toggle"], [false, true], "Hold: sprint while the button is held.\nToggle: press once to start, again (or stop moving) to stop.")
	_sel("default_fps", "Default camera", ["Third person", "First person"], [false, true], "The view you start each life in. Switch any time with the camera button.")
	_sel("pad_prompts", "Button prompts", ["Automatic", "Xbox style", "PlayStation style", "Nintendo style"], ["auto", "xbox", "ps", "nintendo"],
		"Which controller buttons are shown in hints. Automatic follows the controller you use.")
	_header("Bindings")
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 10)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(sp)
	for t in ["Keyboard / mouse", "Gamepad"]:
		var l := UiTheme.label(16, HORIZONTAL_ALIGNMENT_CENTER, 3)
		l.text = t
		l.custom_minimum_size.x = 2 * BindRow.SLOT_W + 6
		l.add_theme_color_override("font_color", UiTheme.DIM)
		cols.add_child(l)
	_body.add_child(cols)
	for a in Bindings.ACTIONS:
		var r := BindRow.new()
		r.action = a
		r.title = Bindings.LABELS[a]
		r.name = "Bind_" + a
		r.menu = self
		var d := tr("Left/right picks a slot, %s rebinds it, %s clears it. Each action has two keyboard/mouse and two gamepad slots.") % ["A / Enter", "X / Delete"]
		_add(r, "", d if a not in Bindings.LOCKED else "Always Esc / Start so the pause menu can't get lost.")
	var reset := ActionRow.make("Reset all bindings", "Reset", UiTheme.PINK)
	_add(reset, "", "Puts every key and button back to the defaults.")
	reset.pressed.connect(func() -> void:
		Settings.bindings = Bindings.defaults()
		Settings.apply_live("bindings")
		_status_flash("Bindings reset to defaults.")
		_focus_index = _focusables().size() - 1
		_fill_tab())


func _tab_gameplay() -> void:
	var nr := NameRow.new()
	nr.title = "Player name"
	nr.menu = self
	_add(nr, "player_name", "Your name in matches and online. Left/right picks a fun one; A / Enter types your own.")
	_sel("crosshair_style", "Crosshair", ["Cross + dot", "Cross", "Dot", "Circle", "Chevron"], [0, 1, 2, 3, 4], "Shape of the aiming reticle.")
	var cc := Selector.make("Crosshair colour", Settings.CROSSHAIR_COLOR_NAMES, range(Settings.CROSSHAIR_COLORS.size()), Settings.crosshair_color)
	cc.swatches = Settings.CROSSHAIR_COLORS
	cc.value_width = 230.0
	_add(cc, "crosshair_color", "Colour of the aiming reticle. Pick one that stands out against the room.")
	cc.changed.connect(func(_i: int) -> void: _set_opt("crosshair_color", cc.value()))
	_slider("crosshair_size", "Crosshair size", 0.5, 2.0, 0.1, "Size of the aiming reticle.", _pct)
	_slider("hud_scale", "HUD size", 0.75, 1.3, 0.05, "Size of the health, ammo and score displays during a match.", _pct)
	_toggle("kill_feed", "Knock-out feed", "Messages in the top-right corner when someone is knocked out, a toy is wrecked or a flag moves.")
	_toggle("hit_markers", "Hit markers", "A red X on the crosshair when your shot lands.")
	_toggle("button_hints", "On-screen button hints", "Prompts like \"[Y] Take over the RC Tank\".")


func _tab_accessibility() -> void:
	var cb := _sel("colorblind", "Colour-blind teams", ["Off", "Deuteranopia / Protanopia", "Tritanopia"], [0, 1, 2],
		"Team colours that stay easy to tell apart.\nOff: green vs orange.\nDeuteranopia / Protanopia: blue vs amber.\nTritanopia: teal vs raspberry.", true, 280.0)
	_slider("screen_shake", "Screen shake", 0.0, 1.0, 0.1, "How much the camera shakes near explosions and heavy landings.", _pct)
	_toggle("reduced_flashing", "Reduced flashing", "Softer damage flashes, hit markers and glow around explosions.")
	var lt := _toggle("large_text", "Larger text", "Bigger text in menus and the HUD.")
	lt.changed.connect(func(_i: int) -> void:
		_focus_index = 3
		_build.call_deferred())


func _tab_language() -> void:
	var sys := "Français" if OS.get_locale_language() == "fr" else "English"
	var l := _sel("language", "Language", [tr("System") + " (%s)" % sys, "English", "Français"], ["", "en", "fr"],
		"Language of menus, settings and the HUD. Player and bot names are not translated.")
	l.changed.connect(func(_i: int) -> void:
		_focus_index = 0
		_build.call_deferred())


# --- states ------------------------------------------------------------------------------------------

func _refresh_states() -> void:
	var mobile := Settings.is_mobile_renderer()
	var fs := Settings.window_mode >= 2
	if _rows.has("resolution"):
		(_rows.resolution as SettingRow).disabled = fs
		(_rows.resolution as SettingRow).disabled_reason = "Fullscreen uses the screen's own resolution. Change Render scale instead." if fs else ""
	if _rows.has("fsr_sharpness"):
		var fsr := Settings.scaling_mode() != Viewport.SCALING_3D_MODE_BILINEAR
		(_rows.fsr_sharpness as SettingRow).disabled = not fsr
		(_rows.fsr_sharpness as SettingRow).disabled_reason = "Only used by the FSR upscalers (with a render scale below 100% for FSR 1.0)." if not fsr else ""
	for k in ["sdfgi", "ssil", "ssao", "volumetric_fog"]:
		if _rows.has(k):
			(_rows[k] as SettingRow).disabled = mobile
			(_rows[k] as SettingRow).disabled_reason = "Not available with the Mobile renderer." if mobile else ""
	if _rows.has("post_aa") and Settings.scaling_mode() == Viewport.SCALING_3D_MODE_FSR2:
		(_rows.post_aa as SettingRow).disabled_reason = "FSR 2.2 does its own temporal anti-aliasing: TAA is skipped."
	elif _rows.has("post_aa"):
		(_rows.post_aa as SettingRow).disabled_reason = ""
	if _rows.has("gfx_preset"):
		(_rows.gfx_preset as Selector).set_index(Settings.detect_preset())
	if _restart_row:
		_restart_row.disabled = not restart_pending()
	var foc := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	if foc is SettingRow:
		_on_row_focused(foc as SettingRow)


## The saved GPU / API / renderer differs from what the game is running on.
static func restart_pending() -> bool:
	if DisplayServer.get_name() == "headless":
		return false
	var drv := Settings.rendering_driver if Settings.rendering_driver != "" else "vulkan"
	var method := Settings.rendering_method if Settings.rendering_method != "" else "forward_plus"
	if drv != RenderingServer.get_current_rendering_driver_name() or method != RenderingServer.get_current_rendering_method():
		return true
	return Settings.gpu_index >= 0 and Settings.gpu_name != "" and Settings.gpu_name != RenderingServer.get_video_adapter_name()


func _dirty() -> bool:
	var now := Settings.snapshot()
	for k in now:
		if str(now[k]) != str(_snapshot.get(k)):
			return true
	return false


func _update_status() -> void:
	if _status == null:
		return
	var parts: Array[String] = []
	if _display_values() != _display_applied:
		parts.append(tr("Display changes apply when you press Apply."))
	elif _dirty():
		parts.append(tr("Unsaved changes"))
	if restart_pending():
		parts.append(tr("Restart required for the GPU / renderer."))
	_status.text = "   ·   ".join(parts)
	_status.add_theme_color_override("font_color", UiTheme.ORANGE if restart_pending() else UiTheme.DIM)


func _status_flash(t: String) -> void:
	_status.text = tr(t)
	_status.add_theme_color_override("font_color", UiTheme.GREEN)
	MenuButtons.pop(_status, 0.05)


func _on_row_focused(row: SettingRow) -> void:
	_desc_title.text = row.title
	_desc_text.text = tr(row.desc)
	var notes: Array[String] = []
	if row.disabled and row.disabled_reason != "":
		notes.append(tr(row.disabled_reason))
	elif row.disabled_reason != "":
		notes.append(tr(row.disabled_reason))
	if row.badge == "restart":
		notes.append(tr("Takes effect after restarting the game."))
	elif row.badge == "next":
		notes.append(tr("Takes effect from the next match."))
	_desc_note.text = "\n".join(notes)
	for c in _desc_extra.get_children():
		c.queue_free()
	if row.name.begins_with("Crosshair"):
		var pv := CrosshairPreview.new()
		pv.custom_minimum_size = Vector2(0, 120)
		_desc_extra.add_child(pv)
	elif row is Selector and (row as Selector).title == "Colour-blind teams":
		_desc_extra.add_child(_team_swatches())
	for i in _focusables().size():
		if _focusables()[i] == row:
			_focus_index = i


func _team_swatches() -> Control:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	for t in 2:
		var pc := PanelContainer.new()
		pc.add_theme_stylebox_override("panel", UiTheme.box(Settings.TEAM_PALETTES[Settings.colorblind][t], 12, 0, Color.WHITE, Vector2(12, 4)))
		var l := UiTheme.label(18, HORIZONTAL_ALIGNMENT_CENTER, 4)
		l.text = GameText.team_name(t)
		l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		pc.add_child(l)
		hb.add_child(pc)
	return hb


func _process(delta: float) -> void:
	if _gpu_wait > 0.0:
		_gpu_wait -= delta
		_poll_gpus()


# --- footer actions -------------------------------------------------------------------------------------------

func _on_apply() -> void:
	if _display_values() != _display_applied:
		var before := _display_applied.duplicate()
		Settings.apply_window()
		var d := ToyDialog.ask(self, "Keep these display settings?", "The screen changed. Keep it?", ["Keep", "Revert"], [UiTheme.GREEN, UiTheme.LILAC], 1)
		d.countdown = 15.0
		d.timeout_index = 1
		d.device_filter = input_filter
		d.chosen.connect(func(i: int) -> void:
			if i == 1:
				for k in before:
					Settings.set(k, before[k])
				Settings.apply_window()
				_focus_index = 0
				_fill_tab()
			_display_applied = _display_values()
			_commit()
			_status_flash("Display settings kept." if i == 0 else "Display settings reverted."))
		return
	_commit()
	_status_flash("Settings saved.")


func _commit() -> void:
	Settings.save_settings()
	_snapshot = Settings.snapshot()
	_display_applied = _display_values()
	_update_status()


func _on_revert() -> void:
	Settings.restore(_snapshot)
	if _display_values() != _display_applied:
		Settings.apply_window()
	_display_applied = _display_values()
	_status_flash("Changes reverted.")
	_fill_tab()


func _on_reset() -> void:
	var tname: String = TABS[_tab]
	var d := ToyDialog.ask(self, "Reset %s?" % tr(tname), "Put every option on this tab back to its default value?", ["Reset", "Cancel"], [UiTheme.PINK, UiTheme.LILAC], 1)
	d.device_filter = input_filter
	d.chosen.connect(func(i: int) -> void:
		if i != 0:
			return
		var keys: Array = TAB_KEYS[tname].duplicate()
		if tname == "Graphics":
			keys.erase("gpu_name")
		Settings.reset_keys(keys)
		if tname == "Controls":
			Settings.bindings = Bindings.defaults()
		_status_flash("Defaults restored.")
		_fill_tab())


func _on_back() -> void:
	if _busy:
		return
	if not _dirty() and _display_values() == _display_applied:
		_close()
		return
	var d := ToyDialog.ask(self, "Unsaved changes", "Apply your changes before leaving?", ["Apply", "Discard", "Cancel"], [UiTheme.GREEN, UiTheme.PINK, UiTheme.LILAC], 2)
	d.device_filter = input_filter
	d.chosen.connect(func(i: int) -> void:
		if i == 0:
			if _display_values() != _display_applied:
				_on_apply()
			else:
				_commit()
				_close()
		elif i == 1:
			Settings.restore(_snapshot)
			_close())


func _close() -> void:
	_busy = true
	GpuInfo.finish()
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 0.12)
	tw.tween_callback(func() -> void:
		closed.emit()
		queue_free())


# --- input -------------------------------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if _busy:
		return
	if input_filter.is_valid() and not input_filter.call(event):
		get_viewport().set_input_as_handled()
		return
	if _capture or _has_dialog():
		return
	var foc := get_viewport().gui_get_focus_owner()
	var typing := foc is LineEdit
	if event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed:
		var b := (event as InputEventJoypadButton).button_index
		if b == JOY_BUTTON_LEFT_SHOULDER or b == JOY_BUTTON_RIGHT_SHOULDER:
			_switch_tab(_tab + (-1 if b == JOY_BUTTON_LEFT_SHOULDER else 1))
			get_viewport().set_input_as_handled()
	elif event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo and not typing:
		var k := (event as InputEventKey).physical_keycode
		if k == KEY_Q or k == KEY_E or k == KEY_PAGEUP or k == KEY_PAGEDOWN:
			_switch_tab(_tab + (-1 if k == KEY_Q or k == KEY_PAGEUP else 1))
			get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if _busy or _capture or _has_dialog():
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		UiTheme.sound("ui_back", -6.0)
		_on_back()


func _has_dialog() -> bool:
	for c in get_children():
		if c is ToyDialog:
			return true
	return false


## Rebinding: wait for the next key/button of the right kind.
func begin_capture(row: BindRow, slot: int) -> void:
	var cap := BindCapture.new()
	cap.menu = self
	cap.row = row
	cap.slot = slot
	cap.pad = slot >= 2
	_capture = cap
	add_child(cap)
	cap.tree_exited.connect(func() -> void:
		_capture = null
		if is_instance_valid(row):
			row.grab_focus())


## Assigns a binding, swapping with another action that already used it.
func assign_binding(action: String, slot: int, code: String) -> void:
	var pad := slot >= 2
	var col := "pad" if pad else "kb"
	var i := slot - 2 if pad else slot
	var table: Dictionary = Settings.bindings.duplicate(true)
	var mine: Array = table[action][col]
	var old: String = mine[i] if i < mine.size() else ""
	for a in Bindings.ACTIONS:
		if a == action:
			continue
		var list: Array = table[a][col]
		var j := list.find(code)
		if j >= 0:
			if a in Bindings.LOCKED:
				_status_flash(tr("%s is reserved for %s.") % [Bindings.label(code, Settings.pad_style()), tr(Bindings.LABELS[a])])
				return
			if old != "":
				list[j] = old
				_status_flash(tr("Swapped with %s.") % tr(Bindings.LABELS[a]))
			else:
				list.remove_at(j)
				_status_flash(tr("Removed from %s.") % tr(Bindings.LABELS[a]))
	var j2 := mine.find(code)
	if j2 >= 0 and j2 != i:
		mine.remove_at(j2)
		if j2 < i:
			i -= 1
	while mine.size() <= i:
		mine.append("")
	mine[i] = code
	table[action][col] = mine.filter(func(c: String) -> bool: return c != "")
	Settings.bindings = Bindings.sanitize(table)
	Settings.apply_live("bindings")
	_refresh_bind_rows()
	_update_status()


func clear_binding(action: String, slot: int) -> void:
	var pad := slot >= 2
	var col := "pad" if pad else "kb"
	var i := slot - 2 if pad else slot
	var table: Dictionary = Settings.bindings.duplicate(true)
	var list: Array = table[action][col]
	if i < list.size():
		list.remove_at(i)
	Settings.bindings = Bindings.sanitize(table)
	Settings.apply_live("bindings")
	_refresh_bind_rows()
	_update_status()


func _refresh_bind_rows() -> void:
	for c in _body.get_children():
		if c is BindRow:
			(c as BindRow).refresh()


# =====================================================================================================
## One action's bindings: 2 keyboard/mouse slots + 2 gamepad slots.
class BindRow extends SettingRow:
	const SLOT_W := 104.0
	var action := ""
	var menu: SettingsMenu
	var slot := 0
	var _slots: Array[PanelContainer] = []

	func _ready() -> void:
		row_height = 44
		title_width = 220
		_build_title()
		for i in 4:
			var pc := PanelContainer.new()
			pc.custom_minimum_size = Vector2(SLOT_W, 38)
			pc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			pc.mouse_filter = Control.MOUSE_FILTER_STOP
			var idx := i
			pc.gui_input.connect(func(e: InputEvent) -> void:
				if e is InputEventMouseButton and (e as InputEventMouseButton).pressed:
					grab_focus()
					slot = idx
					_style()
					if (e as InputEventMouseButton).button_index == MOUSE_BUTTON_RIGHT:
						_clear()
					else:
						activate())
			if i == 2:
				var gap := Control.new()
				gap.custom_minimum_size.x = 6
				add_child(gap)
			add_child(pc)
			_slots.append(pc)
		focus_entered.connect(_style)
		focus_exited.connect(_style)
		Settings.input_device_changed.connect(func(_p: bool) -> void: refresh())
		super._ready()
		if action in Bindings.LOCKED:
			disabled = false
		refresh()

	func _usable(i: int) -> bool:
		if action in Bindings.LOCKED:
			return false
		if i >= 2 and action in Bindings.KB_ONLY:
			return false
		return true

	func refresh() -> void:
		for i in 4:
			var pc := _slots[i]
			for c in pc.get_children():
				c.queue_free()
			var pad := i >= 2
			var list: Array = Settings.binding_list(action, pad)
			var j := i - 2 if pad else i
			var code: String = list[j] if j < list.size() else ""
			var cc := CenterContainer.new()
			cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
			pc.add_child(cc)
			if i == 2 and action in Bindings.KB_ONLY:
				var g0 := InputGlyph.make("stick:l", Settings.pad_style(), 28)
				g0.modulate.a = 0.6
				cc.add_child(g0)
			elif code != "":
				var g := InputGlyph.make(code, Settings.pad_style(), 28)
				cc.add_child(g)
			else:
				var l := UiTheme.label(18, HORIZONTAL_ALIGNMENT_CENTER, 0)
				l.text = "—" if _usable(i) else ""
				l.add_theme_color_override("font_color", Color(1, 1, 1, 0.3))
				cc.add_child(l)
		_style()

	func _style() -> void:
		for i in 4:
			var sel := has_focus() and i == slot
			var usable := _usable(i)
			var sb := UiTheme.box(Color(0.05, 0.03, 0.12, 0.55 if usable else 0.2), 10, 3 if sel else 1,
				UiTheme.YELLOW if sel else Color(1, 1, 1, 0.12 if usable else 0.05), Vector2(4, 2))
			_slots[i].add_theme_stylebox_override("panel", sb)

	func nudge(d: int) -> void:
		var s := slot
		for k in 4:
			s = clampi(s + d, 0, 3)
			if _usable(s):
				break
		if _usable(s) and s != slot:
			slot = s
			UiTheme.sound("ui_move", -12.0)
			_style()

	func activate() -> void:
		if not _usable(slot):
			UiTheme.sound("ui_back", -8.0)
			return
		UiTheme.sound("ui_select", -6.0)
		menu.begin_capture(self, slot)

	func _clear() -> void:
		if _usable(slot):
			menu.clear_binding(action, slot)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed and (event as InputEventJoypadButton).button_index == JOY_BUTTON_X:
			_clear()
			accept_event()
			return
		if event is InputEventKey and (event as InputEventKey).pressed and (event as InputEventKey).physical_keycode in [KEY_DELETE, KEY_BACKSPACE]:
			_clear()
			accept_event()
			return
		super._gui_input(event)

	func _on_focus() -> void:
		if not _usable(slot):
			slot = 2 if _usable(2) and not _usable(0) else 0
		super._on_focus()


# =====================================================================================================
## Waits for the key / button to bind ("Press a key for Fire...").
class BindCapture extends Control:
	var menu: SettingsMenu
	var row: BindRow
	var slot := 0
	var pad := false
	var _armed := 0.25
	var _left := 6.0
	var _label: Label

	func _ready() -> void:
		set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		mouse_filter = MOUSE_FILTER_STOP
		var dim := ColorRect.new()
		dim.color = Color(0.02, 0.01, 0.06, 0.7)
		dim.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		add_child(dim)
		var cc := CenterContainer.new()
		cc.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		add_child(cc)
		var pc := PanelContainer.new()
		pc.add_theme_stylebox_override("panel", UiTheme.panel_box(0.97))
		cc.add_child(pc)
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 12)
		pc.add_child(vb)
		var t := UiTheme.label(32, HORIZONTAL_ALIGNMENT_CENTER, 7)
		t.text = tr(Bindings.LABELS[row.action])
		t.add_theme_color_override("font_color", UiTheme.YELLOW)
		vb.add_child(t)
		_label = UiTheme.para(21, UiTheme.CREAM)
		_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_label.custom_minimum_size.x = 480
		vb.add_child(_label)
		_update()

	func _update() -> void:
		var what := tr("Press a gamepad button or trigger") if pad else tr("Press a key or mouse button")
		_label.text = "%s\n%s" % [what, tr("(cancels in %d s)") % ceili(_left)]

	func _process(delta: float) -> void:
		_armed -= delta
		_left -= delta
		_update()
		if _left <= 0.0:
			queue_free()

	func _input(event: InputEvent) -> void:
		get_viewport().set_input_as_handled()
		if _armed > 0.0:
			return
		if event is InputEventKey and (event as InputEventKey).pressed and (event as InputEventKey).physical_keycode == KEY_ESCAPE:
			UiTheme.sound("ui_back", -6.0)
			queue_free()
			return
		if event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed and (event as InputEventJoypadButton).button_index == JOY_BUTTON_START:
			UiTheme.sound("ui_back", -6.0)
			queue_free()
			return
		var is_pad := event is InputEventJoypadButton or event is InputEventJoypadMotion
		var is_kb := event is InputEventKey or event is InputEventMouseButton
		if (pad and not is_pad) or (not pad and not is_kb):
			return
		if (event is InputEventKey and not (event as InputEventKey).pressed) or (event is InputEventMouseButton and not (event as InputEventMouseButton).pressed) \
				or (event is InputEventJoypadButton and not (event as InputEventJoypadButton).pressed):
			return
		var code := Bindings.code_from_event(event)
		if code == "":
			return
		if event is InputEventJoypadMotion and (event as InputEventJoypadMotion).axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]:
			return   # the left stick always moves
		UiTheme.sound("ui_select", -4.0)
		menu.assign_binding(row.action, slot, code)
		queue_free()


# =====================================================================================================
## Player name: type it (keyboard) or flip through fun names (gamepad).
class NameRow extends SettingRow:
	var menu: SettingsMenu
	var edit: LineEdit
	var _idea := -1

	func _ready() -> void:
		_build_title()
		edit = LineEdit.new()
		edit.text = Settings.player_name
		edit.max_length = 20
		edit.custom_minimum_size = Vector2(330, 40)
		edit.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		edit.focus_mode = Control.FOCUS_CLICK
		edit.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		edit.text_changed.connect(func(s: String) -> void: _store(s))
		edit.text_submitted.connect(func(_s: String) -> void: grab_focus())
		edit.focus_exited.connect(func() -> void:
			if edit.text.strip_edges() == "":
				edit.text = "Player"
				_store(edit.text))
		edit.gui_input.connect(func(e: InputEvent) -> void:
			if e.is_action_pressed("ui_cancel") or e.is_action_pressed("ui_up") or e.is_action_pressed("ui_down"):
				grab_focus()
				edit.accept_event())
		add_child(edit)
		super._ready()

	func _store(s: String) -> void:
		var n := s.strip_edges().substr(0, 20)
		if n != "":
			menu._set_opt("player_name", n)

	func nudge(d: int) -> void:
		_idea = posmod(_idea + d, SettingsMenu.NAME_IDEAS.size())
		edit.text = SettingsMenu.NAME_IDEAS[_idea]
		_store(edit.text)
		UiTheme.sound("ui_move", -8.0)
		MenuButtons.pop(edit, 0.05)

	func activate() -> void:
		edit.grab_focus()
		edit.caret_column = edit.text.length()

	func is_row_focused() -> bool:
		return has_focus() or (edit != null and edit.has_focus())


# =====================================================================================================
## Live crosshair preview (settings description panel).
class CrosshairPreview extends Control:
	func _ready() -> void:
		Settings.changed.connect(func(_k: String) -> void: queue_redraw())

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_style_box(UiTheme.box(Color(0.55, 0.45, 0.38), 14, 0, Color.WHITE, Vector2.ZERO), r)
		draw_rect(Rect2(Vector2(0, size.y * 0.6), Vector2(size.x, size.y * 0.4)), Color(0.62, 0.5, 0.36))
		Hud.draw_crosshair(self, size * 0.5, Settings.crosshair_style, Settings.CROSSHAIR_COLORS[Settings.crosshair_color], Settings.crosshair_size, 0.0)
