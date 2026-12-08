## 开盒结果浮层（★ v0.89：三角洲式容器陈列）。
##
## 用户裁决：
##   · **v0.88**：左栏 = 干员数据；右栏 = 开盒结果；每件先「查询中…」再揭示；
##     全部揭示后金币数字从 0 递增到合计价值；浮层全屏遮盖。
##   · **v0.89**："盲盒结果的显示类似三角洲开容器的设计"——右栏换成一个**格子容器**：
##     物品**按自己的尺寸占格**摆进容器、逐件带**扫描带 + 搜索进度**、揭示后显示
##     **图像 / 名称 / 金币价**，容器顶部一条**总搜索进度条**（`LootContainerGrid`）。
##
## 布局：
##   · 左栏 = 干员（等级 / 路线 / 排除 / 出战状态 + 本次开盒摘要）；
##   · 右栏 = 开盒所得：标题（可带盲盒品质）+ 总搜索进度条 + **容器格子** + 合计价值；
##   · 容器里的每块 = 一件开出的物品（**不聚合**，同种物品也一件一块，跟三角洲一致）。
##
## 时序（`play()` 之后）：容器逐件搜索（`REVEAL_STEP` 一件）→ 停 `FINISH_PAUSE` →
## `COUNT_UP_SECS` 内金币数从 0 递增到合计价值（光晕 / 扩散环 / 金屑）→ 发 `finished`。
## 测试里不想等动画就调 `finish_now()`。
##
## 纪律（与 `GameMenuOverlay` 同一套）：
##   · 本类**只画、只播动画**：数据全部由 Model 算好经 `play()` 传入，**不改任何业务数据**；
##   · 关闭只发 `closed` 信号，不做流程 / 存档动作（那是 11 / 16 的事）；
##   · 颜色 / 字号 / 间距一律取 `UiTokens`，不写裸数值字号；
##   · **不暂停场景树**：本作没有需要暂停的实时模拟，浮层只需要挡住输入。
class_name BoxResultOverlay
extends Control

## 玩家按「关闭」（或外部调 `close()`）。**本类不做任何业务动作**。
signal closed
## 搜索 + 金币递增全部播完。
signal finished

# ── 时序 ──────────────────────────────────────────────────────────────────────
## 每件物品的搜索用时（也是相邻两件的开始间隔）。
const REVEAL_STEP := 0.16
## 第一件开始搜索前的停顿（让玩家先看到"容器"再开始搜）。
const FIRST_SEARCH_DELAY := 0.22
## 最后一件搜完 → 开始数金币的停顿（秒）。
const FINISH_PAUSE := 0.22
## 金币数字从 0 数到合计价值的时长（秒）。
const COUNT_UP_SECS := 0.9


# ══════════════════════════════════════════════════════════════════════════════
#  金币特效层
# ══════════════════════════════════════════════════════════════════════════════

## 金币特效层（浮在整个浮层最上面，只画光、不吃输入）：
##   · 中心光晕（随 `t` 变淡）；
##   · 三圈向外扩散的圆环；
##   · 一圈金屑（固定种子 ⇒ 每次形状一致，不抖）。
class FxLayer extends Control:
	var origin := Vector2.ZERO
	var t := 0.0
	var active := false

	var _sparkles: Array[Vector2] = []
	var _angles: Array[float] = []
	var _radii: Array[float] = []


	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var rng := RandomNumberGenerator.new()
		rng.seed = 20261206   # 固定种子：特效形状每次都一样
		for i in 16:
			_angles.append(rng.randf_range(0.0, TAU))
			_radii.append(rng.randf_range(0.35, 1.0))
			_sparkles.append(Vector2(cos(_angles[i]), sin(_angles[i])) * _radii[i])


	func _draw() -> void:
		if not active:
			return
		var c := origin
		var gold := UiTokens.GOLD
		var p := clampf(t, 0.0, 1.0)

		# ① 中心光晕
		draw_circle(c, 90.0 + 70.0 * p, Color(gold.r, gold.g, gold.b, 0.14 * (1.0 - p * 0.6)))

		# ② 三圈扩散圆环（相位错开，读起来像"钱在涨"）
		for i in 3:
			var ring := fposmod(p * 1.5 + float(i) / 3.0, 1.0)
			var radius := 36.0 + ring * 170.0
			var alpha := 0.55 * (1.0 - ring)
			draw_arc(c, radius, 0.0, TAU, 64, Color(gold.r, gold.g, gold.b, alpha), 2.0, true)

		# ③ 金屑（从中心往外飞、同时变淡）
		for i in _sparkles.size():
			var fly := fposmod(p * 1.8 + _radii[i], 1.0)
			var pos := c + _sparkles[i] * (26.0 + fly * 130.0)
			var r := 2.6 * (1.0 - fly) + 0.4
			draw_circle(pos, r, Color(1.0, 0.95, 0.72, 0.85 * (1.0 - fly)))


