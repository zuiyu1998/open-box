## 许愿机 —— View（★ v0.30 MVC；★ v0.41 三栏重构）。
##
## **只渲染 + 只转发输入**：
##   · `render(snapshot)` 把 Model 算好的 `Dictionary` 画到控件上（**View 不自己算任何数**）；
##   · 控件的输入只 `emit` 信号，业务一律由 Controller → Model 处理。
##
## **★ v0.41 布局（从左至右三栏）**：
##   · **左栏** = 许愿机的操作部分：顶层**盲盒选择** / 中层**模块镶嵌** / 下层**生成物品显示**；
##   · **中栏** = **干员**（出战切换 + 等级 / 路线 / 排除目标）；
##   · **右栏** = 上层**盲盒信息**（使用次数 + 数学期望）/ 下层**三个开启按钮**
##     （开启一次 / 开启 10 次 / 开启全部）。
##   设备身份（名字 / 等级 / 效果 / 原石 / 升级）原本在顶部 `Header` 横条；
##   ★ v0.93（用户裁决）：**Header 整条删除**，页面只剩三栏；只把「升级」按钮留在右栏底部。
##
## ★ **v0.30.1（方案 1）**：Controller 用 `call_deferred("refresh")` 把首次 `render` 推迟到
##   **本帧所有 `_ready` 都跑完**之后 ⇒ 本类的 `@onready` 一定已就绪。
class_name WishMachineView
extends VBoxContainer

signal upgrade_requested
## `times`：1 / 10；**0 = 开启全部**（由 Model 解释成"该盒剩余次数"）。
signal open_requested(times: int)
signal slot_clicked(slot: int)
## ★ v0.78：在浮层里选中某个模块 ⇒ 镶进"刚才点的那个空位"
## ★ v0.90：只发"想镶"，真正落地前由 Controller 弹确认（不可逆 + 扣寿命）
signal module_picked(module_id: StringName)
## ★ v0.44：`unsocket_requested` 已随"拆卸"一起删除——**模块镶上即永久锁定**。
## ★ v0.45：池子成员与三态（可编辑字段，不走模块）
## ★ v0.51：浮层的排序变了（0 池内顺序 / 1 概率 / 2 价值 / 3 售价）
signal pool_sort_requested(mode: int)
## ★ v0.52b：请求打开池子数据浮层——**先 refresh 再开**，保证打开时看到的是当前数据
signal pool_data_requested
signal operator_toggle_requested
## 选中的盲盒变了（右栏信息 / 中栏位子都要跟着重算）。
signal box_button_clicked
## ★ v0.79：在浮层里选中某个盒子
signal box_chosen(index: int)
signal box_changed
## ★ v0.90：确认浮层的两个结果（动作由 Controller 落地）
signal confirm_accepted
signal confirm_cancelled
## ★ v0.90：回看上一次开盒结果
signal last_result_requested

## ★ v0.93：顶层 Header 已删除（设备名 / 描述 / 等级 / 效果 / 原石不再占版面）；
## 只留"升级"这个动作，放到右栏底部。
@onready var _upgrade_btn: Button = $Columns/Right/UpgradeButton

@onready var _box_btn: Button = $Columns/Middle/BoxSection/BoxButton
## ★ v1.02：中栏不再显示盲盒文字，改为扭蛋机立绘；点击立绘打开选择浮层。
@onready var _gacha: GachaMachineArt = $Columns/Middle/MachineBg
## ★ v1.02：看池子的入口进"盲盒详情"（右栏）。
@onready var _pool_btn: Button = $Columns/Right/InfoPanel/InfoBody/PoolButton
## ★ v1.02：模块区默认展示 10 个占位（前 N 位可用，其余为扩展占位）。
const SLOT_PLACEHOLDERS := 10

