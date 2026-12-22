extends RefCounted

# 全專案統一國漫仙俠「鎏金墨玉」UI 主題建構器
# 採用 9-Slice StyleBoxTexture（缺檔自動降級 StyleBoxFlat），涵蓋古風邊框、按鈕四態、卷軸對話框與行動條令牌

const TEX_PANEL_INK_JADE := "res://assets/art/ui/ui_panel_ink_jade.png"
const TEX_SCROLL_DIALOG := "res://assets/art/ui/ui_scroll_dialog.png"
const TEX_BTN_JADE_NORMAL := "res://assets/art/ui/ui_btn_jade_normal.png"
const TEX_BTN_JADE_HOVER := "res://assets/art/ui/ui_btn_jade_hover.png"
const TEX_BTN_JADE_PRESSED := "res://assets/art/ui/ui_btn_jade_pressed.png"
const TEX_BTN_JADE_DISABLED := "res://assets/art/ui/ui_btn_jade_disabled.png"
const TEX_BTN_GOLD_NORMAL := "res://assets/art/ui/ui_btn_gold_normal.png"
const TEX_BTN_GOLD_HOVER := "res://assets/art/ui/ui_btn_gold_hover.png"
const TEX_BTN_GOLD_PRESSED := "res://assets/art/ui/ui_btn_gold_pressed.png"
const TEX_BTN_TEAL_NORMAL := "res://assets/art/ui/ui_btn_teal_normal.png"
const TEX_BTN_TEAL_HOVER := "res://assets/art/ui/ui_btn_teal_hover.png"
const TEX_BTN_TEAL_PRESSED := "res://assets/art/ui/ui_btn_teal_pressed.png"
const TEX_BTN_CRIMSON_NORMAL := "res://assets/art/ui/ui_btn_crimson_normal.png"
const TEX_BTN_CRIMSON_HOVER := "res://assets/art/ui/ui_btn_crimson_hover.png"
const TEX_BTN_CRIMSON_PRESSED := "res://assets/art/ui/ui_btn_crimson_pressed.png"

const COLOR_IVORY := Color("#f5e6c8")
const COLOR_GOLD_BRIGHT := Color("#ffe599")
const COLOR_GOLD_BORDER := Color("#d4aa58")
const COLOR_MUTED := Color("#888173")
const COLOR_SHADOW := Color(0.04, 0.05, 0.08, 0.88)