# ══════════════════════════════════════════════════════════════════════════════
#  状态
# ══════════════════════════════════════════════════════════════════════════════

var _built := false
var _dim: ColorRect
var _frame: PanelContainer
var _note: Label
var _close_btn: Button
## ★ v0.90：跳过搜索动画（不想等 25 件 × 0.16s 时直接看结果）
var _skip_btn: Button

var _operator_level: Label
var _operator_status: Label
var _operator_route: Label
var _operator_bans: Label
## ★ v0.90：排除的 40% 空手代价（与主界面同一份说明）
var _operator_effect: Label
var _summary_opened: Label
var _summary_got: Label
var _summary_voids: Label
var _summary_mailed: Label

var _results_title: Label
var _results_count: Label
var _progress: ProgressBar
var _grid: LootContainerGrid
var _gold_lbl: Label
var _foot_note: Label
var _fx: FxLayer

var _total := 0
var _displayed := 0
var _playing := false

var _seq: Tween = null
var _fx_tween: Tween = null
var _pulse: Tween = null


func _ready() -> void:
	_build()


## 浮层盖住一切 ⇒ **Esc 由它自己消费**（关掉浮层），不漏给游戏菜单
## （否则"关了结果浮层却看见菜单"——那层菜单是在结果浮层背后被打开的）。
func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


# ══════════════════════════════════════════════════════════════════════════════
#  对外接口
# ══════════════════════════════════════════════════════════════════════════════

## 播放一次开盒结果。
## `items` = Model 的 `open_blocks`（**一件一块**：`{item_id, name, quality_no, size, value, icon, mailed}`）；
## `operator` = Model 的 `snapshot()["operator"]`；`summary` = Model 的 `open_summary`。
func play(items: Array, note: String, foot_note: String, total_value: int,
		operator: Dictionary, summary: Dictionary) -> void:
	_build()
	_stop_animations()
	_total = maxi(total_value, 0)
	_displayed = 0
	_gold_lbl.text = "0 金币"
	_gold_lbl.scale = Vector2.ONE
	_gold_lbl.modulate = Color.WHITE
	_note.text = note
	_foot_note.text = foot_note
	_apply_operator(operator)
	_apply_summary(summary)
	_progress.visible = false
	_progress.value = 0.0
	_grid.setup(items)
	_results_title.text = "开盒所得"
	var box_quality := int(summary.get("box_quality", 0))
	if box_quality > 0:
		_results_title.text = "开盒所得 · 品质 %d 盲盒" % box_quality
	_results_count.text = "%d 件" % _grid.block_count()
	visible = true
	_fx_set_active(false)
	if _grid.block_count() == 0:
		_skip_btn.visible = false
		_set_gold(0.0)
		_playing = false
		finished.emit()
		return
	_playing = true
	_skip_btn.visible = true
	_progress.visible = true
	_progress.value = 0.0
	_results_count.text = "搜索中 0 / %d" % _grid.block_count()
	_grid.begin(REVEAL_STEP, FIRST_SEARCH_DELAY)


## 一次性播完（搜索全部完成 + 金币直接落到合计价值）。测试用；玩家路径不会调用。
func finish_now() -> void:
	_build()
	_stop_animations()
	_grid.finish_now()
	_skip_btn.visible = false
	_progress.value = 100.0
	_progress.visible = false
	_results_count.text = "%d 件" % _grid.block_count()
	_set_gold(float(_total))
	_fx_set_active(false)
	_playing = false
	finished.emit()