## ★ v0.79：当前选中的盒子下标（View 自己持有——浮层选完由它记）
var _selected_box: int = 0
# ★ v0.79：盲盒选择浮层
@onready var _box_overlay: Control = $BoxOverlayLayer/BoxOverlay
@onready var _box_note: Label = $BoxOverlayLayer/BoxOverlay/Frame/Body/Note
@onready var _box_rows: VBoxContainer = $BoxOverlayLayer/BoxOverlay/Frame/Body/Scroll/Rows
@onready var _box_close: Button = $BoxOverlayLayer/BoxOverlay/Frame/Body/CloseButton
@onready var _slot_row: GridContainer = $Columns/Middle/ModuleSection/SlotRow
## ★ v0.50：池子数据浮层（用 `CanvasLayer` 承载，容器的排版不会碰到它）
@onready var _overlay: Control = $PoolOverlayLayer/PoolOverlay
## ★ v0.90：池子浮窗外框（开浮层时按行数收高度，避免一整屏空白）
@onready var _pool_frame: PanelContainer = $PoolOverlayLayer/PoolOverlay/Frame
## ★ v0.88：**开盒结果浮层**（`src/flow/ui/box_result_overlay.gd`）——
##   左干员数据 / 右仓库式结果陈列 / 逐件"查询中…"→揭示 / 金币从 0 递增。
##   本类只转发：数据由 Model 算好，浮层自己只画、只播动画。
@onready var _res_overlay: BoxResultOverlay = $ResultOverlayLayer/ResultOverlay
# ★ v0.78：模块选择浮层（点空位后弹出）
@onready var _mod_overlay: Control = $ModuleOverlayLayer/ModuleOverlay
@onready var _mod_note: Label = $ModuleOverlayLayer/ModuleOverlay/Frame/Body/Note
@onready var _mod_rows: VBoxContainer = $ModuleOverlayLayer/ModuleOverlay/Frame/Body/Scroll/Rows
@onready var _mod_close: Button = $ModuleOverlayLayer/ModuleOverlay/Frame/Body/CloseButton
@onready var _ov_note: Label = $PoolOverlayLayer/PoolOverlay/Frame/Body/Note
@onready var _ov_rows: VBoxContainer = $PoolOverlayLayer/PoolOverlay/Frame/Body/Scroll/Rows
@onready var _ov_totals: Label = $PoolOverlayLayer/PoolOverlay/Frame/Body/Totals
@onready var _ov_close: Button = $PoolOverlayLayer/PoolOverlay/Frame/Body/CloseButton
## ★ v0.51：浮层排序
@onready var _ov_sort: OptionButton = $PoolOverlayLayer/PoolOverlay/Frame/Body/SortRow/SortPicker

@onready var _op_level: Label = $OperatorTooltipLayer/OperatorTooltip/Body/TitleRow/OperatorLevel
@onready var _op_status: Label = $OperatorTooltipLayer/OperatorTooltip/Body/StatusRow/OperatorStatus
@onready var _op_route: Label = $OperatorTooltipLayer/OperatorTooltip/Body/Stats/RouteRow/OperatorRoute
@onready var _op_bans: Label = $OperatorTooltipLayer/OperatorTooltip/Body/Stats/BansBlock/OperatorBans
@onready var _op_toggle: Button = $OperatorTooltipLayer/OperatorTooltip/Body/OperatorToggle

@onready var _info_chips: VBoxContainer = $Columns/Right/InfoPanel/InfoBody/InfoChips
## ★ v0.81：数字卡（运行期由 `UiKit.stat_chip()` 建；这里只留值 Label）
var _chip_uses: Label = null
var _chip_gross: Label = null
var _chip_net: Label = null
## ★ v0.90：开盒成本（原石/次 + 剩余合计）——玩家在按按钮前必须看到价格
var _chip_cost: Label = null
@onready var _open_one: Button = $Columns/Middle/OpenButtons/OpenOne
@onready var _open_ten: Button = $Columns/Middle/OpenButtons/OpenTen
@onready var _open_all: Button = $Columns/Middle/OpenButtons/OpenAll
## ★ v0.90：开不了的原因（等级 / 原石 / 次数）与"回看上次结果"
@onready var _last_result_btn: Button = $Columns/Middle/LastResultButton
## ★ v0.90：干员效果说明（排除的 40% 空手代价）
@onready var _op_effect: Label = $OperatorTooltipLayer/OperatorTooltip/Body/Stats/EffectBlock/OperatorEffect
## ★ v0.95：干员列只显示肖像；等级 / 路线 / 排除 / 出战按钮都在悬停浮层里。
@onready var _portrait: OperatorPortrait = $Columns/Left/Portrait
@onready var _op_hover: PanelContainer = $OperatorTooltipLayer/OperatorTooltip
## ★ v0.99：tooltip 延迟收起计时器（鼠标从肖像移到 tooltip 上时不被立刻收掉）。
var _tooltip_timer: Timer = null
## 显示时记录的光标位置（等一帧布局后再按它定位）。
var _tooltip_anchor := Vector2.ZERO
## 上一次 tooltip 定位的光标位置（跟随光标时用 3px 阈值防抖）。
var _last_tooltip_anchor := Vector2(-10000.0, -10000.0)
## ★ v0.90：不可逆动作确认浮层
@onready var _confirm_overlay: ConfirmOverlay = $ConfirmOverlayLayer/ConfirmOverlay


