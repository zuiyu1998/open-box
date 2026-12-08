## 游戏顶栏的 TabContainer（★ v0.53）。
##
## **规格的唯一来源**：字体 / 横向内边距 / 高度都只在这里定义，`GameScreen` 只做校验。
##
## 三条实测结论（别改回去）：
##   1. **`Theme` 进不去内部 `TabBar`**——赋给 TabContainer 的 `theme` 不行，
##      `project.godot` 的 `gui/theme/custom` 也不行（按 `TabBar` 类型显式查仍是 16）。
##      ⇒ 只有**直接对实例 `add_theme_*_override`** 有效。
##   2. **主题覆盖在本节点 `_ready` 里打会被丢弃**（同一实例上 `custom_minimum_size` 却留得住）——
##      所以覆盖要**推迟一帧**再打；**高度必须早设**，因为首次布局只认当时的最小尺寸。
##   3. **`TabContainer` 的页面偏移只算一次**（按首次布局时的 tab 高度），之后 bar 变高也**不回填**。
##      ⇒ 页面下移由 `GameScreen._fix_page_offset()` 显式负责（见那边的注释）。
class_name GameTabs
extends TabContainer

## tab 头的尺寸——**唯一定义在这里**。
const FONT_SIZE := 21
const MARGIN_H := 24.0
const HEIGHT := 62.0

## ★ v0.74：**页面顶部要留的间距**（页面从 `HEIGHT + GAP` 开始）。
##
## 为什么需要：**选中的那个 tab 的背景比其它 tab 高约 10px**（`tab_selected` 的
## content margin 不同），它会盖住页面的第一行——实测"许愿机"标题的上沿被压掉。
## 间距放在这里而不是页面里，是因为它属于"tab 条占多高"这件事。
const PAGE_TOP_GAP := 10.0

## ★ v0.76：tab 的上下内容边距（**五个状态统一**，否则选中态更高、会盖住页面第一行）。
const V_PAD := 12.0

## ★ v0.92：TabBar 上盖的选中指示器（下划线滑动 / 扫光 / 悬停）。
var _fx: TabSelectionFx = null


func _ready() -> void:
	# ① 高度：**必须早设**（首次布局按它给页面定位）
	var bar := get_tab_bar()
	if bar != null:
		bar.custom_minimum_size = Vector2(0.0, HEIGHT)
	# ② 字体与内边距：推迟一帧，否则会被本节点的初始化流程丢掉
	_apply_theme_overrides.call_deferred()
	# ③ 选中指示器：等页面 / tab 都建好后再挂（否则拿不到 tab 矩形）
	_install_selection_fx.call_deferred()


func _apply_theme_overrides() -> void:
	var bar := get_tab_bar()
	if bar == null:
		return
	if bar.get_theme_font_size("font_size") == FONT_SIZE:
		return                                  # 已打过（幂等，避免重复加内边距）
	bar.add_theme_font_size_override("font_size", FONT_SIZE)
	bar.add_theme_color_override("font_selected_color", UiTokens.TEXT)
	bar.add_theme_color_override("font_unselected_color", UiTokens.TEXT_DIM)
	bar.add_theme_color_override("font_hovered_color", UiTokens.TEXT)
	bar.add_theme_color_override("font_disabled_color", UiTokens.TEXT_DIM)
	# ★ v0.92：选中态不再是"默认主题的深灰块"，而是**统一的自绘样式**：
	#   未选中透明、悬停半透明、选中实底 + 1px 线；下划线由 `TabSelectionFx` 画。
	bar.add_theme_stylebox_override("tab_unselected", _tab_style(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0))
	bar.add_theme_stylebox_override("tab_hovered",
		_tab_style(Color(UiTokens.SURFACE.r, UiTokens.SURFACE.g, UiTokens.SURFACE.b, 0.55),
			Color(0, 0, 0, 0), 0))
	bar.add_theme_stylebox_override("tab_selected", _tab_style(UiTokens.SURFACE, UiTokens.BORDER, 1))
	bar.add_theme_stylebox_override("tab_disabled", _tab_style(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0))
	bar.add_theme_stylebox_override("tab_focus", _tab_style(Color(0, 0, 0, 0), UiTokens.ACCENT, 1))


## 统一的 tab StyleBox：只收上圆角（底边贴着页面），内边距仍是 `MARGIN_H / V_PAD`。
func _tab_style(bg: Color, border: Color, border_w: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	var radius := int(UiTokens.RADIUS)
	sb.corner_radius_top_left = radius
	sb.corner_radius_top_right = radius
	sb.content_margin_left = MARGIN_H
	sb.content_margin_right = MARGIN_H
	sb.content_margin_top = V_PAD
	sb.content_margin_bottom = V_PAD
	return sb


# ══════════════════════════════════════════════════════════════════════════════
#  ★ v0.92：选中指示器（下划线滑动 / 扫光 / 悬停）
# ══════════════════════════════════════════════════════════════════════════════

func _install_selection_fx() -> void:
	var bar := get_tab_bar()
	if bar == null or _fx != null:
		return
	_fx = TabSelectionFx.new()
	bar.add_child(_fx)
	_fx.setup(bar)
	bar.tab_changed.connect(_on_bar_tab_changed)
	bar.resized.connect(_on_bar_resized)
	bar.gui_input.connect(_on_bar_gui_input)
	bar.mouse_exited.connect(_on_bar_mouse_exited)


func _on_bar_tab_changed(index: int) -> void:
	if _fx != null:
		_fx.play(index)


func _on_bar_resized() -> void:
	if _fx != null:
		_fx.refresh(true)


func _on_bar_gui_input(event: InputEvent) -> void:
	if _fx != null:
		_fx.handle_input(event)


func _on_bar_mouse_exited() -> void:
	if _fx != null:
		_fx.clear_hover()


## 测试 / 外部联动：拿选中指示器。
func selection_fx() -> TabSelectionFx:
	return _fx

# ══════════════════════════════════════════════════════════════════════════════
#  ★ v0.75：**页面偏移归本类**（每次排序后自动重打，切 tab 不会被覆盖）
# ══════════════════════════════════════════════════════════════════════════════

## `TabContainer` 在 `NOTIFICATION_SORT_CHILDREN` 里把每个页面摆到 `bar` 正下方——
## **切 tab / 改尺寸 / 增减页都会重跑它**，于是 `+PAGE_TOP_GAP` 会被覆盖回 0。
## 这里在**同一通知之后**（deferred）再打一次，覆盖顺序就稳定了。
func _notification(what: int) -> void:
	if what == NOTIFICATION_SORT_CHILDREN:
		apply_page_offset.call_deferred()


## 把每个页面下移 `HEIGHT + PAGE_TOP_GAP`，高度相应减去（幂等）。
func apply_page_offset() -> void:
	var h := HEIGHT + PAGE_TOP_GAP
	for i in get_tab_count():
		var pg := get_child(i)
		if pg is Control:
			var c := pg as Control
			c.position.y = h
			c.size = Vector2(size.x, maxf(size.y - h, 0.0))