## 关闭浮层（隐藏 + 停掉动画）。业务动作由订阅 `closed` 的外部执行。
func close() -> void:
	_stop_animations()
	_fx_set_active(false)
	visible = false
	closed.emit()


func is_open() -> bool:
	return visible


func is_playing() -> bool:
	return _playing


## 已搜到（不再是「搜索中…」）的件数。
func revealed_count() -> int:
	_build()
	return _grid.revealed_count()


## 本次开出的件数（一件一块）。
func item_count() -> int:
	_build()
	return _grid.block_count()


## 当前显示的金币数字（递增过程中的中间值）。
func displayed_total() -> int:
	return _displayed


func total_value() -> int:
	return _total


func gold_text() -> String:
	_build()
	return _gold_lbl.text


## 整容器搜索进度（0..1）。
func search_progress() -> float:
	_build()
	return _grid.progress()


func is_search_progress_visible() -> bool:
	_build()
	return _progress.visible


func close_button() -> Button:
	_build()
	return _close_btn


## ★ v0.90：跳过搜索动画的按钮（测试 / 外部联动用）。
func skip_button() -> Button:
	_build()
	return _skip_btn


## 容器格子控件（测试 / 外部联动用）。
func container() -> LootContainerGrid:
	_build()
	return _grid


## `container()` 的别名（旧调用方沿用的名字）。
func grid() -> LootContainerGrid:
	return container()


## 浮层是否铺满视口（"遮盖所有内容"的判据）。
func covers_viewport(size_px: Vector2) -> bool:
	_build()
	return _dim != null and _frame != null \
		and _dim.size.distance_to(size_px) < 1.0 \
		and _frame.size.distance_to(size_px) < 1.0


# ══════════════════════════════════════════════════════════════════════════════
#  构建
# ══════════════════════════════════════════════════════════════════════════════

func _build() -> void:
	if _built:
		return
	_built = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_FULL_RECT)
	z_index = 100

	# ① 暗底：兜底遮住视口（面板本身也不透明，暗底只在面板未铺满的极端帧可见）
	_dim = ColorRect.new()
	_dim.name = "Dim"
	_dim.color = Color(UiTokens.BG.r, UiTokens.BG.g, UiTokens.BG.b, 0.92)
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_dim)

	# ② 全幅面板：**铺满视口**（用户裁决：浮层遮盖所有内容），不是居中对话框
	_frame = PanelContainer.new()
	_frame.name = "Frame"
	_frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	_frame.add_theme_stylebox_override("panel", _panel_style())
	add_child(_frame)

	var layout := VBoxContainer.new()
	layout.name = "Layout"
	layout.add_theme_constant_override("separation", int(UiTokens.SP_M))
	_frame.add_child(layout)

	# ── ③ 标题行：开盒结果 + 关闭 ──────────────────────────────────────────────
	var header := HBoxContainer.new()
	header.name = "Header"
	header.add_theme_constant_override("separation", int(UiTokens.SP_M))
	layout.add_child(header)

	var title := _label("开盒结果", UiTokens.FONT_XL, UiTokens.TEXT)
	title.name = "Title"
	header.add_child(title)

	var head_spacer := Control.new()
	head_spacer.name = "HeadSpacer"
	head_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(head_spacer)

	_skip_btn = _secondary_button("跳过")
	_skip_btn.name = "SkipButton"
	_skip_btn.pressed.connect(finish_now)
	header.add_child(_skip_btn)

	_close_btn = UiKit.primary_button("关闭")
	_close_btn.name = "CloseButton"
	_close_btn.pressed.connect(close)
	header.add_child(_close_btn)

	# ── ④ 一句话说明（共开 N 次 / void 几次）──────────────────────────────────
	_note = _label("", UiTokens.FONT_M, UiTokens.TEXT_DIM)
	_note.name = "Note"
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	layout.add_child(_note)

	# ── ⑤ 两栏：左 = 干员数据；右 = 三角洲式容器 ──────────────────────────────
	var columns := HBoxContainer.new()
	columns.name = "Columns"
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", int(UiTokens.SP_L))
	layout.add_child(columns)

	_build_left_column(columns)
	_build_right_column(columns)

	# ⑥ 金币特效层（最上面，只画不吃输入）
	_fx = FxLayer.new()
	_fx.name = "Fx"
	_fx.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_fx)