func _ready() -> void:
	if _mod_close != null:
		_mod_close.pressed.connect(hide_module_overlay)
	if _box_close != null:
		_box_close.pressed.connect(hide_box_overlay)
	if _ov_close != null:
		_ov_close.pressed.connect(hide_pool_overlay)
	_build_info_chips()
	# ★ v0.90：主行动要有主行动的样式（原来三个开盒按钮与只读卡片长得一样）
	_style_primary(_open_one)
	_upgrade_btn.pressed.connect(func() -> void: upgrade_requested.emit())
	_open_one.pressed.connect(func() -> void: open_requested.emit(1))
	_open_ten.pressed.connect(func() -> void: open_requested.emit(10))
	_open_all.pressed.connect(func() -> void: open_requested.emit(0))
	# ★ v0.50：浮层的开 / 关**完全在 View 内部**——它不改任何数据，不需要绕 Model / Controller
	_pool_btn.pressed.connect(func() -> void: pool_data_requested.emit())
	_ov_sort.item_selected.connect(func(i: int) -> void: pool_sort_requested.emit(i))
	_op_toggle.pressed.connect(func() -> void: operator_toggle_requested.emit())
	_box_btn.pressed.connect(func() -> void: box_button_clicked.emit())
	_last_result_btn.pressed.connect(func() -> void: last_result_requested.emit())
	if _confirm_overlay != null:
		_confirm_overlay.confirmed.connect(func() -> void: confirm_accepted.emit())
		_confirm_overlay.cancelled.connect(func() -> void: confirm_cancelled.emit())
	# ★ v0.99：干员 tooltip 独立成 CanvasLayer，按鼠标位置显示（标准 tooltip 逻辑）
	if _portrait != null and _op_hover != null:
		_tooltip_timer = Timer.new()
		_tooltip_timer.one_shot = true
		_tooltip_timer.wait_time = 0.18
		add_child(_tooltip_timer)
		_tooltip_timer.timeout.connect(_on_tooltip_timeout)
		_portrait.mouse_entered.connect(_show_operator_hover)
		_portrait.mouse_exited.connect(_start_tooltip_hide)
		_portrait.gui_input.connect(_on_portrait_gui_input)
		_op_hover.mouse_entered.connect(_cancel_tooltip_hide)
		_op_hover.mouse_exited.connect(_start_tooltip_hide)
		visibility_changed.connect(func() -> void:
			if not is_visible_in_tree():
				_hide_operator_hover())
	# ★ v0.90：点暗底 = 关闭，与 Esc 一致（原来四个浮层只能点按钮）
	_wire_backdrop($BoxOverlayLayer/BoxOverlay/Backdrop, hide_box_overlay)
	_wire_backdrop($ModuleOverlayLayer/ModuleOverlay/Backdrop, hide_module_overlay)
	_wire_backdrop($PoolOverlayLayer/PoolOverlay/Backdrop, hide_pool_overlay)


## 鼠标进入肖像：在光标附近显示 tooltip（右/下优先，越界翻到左/上）。
func _show_operator_hover() -> void:
	if _op_hover == null:
		return
	# 从 tooltip 回到肖像时不要重播"透明 → 布局 → 显示"，否则会闪一下。
	if _op_hover.visible and _op_hover.modulate.a >= 0.99:
		_cancel_tooltip_hide()
		_last_tooltip_anchor = get_global_mouse_position()
		_place_operator_tooltip(_last_tooltip_anchor)
		return
	_cancel_tooltip_hide()
	_tooltip_anchor = get_global_mouse_position()
	_last_tooltip_anchor = _tooltip_anchor
	# 先给一个"宽 360、高 100"的临时尺寸并透明显示，等一帧让 autowrap 按 360 宽重排，
	# 否则隐藏状态下标签按 0 宽换行，min 高会算成几千像素。
	_op_hover.visible = true
	_op_hover.modulate.a = 0.0
	_op_hover.size = Vector2(360.0, 100.0)
	_present_tooltip.call_deferred()


func _present_tooltip() -> void:
	if _op_hover == null or not _op_hover.visible:
		return
	await get_tree().process_frame
	_op_hover.reset_size()
	_place_operator_tooltip(_tooltip_anchor)
	_op_hover.modulate.a = 1.0


## 标准 tooltip 定位：光标 + 18px 偏移；右边/下边放不下就翻到左/上，最后夹在视口内。
func _place_operator_tooltip(at: Vector2) -> void:
	if _op_hover == null:
		return
	var sz := _op_hover.size
	if sz.x <= 0.0 or sz.y <= 0.0:
		_op_hover.reset_size()
		sz = _op_hover.size
	var vp := get_viewport_rect().size
	var pos := at + Vector2(18.0, 18.0)
	if pos.x + sz.x > vp.x - 12.0:
		pos.x = at.x - sz.x - 18.0
	if pos.y + sz.y > vp.y - 12.0:
		pos.y = at.y - sz.y - 18.0
	pos.x = clampf(pos.x, 12.0, maxf(12.0, vp.x - sz.x - 12.0))
	pos.y = clampf(pos.y, 12.0, maxf(12.0, vp.y - sz.y - 12.0))
	_op_hover.global_position = pos