static func build_theme(asset_loader = null) -> Theme:
	var theme := Theme.new()

	# 1. Default PanelContainer (Ink-Jade + Gilded Double Border 9-Slice)
	var panel_sb: StyleBox = _make_9slice_or_flat(
		asset_loader, TEX_PANEL_INK_JADE, 24.0, 14.0,
		Color("#131c26ee"), COLOR_GOLD_BORDER, 2
	)
	theme.set_stylebox("panel", "PanelContainer", panel_sb)

	# 2. ScrollModalPanel Variation (Antique Gilded Scroll Dialog with Top/Bottom Rollers)
	theme.set_type_variation(&"ScrollModalPanel", &"PanelContainer")
	var scroll_sb: StyleBox = _make_9slice_or_flat(
		asset_loader, TEX_SCROLL_DIALOG, 34.0, 22.0,
		Color("#1c1816f5"), Color("#e4b860"), 3
	)
	theme.set_stylebox("panel", "ScrollModalPanel", scroll_sb)

	# 3. Default Button (4 States + Focus)
	var btn_disabled: StyleBox = _make_9slice_or_flat(
		asset_loader, TEX_BTN_JADE_DISABLED, 20.0, 10.0,
		Color("#22252cc8"), Color("#605c52"), 2
	)
	var btn_focus: StyleBoxFlat = _make_flat_box(Color(0, 0, 0, 0), Color("#ffe599"), 2, 8, 0.0)

	_apply_button_variant(
		theme, "Button", "",
		asset_loader,
		TEX_BTN_JADE_NORMAL, TEX_BTN_JADE_HOVER, TEX_BTN_JADE_PRESSED, btn_disabled, btn_focus,
		Color("#1e303c"), Color("#2c4452"), Color("#121c24")
	)

	# 4. Semantic Button Variations
	_apply_button_variant(
		theme, "PrimaryGoldButton", "Button",
		asset_loader,
		TEX_BTN_GOLD_NORMAL, TEX_BTN_GOLD_HOVER, TEX_BTN_GOLD_PRESSED, btn_disabled, btn_focus,
		Color("#7a2c22"), Color("#9a382a"), Color("#541e18")
	)
	_apply_button_variant(
		theme, "JadeActionButton", "Button",
		asset_loader,
		TEX_BTN_TEAL_NORMAL, TEX_BTN_TEAL_HOVER, TEX_BTN_TEAL_PRESSED, btn_disabled, btn_focus,
		Color("#1d5a54"), Color("#29746a"), Color("#123836")
	)
	_apply_button_variant(
		theme, "CrimsonDangerButton", "Button",
		asset_loader,
		TEX_BTN_CRIMSON_NORMAL, TEX_BTN_CRIMSON_HOVER, TEX_BTN_CRIMSON_PRESSED, btn_disabled, btn_focus,
		Color("#682028"), Color("#882a34"), Color("#44141c")
	)

	# 5. Turn Order Strip Antique Token Badges (行動條令牌樣式)
	_register_turn_badge(theme, "TurnOrderBadgePlayer", Color("#193b36ee"), Color("#64d2a8"), Color("#e8fff4"))
	_register_turn_badge(theme, "TurnOrderBadgeEnemy", Color("#3b2320ee"), Color("#d9825b"), Color("#ffe6d6"))
	_register_turn_badge(theme, "TurnOrderBadgeBoss", Color("#3d172bee"), Color("#f06575"), Color("#ffd4db"))
	_register_turn_badge(theme, "TurnOrderBadgeActive", Color("#5c3d14ff"), Color("#ffe588"), Color("#fff7cc"))
	_register_turn_badge(theme, "TurnOrderBadgeActed", Color("#1d2026b8"), Color("#6c707a"), Color("#9da3ad"))

	# 6. Label & RichTextLabel Typography (Warm Ivory + Ink Shadow for crisp readability over 2.5D art)
	theme.set_color("font_color", "Label", COLOR_IVORY)
	theme.set_color("font_shadow_color", "Label", COLOR_SHADOW)
	theme.set_constant("shadow_offset_x", "Label", 1)
	theme.set_constant("shadow_offset_y", "Label", 2)

	theme.set_color("default_color", "RichTextLabel", COLOR_IVORY)
	theme.set_color("font_shadow_color", "RichTextLabel", COLOR_SHADOW)
	theme.set_constant("shadow_offset_x", "RichTextLabel", 1)
	theme.set_constant("shadow_offset_y", "RichTextLabel", 1)

	# 7. ScrollBars (Slim Gilded Jade Track & Grabber)
	var sb_track: StyleBoxFlat = _make_flat_box(Color("#0d131acc"), Color("#5a4a30"), 1, 4, 2.0)
	var sb_grab: StyleBoxFlat = _make_flat_box(Color("#b68e46dd"), Color("#f2d07e"), 1, 4, 2.0)
	var sb_grab_hl: StyleBoxFlat = _make_flat_box(Color("#e6be6aff"), Color("#fff0b5"), 1, 4, 2.0)
	for bar_type in ["VScrollBar", "HScrollBar"]:
		theme.set_stylebox("scroll", bar_type, sb_track)
		theme.set_stylebox("grabber", bar_type, sb_grab)
		theme.set_stylebox("grabber_highlight", bar_type, sb_grab_hl)
		theme.set_stylebox("grabber_pressed", bar_type, sb_grab_hl)

	return theme