## 左栏：干员的数据（只读展示；口径全部来自 Model 的 `operator` 块）。
func _build_left_column(parent: HBoxContainer) -> void:
	var left := VBoxContainer.new()
	left.name = "Left"
	left.custom_minimum_size = Vector2(340, 0)
	left.add_theme_constant_override("separation", int(UiTokens.SP_S))
	parent.add_child(left)

	var op_title := _label("干员", UiTokens.FONT_L, UiTokens.TEXT)
	op_title.name = "OperatorTitle"
	left.add_child(op_title)

	_operator_level = _label("Lv.1", UiTokens.FONT_M, UiTokens.TEXT)
	_operator_level.name = "OperatorLevel"
	left.add_child(_operator_level)

	_operator_status = _label("未出战", UiTokens.FONT_M, UiTokens.TEXT_DIM)
	_operator_status.name = "OperatorStatus"
	left.add_child(_operator_status)

	_operator_route = _label("路线：—", UiTokens.FONT_M, UiTokens.TEXT)
	_operator_route.name = "OperatorRoute"
	left.add_child(_operator_route)

	_operator_bans = _label("排除：无", UiTokens.FONT_M, UiTokens.TEXT_DIM)
	_operator_bans.name = "OperatorBans"
	_operator_bans.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(_operator_bans)

	_operator_effect = _label("", UiTokens.FONT_S, UiTokens.TEXT_DIM)
	_operator_effect.name = "OperatorEffect"
	_operator_effect.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(_operator_effect)

	var sep := HSeparator.new()
	sep.name = "Sep"
	left.add_child(sep)

	var sum_title := _label("本次开盒", UiTokens.FONT_L, UiTokens.TEXT)
	sum_title.name = "SummaryTitle"
	left.add_child(sum_title)

	_summary_opened = _label("开盒次数 0", UiTokens.FONT_M, UiTokens.TEXT_DIM)
	_summary_opened.name = "SummaryOpened"
	left.add_child(_summary_opened)

	_summary_got = _label("取得物品 0 件", UiTokens.FONT_M, UiTokens.TEXT_DIM)
	_summary_got.name = "SummaryGot"
	left.add_child(_summary_got)

	_summary_voids = _label("void 0 次", UiTokens.FONT_M, UiTokens.TEXT_DIM)
	_summary_voids.name = "SummaryVoids"
	left.add_child(_summary_voids)

	_summary_mailed = _label("存入邮件 0 件", UiTokens.FONT_M, UiTokens.TEXT_DIM)
	_summary_mailed.name = "SummaryMailed"
	left.add_child(_summary_mailed)

	var spacer := Control.new()
	spacer.name = "LeftSpacer"
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_child(spacer)