## 光标方案：鼠标在肖像上移动时 tooltip 跟着光标走；鼠标已移到 tooltip 上则冻结（方便点按钮）。
func _on_portrait_gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseMotion):
		return
	if _op_hover == null or not _op_hover.visible:
		return
	var m := get_global_mouse_position()
	if _op_hover.get_global_rect().has_point(m):
		return
	if m.distance_to(_last_tooltip_anchor) < 3.0:
		return
	_last_tooltip_anchor = m
	_place_operator_tooltip(m)


## 鼠标离开肖像 / tooltip：延迟 0.18s 再收，给"从肖像移到 tooltip 上"留时间。
func _start_tooltip_hide() -> void:
	if _tooltip_timer != null:
		_tooltip_timer.start()


func _cancel_tooltip_hide() -> void:
	if _tooltip_timer != null:
		_tooltip_timer.stop()


func _on_tooltip_timeout() -> void:
	if _op_hover == null or not _op_hover.visible:
		return
	var m := get_global_mouse_position()
	if _portrait != null and _portrait.get_global_rect().has_point(m):
		return
	if _op_hover.get_global_rect().has_point(m):
		return
	_op_hover.visible = false


func _hide_operator_hover() -> void:
	_cancel_tooltip_hide()
	if _op_hover != null:
		_op_hover.visible = false


## ★ v0.90：Esc 关闭当前最上层的页面浮层（结果浮层 / 确认浮层自己处理 Esc）。
func _input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel"):
		return
	_hide_operator_hover()
	if _res_overlay != null and _res_overlay.is_open():
		return
	if _confirm_overlay != null and _confirm_overlay.is_open():
		return
	if _box_overlay != null and _box_overlay.visible:
		hide_box_overlay()
		get_viewport().set_input_as_handled()
		return
	if _mod_overlay != null and _mod_overlay.visible:
		hide_module_overlay()
		get_viewport().set_input_as_handled()
		return
	if _overlay != null and _overlay.visible:
		hide_pool_overlay()
		get_viewport().set_input_as_handled()


func _wire_backdrop(node: Control, action: Callable) -> void:
	if node == null:
		return
	node.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed \
				and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			action.call())


## 主行动按钮的强调样式（与 `UiKit.primary_button()` 同一套 token，避免再造一个新按钮）。
func _style_primary(b: Button) -> void:
	for state in ["normal", "hover", "pressed", "disabled"]:
		var sb := StyleBoxFlat.new()
		sb.set_corner_radius_all(int(UiTokens.RADIUS))
		sb.set_border_width_all(int(UiTokens.BORDER_W))
		sb.border_color = UiTokens.BORDER if state == "disabled" else UiTokens.ACCENT.darkened(0.25)
		sb.content_margin_left = UiTokens.SP_M
		sb.content_margin_right = UiTokens.SP_M
		sb.content_margin_top = UiTokens.SP_XS
		sb.content_margin_bottom = UiTokens.SP_XS
		match state:
			"normal":
				sb.bg_color = UiTokens.ACCENT
			"hover":
				sb.bg_color = UiTokens.ACCENT.lightened(0.10)
			"pressed":
				sb.bg_color = UiTokens.ACCENT.darkened(0.18)
			_:
				sb.bg_color = UiTokens.SURFACE_ALT
		b.add_theme_stylebox_override(state, sb)
	b.add_theme_color_override("font_color", Color("0b1220"))
	b.add_theme_color_override("font_hover_color", Color("0b1220"))
	b.add_theme_color_override("font_pressed_color", Color("0b1220"))
	b.add_theme_color_override("font_disabled_color", UiTokens.TEXT_DIM)


## 选中项下标（Controller 读走，转成 Model 的下标参数）。
var selected_index: int:
	get:
		return _selected_box


## ★ v0.79：浮层选中后由 Controller 调用（越界夹到 0）。
func set_selected_box(index: int) -> void:
	_selected_box = maxi(index, 0)
	box_changed.emit()