static func _apply_button_variant(
	theme: Theme,
	type_name: String,
	base_type: String,
	asset_loader,
	norm_path: String,
	hover_path: String,
	press_path: String,
	disabled_sb: StyleBox,
	focus_sb: StyleBox,
	fb_norm: Color,
	fb_hover: Color,
	fb_press: Color
) -> void:
	if base_type != "":
		theme.set_type_variation(StringName(type_name), StringName(base_type))

	var sb_norm: StyleBox = _make_9slice_or_flat(asset_loader, norm_path, 20.0, 10.0, fb_norm, COLOR_GOLD_BORDER, 2)
	var sb_hover: StyleBox = _make_9slice_or_flat(asset_loader, hover_path, 20.0, 10.0, fb_hover, COLOR_GOLD_BRIGHT, 2)
	var sb_press: StyleBox = _make_9slice_or_flat(asset_loader, press_path, 20.0, 10.0, fb_press, Color("#a8823c"), 2)

	theme.set_stylebox("normal", type_name, sb_norm)
	theme.set_stylebox("hover", type_name, sb_hover)
	theme.set_stylebox("pressed", type_name, sb_press)
	theme.set_stylebox("disabled", type_name, disabled_sb)
	theme.set_stylebox("focus", type_name, focus_sb)

	theme.set_color("font_color", type_name, COLOR_IVORY)
	theme.set_color("font_hover_color", type_name, COLOR_GOLD_BRIGHT)
	theme.set_color("font_pressed_color", type_name, Color("#e8c882"))
	theme.set_color("font_disabled_color", type_name, COLOR_MUTED)
	theme.set_color("font_focus_color", type_name, COLOR_GOLD_BRIGHT)
	theme.set_constant("outline_size", type_name, 2)
	theme.set_color("font_outline_color", type_name, Color(0.05, 0.05, 0.08, 0.85))


static func _register_turn_badge(theme: Theme, type_name: String, bg: Color, border: Color, text_col: Color) -> void:
	theme.set_type_variation(StringName(type_name), &"Button")
	var sb: StyleBoxFlat = _make_flat_box(bg, border, 2, 6, 6.0)
	theme.set_stylebox("normal", type_name, sb)
	theme.set_stylebox("hover", type_name, sb)
	theme.set_stylebox("pressed", type_name, sb)
	theme.set_stylebox("disabled", type_name, sb)
	theme.set_color("font_color", type_name, text_col)
	theme.set_color("font_disabled_color", type_name, text_col)
	theme.set_constant("outline_size", type_name, 2)
	theme.set_color("font_outline_color", type_name, Color(0.04, 0.05, 0.08, 0.90))


static func _make_9slice_or_flat(
	asset_loader,
	res_path: String,
	slice_margin: float,
	content_pad: float,
	fb_bg: Color,
	fb_border: Color,
	fb_border_w: int
) -> StyleBox:
	var tex: Texture2D = null
	if asset_loader != null and ResourceLoader.exists(res_path):
		tex = asset_loader.load_texture_or_fallback(res_path)
	elif ResourceLoader.exists(res_path):
		var loaded = ResourceLoader.load(res_path)
		if loaded is Texture2D:
			tex = loaded

	if tex != null:
		var sbt := StyleBoxTexture.new()
		sbt.texture = tex
		sbt.texture_margin_left = slice_margin
		sbt.texture_margin_top = slice_margin
		sbt.texture_margin_right = slice_margin
		sbt.texture_margin_bottom = slice_margin
		sbt.content_margin_left = content_pad
		sbt.content_margin_top = content_pad * 0.8
		sbt.content_margin_right = content_pad
		sbt.content_margin_bottom = content_pad * 0.8
		sbt.draw_center = true
		return sbt

	return _make_flat_box(fb_bg, fb_border, fb_border_w, 8, content_pad)


static func _make_flat_box(bg: Color, border: Color, border_w: int, radius: int, pad: float) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad
	sb.content_margin_top = pad * 0.8
	sb.content_margin_right = pad
	sb.content_margin_bottom = pad * 0.8
	return sb