## 右栏：三角洲式容器（格子箱）+ 总搜索进度 + 合计价值。
##
## 容器宽度**贴着格子箱**（LootContainerGrid.COLUMNS 格 × CELL + 内边距），整块内容在右栏里**居中**——
## 三角洲的容器就是面板中间一个"箱子"，不是拉满整栏的一片空地。
func _build_right_column(parent: HBoxContainer) -> void:
	var right := VBoxContainer.new()
	right.name = "Right"
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", int(UiTokens.SP_S))
	parent.add_child(right)

	var box_width := float(LootContainerGrid.COLUMNS) * LootContainerGrid.CELL \
		+ 2.0 * float(UiTokens.SP_S)

	# 容器 + 标题 + 合计：同一个居中的竖列（宽度 = 容器宽度）
	var loot := VBoxContainer.new()
	loot.name = "LootColumn"
	loot.custom_minimum_size = Vector2(box_width, 0.0)
	loot.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	loot.size_flags_vertical = Control.SIZE_EXPAND_FILL
	loot.add_theme_constant_override("separation", int(UiTokens.SP_S))
	right.add_child(loot)

	var title_row := HBoxContainer.new()
	title_row.name = "ResultsTitle"
	title_row.add_theme_constant_override("separation", int(UiTokens.SP_S))
	loot.add_child(title_row)

	_results_title = _label("开盒所得", UiTokens.FONT_L, UiTokens.TEXT)
	_results_title.name = "Title"
	title_row.add_child(_results_title)

	_results_count = _label("0 件", UiTokens.FONT_S, UiTokens.TEXT_DIM)
	_results_count.name = "Count"
	_results_count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_row.add_child(_results_count)

	var title_spacer := Control.new()
	title_spacer.name = "TitleSpacer"
	title_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_row.add_child(title_spacer)

	# 三角洲式：容器顶部一条总搜索进度（搜索时可见，搜完收起）
	_progress = ProgressBar.new()
	_progress.name = "SearchProgress"
	_progress.min_value = 0.0
	_progress.max_value = 100.0
	_progress.value = 0.0
	_progress.show_percentage = false
	_progress.custom_minimum_size = Vector2(box_width, 8.0)
	_progress.visible = false
	_progress.add_theme_stylebox_override("background", _bar_style(UiTokens.SURFACE_ALT))
	_progress.add_theme_stylebox_override("fill", _bar_style(UiTokens.ACCENT))
	loot.add_child(_progress)

	# 容器：深底 + 格子 + 物品按尺寸占格
	var container_panel := PanelContainer.new()
	container_panel.name = "Container"
	container_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	container_panel.add_theme_stylebox_override("panel", _container_style())
	loot.add_child(container_panel)

	var scroll := ScrollContainer.new()
	scroll.name = "Scroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	container_panel.add_child(scroll)

	var center := CenterContainer.new()
	center.name = "Center"
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)

	_grid = LootContainerGrid.new()
	_grid.name = "Grid"
	_grid.block_revealed.connect(_on_block_revealed)
	_grid.search_progress.connect(_on_search_progress)
	_grid.search_finished.connect(_on_search_finished)
	center.add_child(_grid)

	var foot := HBoxContainer.new()
	foot.name = "Foot"
	foot.add_theme_constant_override("separation", int(UiTokens.SP_M))
	loot.add_child(foot)

	var caption := _label("合计价值", UiTokens.FONT_M, UiTokens.TEXT_DIM)
	caption.name = "TotalCaption"
	caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	foot.add_child(caption)

	_gold_lbl = _label("0 金币", UiTokens.FONT_XL, UiTokens.GOLD)
	_gold_lbl.name = "Gold"
	foot.add_child(_gold_lbl)

	_foot_note = _label("", UiTokens.FONT_S, UiTokens.TEXT_DIM)
	_foot_note.name = "FootNote"
	_foot_note.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	foot.add_child(_foot_note)


func _panel_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = UiTokens.SURFACE
	sb.border_color = UiTokens.BORDER
	sb.set_border_width_all(int(UiTokens.BORDER_W))
	# 全幅面板不收圆角：它铺满视口，圆角会在四角漏出底下的页面
	sb.set_corner_radius_all(0)
	sb.content_margin_left = UiTokens.SP_XL
	sb.content_margin_right = UiTokens.SP_XL
	sb.content_margin_top = UiTokens.SP_L
	sb.content_margin_bottom = UiTokens.SP_L
	return sb


## 容器外框（三角洲式：比页面深的面 + 细边）。
func _container_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = UiTokens.SURFACE_ALT
	sb.border_color = UiTokens.BORDER
	sb.set_border_width_all(int(UiTokens.BORDER_W))
	sb.set_corner_radius_all(int(UiTokens.RADIUS))
	sb.content_margin_left = UiTokens.SP_S
	sb.content_margin_right = UiTokens.SP_S
	sb.content_margin_top = UiTokens.SP_S
	sb.content_margin_bottom = UiTokens.SP_S
	return sb