## 用 Model 的快照渲染（调用方保证 @onready 已就绪——见 Controller 的 call_deferred）。
func render(s: Dictionary) -> void:
	# ── 右栏 · 底部：设备升级（★ v0.93：不再显示设备名 / 等级 / 效果 / 原石）──
	_upgrade_btn.text = String(s.get("upgrade_text", "升级"))
	_upgrade_btn.disabled = bool(s.get("upgrade_disabled", true))

	# ── 中栏 · 盲盒选择 ──────────────────────────────────────────────────────
	var items: Array = s.get("box_items", [])
	_box_btn.tooltip_text = String(s.get("box_hint", "选择盲盒")) if items.is_empty() else "选择盲盒"
	_pool_btn.disabled = items.is_empty()
	if items.is_empty():
		if _gacha != null:
			_gacha.empty = true
	else:
		var cur: Dictionary = items[clampi(_selected_box, 0, items.size() - 1)]
		if _gacha != null:
			_gacha.empty = false
			_gacha.quality = int(cur.get("quality", 1))

	# ── 中栏 · 模块镶嵌 ──────────────────────────────────────────────────────
	# ★ v0.78：**逐位暴露**——每位一个按钮；空位可点（点了弹模块浮层）
	_render_slot_buttons(s.get("slot_items", []))

	# ── 池子数据浮层（★ v0.50）───────────────────────────────────────────────
	_ov_note.text = String(s.get("pool_table_note", ""))
	_ov_totals.text = String(s.get("pool_table_totals", ""))
	if _ov_sort.item_count == 0:
		for m in WishMachineModel.SORT_MODES:
			_ov_sort.add_item(m)
	_ov_sort.select(int(s.get("pool_table_sort_mode", 0)))
	_render_pool_table(s.get("pool_table_rows", []))

	# ── 状态行 / 回看上次结果 ─────────────────────────────────────────────────
	_last_result_btn.visible = bool(s.get("has_last_result", false))

	# ── 左栏 · 干员（装备信息式浮层：标题 / 状态 / 数值行）─────────────────
	var op: Dictionary = s.get("operator", {})
	_op_level.text = String(op.get("level", ""))
	_op_route.text = String(op.get("route", "—"))
	_op_bans.text = String(op.get("bans", "排除：无")).trim_prefix("排除：")
	_op_effect.text = String(op.get("effect_text", "—"))
	var active := bool(op.get("active", true))
	_op_status.text = "出战中" if active else "待命中"
	_op_status.add_theme_color_override("font_color", UiTokens.OK if active else UiTokens.TEXT_DIM)
	_op_toggle.text = String(op.get("toggle_text", "出战"))

	# ── 右栏 · 盲盒信息 ──────────────────────────────────────────────────────
	if _chip_uses != null:
		_chip_uses.text = String(s.get("uses_text", "—"))
	if _chip_gross != null:
		_chip_gross.text = String(s.get("gross_text", "—"))
	if _chip_net != null:
		_chip_net.text = String(s.get("net_text", "—"))
	if _chip_cost != null:
		_chip_cost.text = String(s.get("cost_text", "—"))

	# ── 中栏 · 三个开启按钮（价格 / 可开性都来自 Model）─────────────────────
	_open_one.text = String(s.get("open_one_text", "开启一次"))
	_open_ten.text = String(s.get("open_ten_text", "开启 10 次"))
	_open_all.text = String(s.get("open_all_text", "开启全部"))
	_open_one.disabled = bool(s.get("open_one_disabled", true))
	_open_ten.disabled = bool(s.get("open_ten_disabled", true))
	_open_all.disabled = bool(s.get("open_all_disabled", true))
	var open_hint := String(s.get("open_hint", ""))
	for b in [_open_one, _open_ten, _open_all]:
		b.tooltip_text = open_hint


## 重填一个 OptionButton（保留原选中下标；越界则归 0，空表则 -1）。
func _refill(picker: OptionButton, opts) -> void:
	var prev := picker.selected
	picker.clear()
	var arr: Array = opts if opts is Array else []
	for o in arr:
		picker.add_item(String(o))
	if arr.is_empty():
		picker.selected = -1
	elif prev >= 0 and prev < arr.size():
		picker.selected = prev
	else:
		picker.selected = 0


## ★ v0.50：把浮层的表格行**重建一遍**（每次 render 都重建 ⇒ 数据永远跟当前池子一致）。
##
## 为什么用代码建行而不是在场景里铺 N 个 Label：池子件数由套系品质与"添加物品"决定（8–12+），
## 静态节点会在增删物品后对不上；这里清空重填，逻辑与 `_refill` 同一套路子。
## ★ v0.52b：显示 / 隐藏浮层（由 Controller 在 refresh 之后调用，保证数据是新取的）。
func show_pool_overlay() -> void:
	# ★ v0.90：高度贴合内容（8 行 ≈ 730px，不再是一整屏空白）
	if _pool_frame != null:
		var vh := get_viewport_rect().size.y
		var rows_n := _ov_rows.get_child_count()
		var h := clampf(300.0 + float(rows_n) * 54.0, 420.0, maxf(vh - 160.0, 420.0))
		var off := (vh - h) * 0.5
		_pool_frame.offset_top = off
		_pool_frame.offset_bottom = -off
	_overlay.visible = true


