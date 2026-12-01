## 生成全局主题 `main_theme.tres`（★ v0.81，方案 A）。
##
## 用法（一次性；改了 token 就重跑）：
##   Godot_v4.5.1-stable_win64_console.exe --headless --path . --script res://tools/make_ui_theme.gd
##
## 为什么用脚本生成而不是手写 `.tres`：主题里有 5 个按钮态 + 若干盒子的
## `StyleBoxFlat`，手写极易漏字段且没有语法检查；用代码建一遍再由引擎序列化，稳。
##
## **注意**：`TabContainer` 内部的 `TabBar` **不吃全局主题**（v0.53 已实测），
## tab 头仍由 `GameTabs` 直接打 override。
extends SceneTree

## `--script` 模式**不加载全局类表** ⇒ 这里必须 preload（不能用 `T.X`）。
const T := preload("res://src/flow/ui/ui_tokens.gd")

const OUT := "res://src/flow/ui/theme/main_theme.tres"


func _init() -> void:
	var theme := Theme.new()

	# ── 默认字号与文字色 ────────────────────────────────────────────────────
	theme.default_font_size = T.FONT_M
	theme.set_color("font_color", "Label", T.TEXT)

	# ── 按钮：normal / hover / pressed / disabled / focus ────────────────────
	theme.set_stylebox("normal", "Button", _panel(T.SURFACE_ALT))
	theme.set_stylebox("hover", "Button", _panel(T.SURFACE_ALT.lightened(0.10)))
	theme.set_stylebox("pressed", "Button", _panel(T.SURFACE_ALT.darkened(0.18)))
	theme.set_stylebox("disabled", "Button", _panel(T.SURFACE.darkened(0.10)))
	theme.set_stylebox("focus", "Button", _focus())
	theme.set_color("font_color", "Button", T.TEXT)
	theme.set_color("font_hover_color", "Button", Color.WHITE)
	theme.set_color("font_pressed_color", "Button", T.TEXT)
	theme.set_color("font_disabled_color", "Button", T.TEXT_DIM)
	theme.set_font_size("font_size", "Button", T.FONT_M)

	# ── OptionButton / SpinBox / LineEdit：与按钮同族 ────────────────────────
	for cls in ["OptionButton", "MenuButton", "CheckBox"]:
		theme.set_stylebox("normal", cls, _panel(T.SURFACE_ALT))
		theme.set_stylebox("hover", cls, _panel(T.SURFACE_ALT.lightened(0.10)))
		theme.set_stylebox("pressed", cls, _panel(T.SURFACE_ALT.darkened(0.18)))
		theme.set_color("font_color", cls, T.TEXT)
		theme.set_font_size("font_size", cls, T.FONT_M)

	# ── 面板（浮层、卡片）────────────────────────────────────────────────────
	theme.set_stylebox("panel", "PanelContainer", _panel(T.SURFACE, true))
	theme.set_stylebox("panel", "Panel", _panel(T.SURFACE, true))

	# ── 分割线 ───────────────────────────────────────────────────────────────
	var sep := StyleBoxLine.new()
	sep.color = T.BORDER
	sep.thickness = int(T.BORDER_W)
	theme.set_stylebox("separator", "HSeparator", sep)
	theme.set_stylebox("separator", "VSeparator", sep)
	theme.set_constant("separation", "HSeparator", int(T.SP_S))

	# ── 滚动条（细、低对比）─────────────────────────────────────────────────
	var grabber := StyleBoxFlat.new()
	grabber.bg_color = T.BORDER
	grabber.set_corner_radius_all(int(T.RADIUS))
	theme.set_stylebox("grabber", "VScrollBar", grabber)
	theme.set_stylebox("grabber_highlight", "VScrollBar", grabber)
	theme.set_stylebox("grabber_pressed", "VScrollBar", grabber)
	theme.set_stylebox("scroll", "VScrollBar", _panel(T.BG))

	# ── 标签页（仅作兜底；tab 头由 GameTabs 直接 override）───────────────────
	theme.set_color("font_selected_color", "TabBar", T.TEXT)
	theme.set_color("font_unselected_color", "TabBar", T.TEXT_DIM)

	var err := ResourceSaver.save(theme, OUT)
	if err != OK:
		push_error("make_ui_theme: 保存失败（%d）" % err)
	else:
		print("make_ui_theme: 已写入 %s" % OUT)
	quit(0 if err == OK else 1)


## 一块深色面板（圆角小、描边细）。
func _panel(bg: Color, strong_border := false) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(int(T.RADIUS))
	sb.border_color = T.BORDER.darkened(0.15) if not strong_border else T.BORDER
	sb.set_border_width_all(int(T.BORDER_W))
	sb.content_margin_left = T.SP_S
	sb.content_margin_right = T.SP_S
	sb.content_margin_top = T.SP_XS
	sb.content_margin_bottom = T.SP_XS
	return sb


## 键盘焦点的描边（不改变底色，只加一圈强调色）。
func _focus() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0)
	sb.set_corner_radius_all(int(T.RADIUS))
	sb.border_color = T.ACCENT
	sb.set_border_width_all(2)
	return sb