func _bar_style(color: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(3)
	return sb


func _label(text: String, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	return l


func _secondary_button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", UiTokens.FONT_M)
	return b


# ══════════════════════════════════════════════════════════════════════════════
#  搜索进度 / 金币递增 + 特效
# ══════════════════════════════════════════════════════════════════════════════

func _on_block_revealed(_index: int) -> void:
	_results_count.text = "搜索中 %d / %d" % [_grid.revealed_count(), _grid.block_count()]


func _on_search_progress(ratio: float) -> void:
	_progress.value = clampf(ratio, 0.0, 1.0) * 100.0
	if ratio >= 0.999:
		_progress.visible = false


## 搜完 ⇒ 停一小会儿再数金币（三角洲式：搜完才给总价）。
func _on_search_finished() -> void:
	_progress.visible = false
	_progress.value = 100.0
	_results_count.text = "%d 件" % _grid.block_count()
	_seq = create_tween()
	_seq.tween_interval(FINISH_PAUSE)
	_seq.tween_callback(_start_count_up)


func _start_count_up() -> void:
	if _total <= 0:
		_set_gold(0.0)
		_playing = false
		finished.emit()
		return
	_fx_set_active(true)
	_fx.t = 0.0
	_update_fx_origin()
	_fx.queue_redraw()
	_fx_tween = create_tween()
	_fx_tween.tween_method(_set_fx, 0.0, 1.0, COUNT_UP_SECS)
	_fx_tween.parallel().tween_method(_set_gold, 0.0, float(_total), COUNT_UP_SECS) \
		.set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	_fx_tween.tween_callback(_on_count_up_done)


func _on_count_up_done() -> void:
	_skip_btn.visible = false
	_set_gold(float(_total))
	_fx_set_active(false)
	_playing = false
	_pulse_gold()
	finished.emit()


## 金币数字 = **从 0 递增到合计价值**（每帧由 Tween 回填整数值）。
func _set_gold(v: float) -> void:
	_displayed = clampi(int(round(v)), 0, _total)
	_gold_lbl.text = "%d 金币" % _displayed


func _set_fx(v: float) -> void:
	if _fx == null:
		return
	_fx.t = clampf(v, 0.0, 1.0)
	_fx.active = true
	_update_fx_origin()
	_fx.queue_redraw()


## 把特效锚到金币数字的中心（全局坐标 → 特效层局部坐标）。
func _update_fx_origin() -> void:
	if _fx == null or _gold_lbl == null:
		return
	_fx.origin = _gold_lbl.get_global_rect().get_center() - _fx.get_global_rect().position


func _fx_set_active(v: bool) -> void:
	if _fx == null:
		return
	_fx.active = v
	if not v:
		_fx.t = 0.0
	_fx.queue_redraw()


## 收尾：金币数字弹一下 + 亮金 → 回正常色。
func _pulse_gold() -> void:
	_gold_lbl.pivot_offset = _gold_lbl.size * 0.5
	_pulse = create_tween()
	_pulse.tween_property(_gold_lbl, "scale", Vector2(1.18, 1.18), 0.12) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_pulse.parallel().tween_property(_gold_lbl, "modulate", Color(1.6, 1.4, 0.9, 1.0), 0.12)
	_pulse.tween_property(_gold_lbl, "scale", Vector2.ONE, 0.2) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_pulse.parallel().tween_property(_gold_lbl, "modulate", Color.WHITE, 0.2)


# ══════════════════════════════════════════════════════════════════════════════
#  杂项
# ══════════════════════════════════════════════════════════════════════════════

func _apply_operator(op: Dictionary) -> void:
	_operator_level.text = String(op.get("level", "Lv.1"))
	var active := bool(op.get("active", false))
	_operator_status.text = "出战中" if active else "未出战"
	_operator_status.add_theme_color_override("font_color", UiTokens.OK if active else UiTokens.TEXT_DIM)
	_operator_route.text = "路线：%s" % String(op.get("route", "—"))
	_operator_bans.text = String(op.get("bans", "排除：无"))
	_operator_effect.text = String(op.get("effect_text", ""))


func _apply_summary(summary: Dictionary) -> void:
	_summary_opened.text = "开盒次数 %d" % int(summary.get("opened", 0))
	_summary_got.text = "取得物品 %d 件" % int(summary.get("got", 0))
	_summary_voids.text = "空手 %d 次" % int(summary.get("voids", 0))
	_summary_mailed.text = "存入邮件 %d 件" % int(summary.get("mailed", 0))


func _stop_animations() -> void:
	_playing = false
	if _seq != null and _seq.is_valid():
		_seq.kill()
	if _fx_tween != null and _fx_tween.is_valid():
		_fx_tween.kill()
	if _pulse != null and _pulse.is_valid():
		_pulse.kill()
	_seq = null
	_fx_tween = null
	_pulse = null
	if _grid != null:
		_grid.cancel()