func hide_pool_overlay() -> void:
	_overlay.visible = false


func is_pool_overlay_visible() -> bool:
	return _overlay.visible


func _render_pool_table(rows) -> void:
	for ch in _ov_rows.get_children():
		_ov_rows.remove_child(ch)
		ch.queue_free()
	var arr: Array = rows if rows is Array else []
	if arr.is_empty():
		var empty := Label.new()
		empty.text = "（这个盒子还没有可陈列的物品）"
		empty.add_theme_color_override("font_color", UiTokens.TEXT_DIM)
		_ov_rows.add_child(empty)
		return
	for r in arr:
		var masked := bool(r.get("masked", false))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)

		# 物品：品质色点 + 名称（第二行：品质 / 尺寸）
		var item_box := HBoxContainer.new()
		item_box.custom_minimum_size = Vector2(420, 0)
		item_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		item_box.add_theme_constant_override("separation", 8)
		var dot := Panel.new()
		dot.name = "QualityDot"
		dot.custom_minimum_size = Vector2(12, 12)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var dot_color := UiTokens.TEXT_DIM if masked else ItemConstants.quality_color(int(r.get("quality_no", 1)))
		dot.add_theme_stylebox_override("panel", _dot_style(dot_color))
		item_box.add_child(dot)

		var text_col := VBoxContainer.new()
		text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text_col.add_theme_constant_override("separation", 0)
		var name_lbl := Label.new()
		name_lbl.text = "？？？" if masked else String(r.get("name", ""))
		text_col.add_child(name_lbl)
		var sub := Label.new()
		sub.add_theme_font_size_override("font_size", UiTokens.FONT_S)
		sub.add_theme_color_override("font_color", UiTokens.TEXT_DIM)
		var sz: Vector2i = r.get("size", Vector2i.ONE)
		sub.text = "隐藏（不展示信息，但仍可能抽到）" if masked else \
			"品质 %s · %d×%d" % [String(r.get("quality_name", "")), sz.x, sz.y]
		text_col.add_child(sub)
		item_box.add_child(text_col)
		row.add_child(item_box)

		var p_lbl := Label.new()
		p_lbl.text = "—" if masked else "%.2f%%" % (float(r.get("prob", 0.0)) * 100.0)
		p_lbl.custom_minimum_size = Vector2(110, 0)
		p_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(p_lbl)

		var v_lbl := Label.new()
		v_lbl.text = "—" if masked else "%d 金币" % int(r.get("value", 0))
		v_lbl.custom_minimum_size = Vector2(120, 0)
		v_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(v_lbl)

		var state_lbl := Label.new()
		state_lbl.text = String(r.get("state", ""))
		state_lbl.custom_minimum_size = Vector2(120, 0)
		if not masked and state_lbl.text == "禁用":
			state_lbl.add_theme_color_override("font_color", UiTokens.DANGER)
		elif masked:
			state_lbl.add_theme_color_override("font_color", UiTokens.TEXT_DIM)
		row.add_child(state_lbl)

		_ov_rows.add_child(row)


func _dot_style(color: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(6)
	return sb

# ══════════════════════════════════════════════════════════════════════════════
#  ★ v0.88/v0.89：开盒结果浮层（用户裁决）
#    · 左 = 干员的数据；右 = 开盒结果，**三角洲式容器**（物品按尺寸占格、逐件搜索）；
#    · 每件先从「搜索中…」开始，逐一揭示成具体信息（名称 / 图像 / 金币价）；
#    · 全部揭示后算合计价值，金币数字从 0 递增到总值（带光晕 / 圆环 / 金屑特效）；
#    · 浮层全屏遮盖页面，显示期间挡住所有输入。
#  本类只转发——渲染与动画都在 `BoxResultOverlay`（`src/flow/ui/box_result_overlay.gd`）。
# ══════════════════════════════════════════════════════════════════════════════

## 播放一次开盒结果。数据全部由 Model 算好：
## `items` = `open_blocks`（**一件一块**）；`note` = `open_note`；
## `foot` = `open_foot`（邮件提示）；`total_value` = `open_total_value`；
## `operator` = 快照的 `operator` 块；`summary` = `open_summary`。
func show_result_overlay(items, note: String, foot: String, total_value: int = 0,
		operator: Dictionary = {}, summary: Dictionary = {}) -> void:
	if _res_overlay == null:
		return
	_res_overlay.play(items if items is Array else [], note, foot, total_value, operator, summary)


func hide_result_overlay() -> void:
	if _res_overlay != null:
		_res_overlay.close()


func is_result_overlay_visible() -> bool:
	return _res_overlay != null and _res_overlay.visible

## ★ v1.02：10 个占位；前 N 位可点（＋ 可添加样式），已占位锁死，超出 N 位是暗色扩展占位。
func _render_slot_buttons(items) -> void:
	for ch in _slot_row.get_children():
		_slot_row.remove_child(ch)
		ch.queue_free()
	var arr: Array = items if items is Array else []
	for i in SLOT_PLACEHOLDERS:
		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 42)
		btn.clip_text = true
		btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		if i < arr.size():
			var it: Dictionary = arr[i]
			var occupied := bool(it.get("occupied", false))
			if occupied:
				btn.text = String(it.get("label", ""))
				btn.disabled = true
				btn.tooltip_text = "已镶嵌 · 永久锁定"
			else:
				btn.text = "＋"
				btn.tooltip_text = "添加模块到第 %d 位" % (i + 1)
				_style_addable(btn, false)
				btn.pressed.connect(func() -> void: slot_clicked.emit(i))
		else:
			btn.text = "＋"
			btn.disabled = true
			if arr.is_empty():
				btn.tooltip_text = "先选一个盲盒"
			else:
				btn.tooltip_text = "当前盲盒只有 %d 个镶嵌位" % arr.size()
			_style_addable(btn, true)
		_slot_row.add_child(btn)


## "可添加"（＋）样式：空位用强调色描边；超出可用位用暗色描边。
func _style_addable(btn: Button, locked: bool) -> void:
	var accent := UiTokens.TEXT_DIM if locked else UiTokens.ACCENT
	btn.add_theme_color_override("font_color",
		Color(accent.r, accent.g, accent.b, 0.45 if locked else 0.9))
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(UiTokens.SURFACE_ALT.r, UiTokens.SURFACE_ALT.g,
			UiTokens.SURFACE_ALT.b, 0.22 if locked else 0.32)
		if not locked and state == "hover":
			sb.bg_color.a = 0.48
		elif not locked and state == "pressed":
			sb.bg_color.a = 0.62
		var border_a := 0.25 if locked else (0.50 if state == "normal" else 0.85)
		sb.border_color = Color(accent.r, accent.g, accent.b, border_a)
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(4)
		btn.add_theme_stylebox_override(state, sb)


# ══════════════════════════════════════════════════════════════════════════════
#  ★ v0.78：模块选择浮层（点空位 ⇒ 列出仓库里的模块 ⇒ 点一项直接镶）
# ══════════════════════════════════════════════════════════════════════════════

func show_module_overlay(options, note: String) -> void:
	_mod_note.text = note
	for ch in _mod_rows.get_children():
		_mod_rows.remove_child(ch)
		ch.queue_free()
	var arr: Array = options if options is Array else []
	if arr.is_empty():
		var empty := Label.new()
		empty.text = "仓库里没有可用的模块（去市场买）"
		empty.add_theme_color_override("font_color", UiTokens.TEXT_DIM)
		_mod_rows.add_child(empty)
	else:
		for o in arr:
			var btn := Button.new()
			btn.custom_minimum_size = Vector2(0, 96)
			btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
			btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			var warn := ""
			if bool(o.get("destroy_warning", false)):
				warn = "  ⚠ 该盒只剩 1 次寿命：镶嵌会摧毁此盒。"
			btn.text = "%s · 品质 %d · 镶嵌 %d 金币 · 持有 %d\n%s\n消耗 1 件实物 + 该盒 1 次寿命；镶嵌后永久锁定。%s" % [
				String(o.get("name", "")), int(o.get("quality", 1)),
				int(o.get("cost", 0)), int(o.get("owned", 0)),
				String(o.get("effect", "")), warn,
			]
			var mid := StringName(o.get("module_id", ""))
			btn.pressed.connect(func() -> void: module_picked.emit(mid))
			_mod_rows.add_child(btn)
	_mod_overlay.visible = true
	if _mod_close != null:
		_mod_close.grab_focus()


func hide_module_overlay() -> void:
	_mod_overlay.visible = false


func is_module_overlay_visible() -> bool:
	return _mod_overlay.visible

# ══════════════════════════════════════════════════════════════════════════════
#  ★ v0.79：盲盒选择浮层（点图标按钮 ⇒ 列仓库里的盲盒 ⇒ 点一项切换）
# ══════════════════════════════════════════════════════════════════════════════

func show_box_overlay(items, note: String) -> void:
	_box_note.text = note
	for ch in _box_rows.get_children():
		_box_rows.remove_child(ch)
		ch.queue_free()
	var arr: Array = items if items is Array else []
	if arr.is_empty():
		var empty := Label.new()
		empty.text = "仓库里还没有盲盒（去市场买）"
		empty.add_theme_color_override("font_color", UiTokens.TEXT_DIM)
		_box_rows.add_child(empty)
	else:
		for it in arr:
			# 每行 = 小图标 + 两行文字（品质/次数 + 开盒价/池子/能不能开）
			var btn := Button.new()
			btn.custom_minimum_size = Vector2(0, 64)
			btn.text = ""
			var row := HBoxContainer.new()
			row.name = "Row"
			row.set_anchors_preset(Control.PRESET_FULL_RECT)
			row.offset_left = 10.0
			row.offset_right = -10.0
			row.offset_top = 6.0
			row.offset_bottom = -6.0
			row.add_theme_constant_override("separation", 10)
			row.mouse_filter = Control.MOUSE_FILTER_IGNORE
			btn.add_child(row)

			var icon := BoxIcon.new()
			icon.quality = int(it.get("quality", 1))
			icon.custom_minimum_size = Vector2(40, 40)
			icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_child(icon)

			var col := VBoxContainer.new()
			col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			col.add_theme_constant_override("separation", 0)
			col.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var cur := bool(it.get("current", false))
			var l1 := Label.new()
			l1.text = String(it.get("label", "")) + ("（当前）" if cur else "")
			l1.mouse_filter = Control.MOUSE_FILTER_IGNORE
			col.add_child(l1)
			var l2 := Label.new()
			l2.text = String(it.get("sub", ""))
			l2.add_theme_font_size_override("font_size", UiTokens.FONT_S)
			l2.add_theme_color_override("font_color", UiTokens.TEXT_DIM)
			l2.mouse_filter = Control.MOUSE_FILTER_IGNORE
			col.add_child(l2)
			if not bool(it.get("can_open", true)):
				l2.add_theme_color_override("font_color", UiTokens.DANGER)
			row.add_child(col)

			var idx := int(it.get("index", 0))
			btn.pressed.connect(func() -> void: box_chosen.emit(idx))
			_box_rows.add_child(btn)
	_box_overlay.visible = true
	if _box_close != null:
		_box_close.grab_focus()


func hide_box_overlay() -> void:
	_box_overlay.visible = false


func is_box_overlay_visible() -> bool:
	return _box_overlay.visible

## ★ v0.81：右栏数字卡（★ v0.90：加"开盒成本"，并标明合计期望未计原石）。
func _build_info_chips() -> void:
	if _info_chips == null:
		return
	for ch in _info_chips.get_children():
		_info_chips.remove_child(ch)
		ch.queue_free()
	# ★ v1.07：文字分层——主读数（剩余次数）大号强调色，其余读数常规；标签统一 11px 次文字。
	var specs := [
		["剩余开盒次数", true],
		["单次期望（金币）", false],
		["剩余合计（金币，未计原石）", false],
		["开盒成本（原石）", false],
	]
	var values: Array[Label] = []
	for spec in specs:
		var primary := bool(spec[1])
		var chip := UiKit.stat_chip(String(spec[0]))
		var panel := chip["panel"] as PanelContainer
		var body := panel.get_child(0) as VBoxContainer
		var caption := body.get_child(0) as Label
		caption.add_theme_font_size_override("font_size", 11)
		var value := chip["value"] as Label
		value.add_theme_font_size_override("font_size", 28 if primary else 18)
		if primary:
			value.add_theme_color_override("font_color", UiTokens.ACCENT)
		values.append(value)
		_info_chips.add_child(panel)
	_chip_uses = values[0]
	_chip_gross = values[1]
	_chip_net = values[2]
	_chip_cost = values[3]


# ══════════════════════════════════════════════════════════════════════════════
#  ★ v0.90：确认浮层（不可逆动作 / 毁盒警告）与回看入口
# ══════════════════════════════════════════════════════════════════════════════

## 打开确认框。真正动作由 Controller 在 `confirm_accepted` 里执行。
func show_confirm(title: String, message: String, confirm_text: String = "确认", danger: bool = false) -> void:
	if _confirm_overlay == null:
		return
	_confirm_overlay.ask(title, message, confirm_text, danger)


func hide_confirm() -> void:
	if _confirm_overlay != null:
		_confirm_overlay.close()


func is_confirm_open() -> bool:
	return _confirm_overlay != null and _confirm_overlay.is_open()


## 测试 / 外部联动：确认浮层本身。
func confirm_overlay() -> ConfirmOverlay:
	return _confirm_overlay


## 测试 / 外部联动：回看上次开盒按钮。
func last_result_button() -> Button:
	return _last_result_btn