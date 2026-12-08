## 游戏场景测试（★ v0.29：两个 tab 各自是一个**独立场景**）。
##
## 断的是"**这套东西真的能用**"：
##   ① **tab 骨架**：两个 tab（仓库 / 许愿机）都是**场景实例**，可切换；
##   ② **仓库页**（`src/warehouse/scenes/warehouse_page.tscn`，★ v0.36 已从 `src/flow/scenes/` 迁出）：
##      只读口径——占用（含盲盒占位）/ 按类别分组的物品聚合 / 盲盒仓库与邮件数；
##   ③ **许愿机页**（`wish_machine.tscn`）：**许愿机 = 设备的名字** —— 设备名 / 等级 / 本级两条效果 /
##      升级价 + 升级（走 04，真扣原石）/ 原石余额 / 盲盒开盒（走 04）/ 结果文案；
##   ④ 降级：没状态时显示「尚未开局」，没盒子时「开一次」置灰。
extends Node

var _pass := 0
var _fail := 0
## ★ 同时把结果写进 user://test_game_screen.txt：本机 runner 环境拿不到 Godot 的 stdout，
## 这条文件路径是一个可靠的旁路（正常 runner 下也只是一次无害的额外写盘）。
var _lines: Array[String] = []


func _ready() -> void:
	var banner := "=== 游戏场景测试（11-flow.md §3 / v0.29）==="
	print(banner + "\n")
	_lines.append(banner)
	FlowService.auto_scene_change = false
	GameSession.clear()
	_reset_world()
	await _test_structure()
	_reset_world()
	await _test_scene_background()
	_reset_world()
	await _test_tab_selection_fx()
	_reset_world()
	await _test_tab_style_survives_first_layout()
	_reset_world()
	await _test_page_top_gap()
	_reset_world()
	await _test_page_offset_survives_tab_switch()
	_reset_world()
	await _test_layout_stable_across_box_switch()
	_reset_world()
	await _test_top_bar_currency()
	_reset_world()
	await _test_warehouse_page()
	_reset_world()
	await _test_wish_machine_device()
	_reset_world()
	await _test_wish_machine_open()
	_reset_world()
	await _test_result_overlay()
	_reset_world()
	await _test_open_gating()
	_reset_world()
	await _test_wish_machine_layout()
	_reset_world()
	_reset_world()
	await _test_pool_overlay()
	await _test_pool_hidden_info()
	_reset_world()
	await _test_market_page()
	_reset_world()
	await _test_top_bar_updates_after_buy()
	_reset_world()
	await _test_market_boxes()
	_reset_world()
	await _test_tab_switch_refreshes()
	_reset_world()
	await _test_company_page()
	_reset_world()
	await _test_operator_page()
	_reset_world()
	await _test_pause_overlay()
	FlowService.auto_scene_change = true
	var summary := "=== 结果：%d 通过 / %d 失败 ===" % [_pass, _fail]
	print("\n" + summary)
	_lines.append(summary)
	var f := FileAccess.open("user://test_game_screen.txt", FileAccess.WRITE)
	if f != null:
		f.store_string("\n".join(_lines))
		f.close()
	get_tree().quit(1 if _fail > 0 else 0)


func ok(cond: bool, what: String) -> void:
	if cond:
		_pass += 1
		print("  [PASS] " + what)
		_lines.append("PASS " + what)
	else:
		_fail += 1
		print("  [FAIL] " + what)
		_lines.append("FAIL " + what)


func eq(a, b, what: String) -> void:
	ok(a == b, "%s  期望=%s 实际=%s" % [what, str(b), str(a)])


## 浮点近似（期望 / 概率这类数不能用 `==` 断言）。
func near(a: float, b: float, eps: float, what: String) -> void:
	ok(absf(a - b) <= eps, "%s  期望≈%.4f 实际=%.4f" % [what, b, a])


## 每个用例都从干净的世界开始（盲盒占位/货币余额会跨用例串账，见 v0.26 的测试教训）。
func _reset_world() -> void:
	GameSession.clear()
	ItemService.reset()
	ItemService.warehouse_capacity = 100
	CompanyService.reset()
	MarketService.reset()
	OperatorService.reset()
	# ★ v0.57：仓库的"占格账"也归 0——否则上一条用例占满容量后，
	#   本用例 `ItemService.grant()` 会把物品丢进**邮件**，`is_warehouse()` 为 false ⇒ 生成候选为空。
	WarehouseService.reset_locations()
	WarehouseService.reset_box_usage()


func _make_screen():
	var packed: PackedScene = load("res://src/flow/scenes/game_screen.tscn")
	ok(packed != null, "游戏场景能载入")
	if packed == null:
		return null
	var scr = packed.instantiate()
	add_child(scr)
	await get_tree().process_frame
	return scr


# ══════════════════════════════════════════════════════════════════════════════
#  ① tab 骨架
# ══════════════════════════════════════════════════════════════════════════════

func _test_structure() -> void:
	print("— §3.0 顶层 tab：仓库 / 许愿机 / 市场 / 公司 / 干员")
	var scr = await _make_screen()
	if scr == null:
		return
	var titles: Array = scr.tab_titles()
	eq(titles.size(), 5, "五个 tab")
	# ★ v0.54：许愿机是第一项（核心循环先给玩家看）
	eq(titles[0], "许愿机", "第 1 个 tab = 许愿机（★ v0.54）")
	eq(titles[1], "仓库", "第 2 个 tab = 仓库")
	eq(titles[2], "市场", "第 3 个 tab = 市场（★ v0.38）")
	eq(titles[3], "公司", "第 4 个 tab = 公司（★ v0.39）")
	eq(titles[4], "干员", "第 5 个 tab = 干员（★ v0.40）")

	# ★ v0.30：tab 的内容都是**独立场景实例**（MVC：页 = View + 子节点 Controller）
	var wh: Node = scr.page_node("WarehousePage")
	var wish: Node = scr.page_node("WishPage")
	var mkt: Node = scr.page_node("MarketPage")
	var cmp: Node = scr.page_node("CompanyPage")
	var opr: Node = scr.page_node("OperatorPage")
	ok(wh != null, "仓库页存在")
	ok(wish != null, "许愿机页存在")
	ok(mkt != null, "市场页存在")
	ok(cmp != null, "公司页存在")
	ok(opr != null, "干员页存在")
	if wh != null:
		ok(String(wh.get_script().resource_path).ends_with("warehouse_view.gd"),
			"仓库页根 = warehouse_view（View）（%s）" % wh.get_script().resource_path)
		var wh_ctrl: Node = wh.get_node_or_null("Controller")
		ok(wh_ctrl != null and String(wh_ctrl.get_script().resource_path).ends_with("warehouse_controller.gd"), "仓库页有 Controller 子节点（%s）" % (wh_ctrl.get_script().resource_path if wh_ctrl else "nil"))
	if wish != null:
		ok(String(wish.get_script().resource_path).ends_with("wish_machine_view.gd"),
			"许愿机页根 = wish_machine_view（View）（%s）" % wish.get_script().resource_path)
		var ctrl: Node = wish.get_node_or_null("Controller")
		ok(ctrl != null and String(ctrl.get_script().resource_path).ends_with("wish_machine_controller.gd"),
			"许愿机页有 Controller 子节点（%s）" % (ctrl.get_script().resource_path if ctrl else "nil"))
	if mkt != null:
		ok(String(mkt.get_script().resource_path).ends_with("market_view.gd"),
			"市场页根 = market_view（View）（%s）" % mkt.get_script().resource_path)
		var mkt_ctrl: Node = mkt.get_node_or_null("Controller")
		ok(mkt_ctrl != null and String(mkt_ctrl.get_script().resource_path).ends_with("market_controller.gd"),
			"市场页有 Controller 子节点（%s）" % (mkt_ctrl.get_script().resource_path if mkt_ctrl else "nil"))
	if cmp != null:
		ok(String(cmp.get_script().resource_path).ends_with("company_view.gd"),
			"公司页根 = company_view（View）（%s）" % cmp.get_script().resource_path)
		var cmp_ctrl: Node = cmp.get_node_or_null("Controller")
		ok(cmp_ctrl != null and String(cmp_ctrl.get_script().resource_path).ends_with("company_controller.gd"),
			"公司页有 Controller 子节点（%s）" % (cmp_ctrl.get_script().resource_path if cmp_ctrl else "nil"))
	if opr != null:
		ok(String(opr.get_script().resource_path).ends_with("operator_view.gd"),
			"干员页根 = operator_view（View）（%s）" % opr.get_script().resource_path)
		var opr_ctrl: Node = opr.get_node_or_null("Controller")
		ok(opr_ctrl != null and String(opr_ctrl.get_script().resource_path).ends_with("operator_controller.gd"),
			"干员页有 Controller 子节点（%s）" % (opr_ctrl.get_script().resource_path if opr_ctrl else "nil"))

	var tabs: TabContainer = scr.get_node("Tabs")
	eq(tabs.current_tab, 0, "默认落在「许愿机」（第一个 tab）")
	tabs.current_tab = 1
	eq(tabs.current_tab, 1, "可以切到「仓库」")
	tabs.current_tab = 2
	eq(tabs.current_tab, 2, "可以切到「市场」")
	tabs.current_tab = 3
	eq(tabs.current_tab, 3, "可以切到「公司」")
	tabs.current_tab = 4
	eq(tabs.current_tab, 4, "可以切到「干员」")
	tabs.current_tab = 0
	eq(tabs.current_tab, 0, "可以切回「许愿机」")

	# ★ refresh() 多次调用不得重建页（否则外部持有的页引用会变成已释放实例）
	var wish_ref: Node = scr.page_node("WishPage")
	scr.refresh()
	await get_tree().process_frame
	ok(is_instance_valid(wish_ref) and scr.page_node("WishPage") == wish_ref,
		"refresh() 不会重建页（页引用保持有效）")

	# ★ v0.43：tab 头被加大了（默认 16px / 窄内边距在 1920×1080 上小到看不清）
	var bar: TabBar = tabs.get_tab_bar()
	ok(bar != null, "能拿到内部 TabBar（主题覆盖必须打在它身上）")
	if bar != null:
		eq(bar.get_theme_font_size("font_size"), scr.TAB_FONT_SIZE,
			"tab 字体 = %d（默认 16）" % scr.TAB_FONT_SIZE)
		var rect := bar.get_tab_rect(0)
		ok(rect.size.y >= 40.0, "tab 高度 ≥ 40px（实际 %.0f）" % rect.size.y)
		ok(rect.size.x >= 90.0, "tab 宽度 ≥ 90px（实际 %.0f）" % rect.size.x)

	# ★ v0.43：右上角有金币 / 原石读数（这是"钱够不够"的唯一常驻入口）
	ok(scr.get_node_or_null("TopBar/Gold") != null, "右上角有金币标签")
	ok(scr.get_node_or_null("TopBar/Gem") != null, "右上角有原石标签")
	scr.queue_free()
	await get_tree().process_frame


# ══════════════════════════════════════════════════════════════════════════════
#  ①a 场景背景（★ v0.91：明亮蓝）
# ══════════════════════════════════════════════════════════════════════════════

func _test_scene_background() -> void:
	print("— ★ v0.91 游戏场景背景：明亮蓝、全屏、不吃输入")
	var st := GameState.new_game()
	var scr = await _make_screen()
	if scr == null:
		return
	scr.bind_state(st)
	await get_tree().process_frame
	await get_tree().process_frame

	var bg := scr.get_node_or_null("Background") as ColorRect
	ok(bg != null, "场景里有 `Background` 节点")
	if bg == null:
		scr.queue_free()
		await get_tree().process_frame
		return
	eq(bg.color, UiTokens.SCENE_BG, "背景色 = UiTokens.SCENE_BG（深紫）")
	eq(bg.mouse_filter, Control.MOUSE_FILTER_IGNORE, "背景**不吃鼠标**（不挡页面交互）")
	eq(bg.get_index(), 0, "背景是第一个孩子（画在最底层）")
	ok(bg.size.distance_to(scr.get_viewport_rect().size) < 1.0,
		"背景铺满视口（%s）" % str(bg.size))
	var tabs: TabContainer = scr.get_node("Tabs")
	ok(tabs.get_theme_stylebox("panel") is StyleBoxEmpty,
		"TabContainer 面板被换成透明 StyleBox ⇒ 背景透出来")
	scr.queue_free()
	await get_tree().process_frame


# ══════════════════════════════════════════════════════════════════════════════
#  ①c tab 选中效果与滑动动画（★ v0.92）
# ══════════════════════════════════════════════════════════════════════════════

func _test_tab_selection_fx() -> void:
	print("— ★ v0.92 tab 选中效果：下划线滑动 / 扫光 / 悬停")
	var st := GameState.new_game()
	var scr = await _make_screen()
	if scr == null:
		return
	scr.bind_state(st)
	await get_tree().process_frame
	await get_tree().process_frame

	var tabs: GameTabs = scr.get_node("Tabs")
	var bar: TabBar = tabs.get_tab_bar()
	var fx: TabSelectionFx = tabs.selection_fx()
	ok(fx != null, "TabBar 上挂了选中指示器")
	if fx == null:
		scr.queue_free()
		await get_tree().process_frame
		return
	eq(fx.mouse_filter, Control.MOUSE_FILTER_IGNORE, "指示器不吃鼠标")
	eq(fx.selected_index, 0, "初始选中的是第 0 个 tab")
	var r0 := bar.get_tab_rect(0)
	ok(absf(fx.indicator_x - (r0.position.x + TabSelectionFx.INSET)) < 1.0,
		"下划线与第 0 个 tab 对齐（%.1f）" % fx.indicator_x)
	ok(absf(fx.indicator_w - (r0.size.x - TabSelectionFx.INSET * 2.0)) < 1.0,
		"下划线宽度贴住第 0 个 tab")

	var sb := bar.get_theme_stylebox("tab_selected") as StyleBoxFlat
	ok(sb != null, "tab_selected 是 StyleBoxFlat（可定制）")
	ok(sb != null and sb.bg_color.a > 0.5, "选中 tab 有实底（不再靠默认主题）")
	ok(sb != null and sb.corner_radius_top_left > 0, "选中 tab 只有上圆角")

	# 切换 ⇒ 滑动动画
	tabs.current_tab = 1
	await get_tree().process_frame
	eq(fx.selected_index, 1, "指示器目标切到第 1 个")
	ok(fx.is_animating(), "切 tab 触发下划线滑动动画")
	await get_tree().create_timer(0.3).timeout
	ok(not fx.is_animating(), "动画在 0.3s 内结束")
	var r1 := bar.get_tab_rect(1)
	ok(absf(fx.indicator_x - (r1.position.x + TabSelectionFx.INSET)) < 1.0,
		"动画结束后对齐第 1 个 tab")
	ok(absf(fx.indicator_w - (r1.size.x - TabSelectionFx.INSET * 2.0)) < 1.0,
		"宽度也贴住第 1 个 tab")

	scr.queue_free()
	await get_tree().process_frame


# ══════════════════════════════════════════════════════════════════════════════
#  ①d 右上角：金币 / 原石（★ v0.43）
# ══════════════════════════════════════════════════════════════════════════════

func _test_top_bar_currency() -> void:
	print("— §3.0b 右上角读数：金币 / 原石")
	_reset_world()
	var st := GameState.new_game()
	var scr = await _make_screen()
	scr.bind_state(st)
	await get_tree().process_frame

	var gold: Label = scr.get_node("TopBar/Gold")
	var gem: Label = scr.get_node("TopBar/Gem")
	eq(gold.text, "金币 10000", "开局金币 10000（读 02 的余额）")
	eq(gem.text, "原石 10000", "开局原石 10000（读 02 的余额）")
	eq(gold.mouse_filter, Control.MOUSE_FILTER_IGNORE, "金币标签不吃鼠标（不挡 tab 点击）")
	eq(gem.mouse_filter, Control.MOUSE_FILTER_IGNORE, "原石标签不吃鼠标（不挡 tab 点击）")

	print("— §3.0b 余额变了 ⇒ refresh 后读数跟着变（本层不缓存）")
	ItemService.grant_currency(ItemConstants.CURRENCY_GOLD, 250,
		ItemConstants.CURRENCY_SOURCE_TASK)
	ItemService.transact([{"op": ItemConstants.OP_CURRENCY,
		"kind": ItemConstants.CURRENCY_GEM, "delta": -400}])
	scr.refresh()
	await get_tree().process_frame
	eq(gold.text, "金币 10250", "金币 +250 后刷新")
	eq(gem.text, "原石 9600", "原石 −400 后刷新")

	print("— §3.0b 无状态时也不崩（读数显示 0）")
	_reset_world()
	ItemService.currencies.clear()
	var scr2 = await _make_screen()
	await get_tree().process_frame
	eq(scr2.get_node("TopBar/Gold").text, "金币 0", "空余额 ⇒ 金币 0")
	eq(scr2.get_node("TopBar/Gem").text, "原石 0", "空余额 ⇒ 原石 0")
	scr.queue_free()
	scr2.queue_free()
	await get_tree().process_frame


# ══════════════════════════════════════════════════════════════════════════════
#  ② 仓库页
# ══════════════════════════════════════════════════════════════════════════════

func _test_warehouse_page() -> void:
	print("— §3.1 仓库页：没状态时降级")
	var scr = await _make_screen()
	if scr == null:
		return
	var wh: Node = scr.page_node("WarehousePage")
	var s0: Dictionary = wh.get_node("Controller").snapshot()
	eq(s0["boxes"], "尚未开局", "未注入状态 ⇒ 盲盒行显示「尚未开局」")

	print("— §3.1 仓库页：注入状态后读真实数据")
	var st := GameState.new_game()
	var boxes := _grant_test_boxes(st, 1)
	eq(boxes.size(), 1, "夹具：发 1 个盒子")
	scr.bind_state(st)
	await get_tree().process_frame
	var s1: Dictionary = wh.get_node("Controller").snapshot()
	ok(String(s1["usage"]).find("仓库占用") >= 0, "显示仓库占用（%s）" % s1["usage"])
	ok(String(s1["usage"]).find("%") >= 0, "占用用百分比表达（P6：不让玩家做除法）")
	ok(String(s1["items"]).find("还没有物品") >= 0, "空仓库时明说「还没有物品」")
	ok(String(s1["boxes"]).find("仓库 1 个") >= 0, "盲盒行：仓库 1 个（%s）" % s1["boxes"])
	ok(String(s1["boxes"]).find("邮件 0 个") >= 0, "盲盒行：邮件 0 个")

	# 物品进仓库后应当按类别分组出现
	ItemService.grant(&"home_q1", {"kind": ItemConstants.KIND_UNLOCK})
	scr.refresh()
	await get_tree().process_frame
	var s2: Dictionary = wh.get_node("Controller").snapshot()
	ok(String(s2["items"]).find("家居物品") >= 0, "物品聚合按类别分组（%s）" % s2["items"])
	ok(String(s2["items"]).find("白×1") >= 0, "同一行的档位计数（%s）" % s2["items"])

	# ★ v0.85：**左栏 = 仓库索引 + 租用；右栏 = 选中仓库的物品**
	print("— ★ v0.85 仓库页：左栏索引 / 租用，右栏物品")
	var left: Node = wh.get_node("Columns/Left")
	var right: Node = wh.get_node("Columns/Right")
	ok(left.get_node_or_null("IndexList") != null, "左栏有仓库索引")
	ok(left.get_node_or_null("RentButton") != null, "左栏有租用按钮")
	ok(right.get_node_or_null("Scroll/Grid") != null, "右栏是物品网格")
	var idx: VBoxContainer = left.get_node("IndexList")
	eq(idx.get_child_count(), 1, "开局 1 间仓库 ⇒ 1 个索引项")
	# ★ v0.86：索引项是**图标按钮**（无文字），信息在 tooltip
	var b0 := idx.get_child(0) as Button
	eq(b0.text, "", "索引按钮**不写字**（图标化）")
	ok(b0.get_child_count() >= 1 and b0.get_child(0) is WarehouseIcon, "索引按钮里是仓库图标")
	eq(b0.disabled, true, "当前那间置灰（已选中）")
	ok(b0.tooltip_text.find("仓库 1") >= 0, "tooltip 写明是第几间（%s）" % b0.tooltip_text)
	var rent0 := left.get_node("RentButton") as Button
	eq(rent0.text, "", "租用按钮**不写字**（图标化）")
	ok(rent0.get_child_count() >= 1 and rent0.get_child(0) is WarehouseIcon, "租用按钮里是图标")
	ok(rent0.tooltip_text.find("5000") >= 0, "tooltip 写明价格（%s）" % rent0.tooltip_text)

	# 点"租用" ⇒ 金币扣掉、索引多一项、自动切到新仓
	ItemService.grant_currency(ItemConstants.CURRENCY_GOLD, 5000, ItemConstants.CURRENCY_SOURCE_INIT)
	scr.refresh()
	await get_tree().process_frame
	var g0 := ItemService.currency_balance(ItemConstants.CURRENCY_GOLD)
	(left.get_node("RentButton") as Button).pressed.emit()
	await get_tree().process_frame
	eq(ItemService.warehouses_rented, 2, "点一次 ⇒ 2 间")
	eq(ItemService.currency_balance(ItemConstants.CURRENCY_GOLD), g0 - 5000, "扣 5000 金币")
	eq(idx.get_child_count(), 2, "索引变成 2 项")
	eq((idx.get_child(1) as Button).disabled, true, "自动切到新仓（新项置灰）")
	ok((left.get_node("RentButton") as Button).tooltip_text.find("15000") >= 0,
		"下一间价格抬到 15000（%s）" % (left.get_node("RentButton") as Button).tooltip_text)

	# 右栏只画选中的那一间：新仓是空的
	var s3: Dictionary = wh.get_node("Controller").snapshot()
	eq((s3["grid"]["placed"] as Array).size(), 0, "新仓里没有物品（切仓生效）")
	# 切回 1 号仓 ⇒ 又能看到那件家居
	(idx.get_child(0) as Button).pressed.emit()
	await get_tree().process_frame
	var s4: Dictionary = wh.get_node("Controller").snapshot()
	ok((s4["grid"]["placed"] as Array).size() >= 1, "切回 1 号仓能看到物品")
	# 复原：后面的用例假设只有 1 间仓库（否则"仓库满"那组会被多出来的空间破坏）
	ItemService.warehouses_rented = 1
	WarehouseService.box_used_by.clear()
	WarehouseService.reset_box_usage()
	scr.refresh()
	await get_tree().process_frame
	# ★ v0.37：网格真的接进了页面（模型算得出 ≠ 页面画得出）
	var gv = wh.grid_view()
	ok(gv != null, "仓库页有网格控件（Scroll/Grid）")
	if gv != null:
		ok(gv.has_layout(), "refresh 后网格拿到布局")
		var g: Dictionary = s2["grid"]
		eq(g["cell_size"], 128, "格子边长 128")
		# 夹具此时 = 1 个盲盒（1×1）+ 1 件物品（1×1）⇒ 2 个块
		var placed: Array = g["placed"]
		var n_item := 0
		var n_box := 0
		for p in placed:
			if String(p["kind"]) == "item":
				n_item += 1
			elif String(p["kind"]) == "box":
				n_box += 1
		eq(gv.placed_count(), placed.size(), "网格控件画出的块数 == 模型的块数")
		eq(n_item, 1, "1 件物品 ⇒ 1 个物品块")
		eq(n_box, 1, "1 个盲盒 ⇒ 1 个盲盒块（也占格）")
		eq(
			gv.custom_minimum_size,
			Vector2(int(g["columns"]) * 128, int(g["rows"]) * 128),
			"网格尺寸 = 列数 × 行数 × 128（画满容量格）"
		)
	scr.queue_free()
	await get_tree().process_frame


# ══════════════════════════════════════════════════════════════════════════════
#  ③ 许愿机页（= 设备面板）
# ══════════════════════════════════════════════════════════════════════════════

func _test_wish_machine_device() -> void:
	print("— §3.2 许愿机 = 设备：快照数据与升级（★ v0.93 顶部 Header 已删除）")
	var st := GameState.new_game()
	var scr = await _make_screen()
	scr.bind_state(st)
	await get_tree().process_frame
	var wish: Node = scr.page_node("WishPage")
	var ctrl: Node = wish.get_node("Controller")
	var s: Dictionary = ctrl.snapshot()

	# ★ v0.93：顶层 Header 删除；设备名 / 等级 / 效果 / 原石只留在快照（供逻辑用），不再显示
	ok(wish.get_node_or_null("Header") == null, "**顶层 Header 已删除**")
	ok(wish.get_node_or_null("Sep") == null, "Header 下的分隔线也删了")
	eq(s["device_name"], "许愿机", "快照仍提供设备名（数据层）")
	ok(String(s["level"]).find("Lv.1 / Lv.3") >= 0, "快照仍提供等级（%s）" % s["level"])
	ok(String(s["effect"]).find("可开盲盒品质") >= 0, "快照仍提供本级效果（%s）" % s["effect"])
	ok(String(s["effect"]).find("开盒成本") < 0,
		"满折扣（100%%）不写成本百分比——实际价格在开盒按钮上（%s）" % s["effect"])
	eq(s["gem"], "原石 10000", "快照仍提供原石余额（数据层）")
	ok(String(s["upgrade_text"]).find("升级（40 原石）") >= 0, "升级价取自 04（%s）" % s["upgrade_text"])
	eq(s["upgrade_disabled"], false, "原石够 ⇒ 升级可点")
	eq(s["open_disabled"], true, "没有盒子 ⇒ 两个开盒按钮都置灰")

	var btn := wish.get_node_or_null("Columns/Right/UpgradeButton") as Button
	ok(btn != null, "「升级」按钮移到了**右栏底部**")
	if btn == null:
		scr.queue_free()
		await get_tree().process_frame
		return
	ok(String(btn.text).find("40 原石") >= 0, "按钮自带价格（%s）" % btn.text)

	print("— §3.2 升级：真扣原石、真升等级、快照跟着刷新")
	var gem_before := ItemService.currency_balance(ItemConstants.CURRENCY_GEM)
	var lv_before: int = DeviceService.primary_device(st).level
	btn.pressed.emit()
	await get_tree().process_frame
	eq(DeviceService.primary_device(st).level, lv_before + 1, "等级 +1")
	eq(ItemService.currency_balance(ItemConstants.CURRENCY_GEM), gem_before - 40, "原石 −40")
	var s2: Dictionary = ctrl.snapshot()
	ok(String(s2["level"]).find("Lv.2 / Lv.3") >= 0, "快照等级刷新（%s）" % s2["level"])
	eq(s2["gem"], "原石 9960", "快照余额刷新（10000 − 40）")
	ok(String(s2["effect"]).find("开盒成本 60%") >= 0, "升到 Lv.2 ⇒ 快照显示 60%% 折扣（%s）" % s2["effect"])
	ok(String(s2["result"]).find("升级成功") >= 0, "结果行报告升级成功（%s）" % s2["result"])

	print("— §3.2 原石不够 ⇒ 升级置灰（本层只读余额，不自己判门槛）")
	ItemService.currencies.clear()
	ItemService.grant_currency(ItemConstants.CURRENCY_GEM, 0, ItemConstants.CURRENCY_SOURCE_INIT)
	scr.refresh()
	await get_tree().process_frame
	var s3: Dictionary = ctrl.snapshot()
	eq(s3["upgrade_disabled"], true, "原石 0 ⇒ 升级置灰")
	scr.queue_free()
	await get_tree().process_frame


# ══════════════════════════════════════════════════════════════════════════════
#  ④ 许愿机页：开盒
# ══════════════════════════════════════════════════════════════════════════════

func _test_wish_machine_open() -> void:
	print("— §3.2 开盒：走 04 的入口，结果与消耗都对")
	var st := GameState.new_game()
	var boxes := _grant_test_boxes(st, 1)
	var bx: Box = boxes[0]
	var uses_before := bx.uses_remaining
	var inst_before := ItemService.instances.size()

	var scr = await _make_screen()
	scr.bind_state(st)
	await get_tree().process_frame
	var wish: Node = scr.page_node("WishPage")
	var ctrl: Node = wish.get_node("Controller")
	var s: Dictionary = ctrl.snapshot()
	eq(s["box_options"].size(), 1, "下拉里出现 1 个仓库盒子")
	eq(s["open_disabled"], false, "有盒子 ⇒ 两个开盒按钮可点")

	var one: Button = wish.get_node("Columns/Middle/OpenButtons/OpenOne")
	var ten: Button = wish.get_node("Columns/Middle/OpenButtons/OpenTen")
	var all_btn: Button = wish.get_node("Columns/Middle/OpenButtons/OpenAll")
	ok(one != null and ten != null and all_btn != null, "三个开启按钮都存在")
	ok(String(one.text).begins_with("开启一次"), "按钮文案 = 开启一次（带价格：%s）" % one.text)
	ok(String(ten.text).begins_with("开启 10 次"), "按钮文案 = 开启 10 次（带价格：%s）" % ten.text)
	ok(String(all_btn.text).begins_with("开启全部"), "按钮文案 = 开启全部（带次数/价格：%s）" % all_btn.text)
	one.pressed.emit()
	await get_tree().process_frame
	var s2: Dictionary = ctrl.snapshot()
	# ★ v0.70：页面只留一句话；**细节不再回到版面**（清单只在浮层里）
	ok(String(s2["result"]).find("开盒完成") >= 0, "页面只报一句话（%s）" % s2["result"])
	ok(String(s2["result"]).find("（") < 0 or String(s2["result"]).find("开出") < 0,
		"页面上**没有**物品清单（清单只在浮层）")
	# ★ v0.88/v0.89：结果浮层自动弹出（左干员 / 右三角洲式容器；搜索 → 揭示；金币递增）
	var res_ov: BoxResultOverlay = wish.get_node("ResultOverlayLayer/ResultOverlay")
	eq(res_ov.visible, true, "开盒后**结果浮层自动弹出**")
	ok((s2["open_items"] as Array).size() >= 0, "浮层数据可读（%d 条）" % (s2["open_items"] as Array).size())
	ok(String(s2["open_note"]).find("共开") >= 0, "浮层顶部说明（%s）" % s2["open_note"])
	ok(res_ov.item_count() >= 1, "结果区至少一块物品（%d 块）" % res_ov.item_count())
	eq(res_ov.revealed_count(), 0, "**所有物品先从「搜索中…」状态开始**")
	eq(res_ov.gold_text(), "0 金币", "金币从 0 起算（递增之前）")
	ok(res_ov.is_playing(), "搜索 / 递增动画在播")
	res_ov.finish_now()
	eq(res_ov.revealed_count(), res_ov.item_count(), "**全部物品都翻成了具体信息**")
	eq(res_ov.displayed_total(), int(s2.get("open_total_value", 0)),
		"金币数最终 = 合计价值（%d）" % res_ov.displayed_total())
	ok(not res_ov.is_playing(), "播完后不再处于播放态")
	var res_close: Button = res_ov.close_button()
	res_close.pressed.emit()
	await get_tree().process_frame
	eq(res_ov.visible, false, "「关闭」收起结果浮层")
	eq(bx.uses_remaining, uses_before - 1, "寿命 −1")
	ok(ItemService.instances.size() >= inst_before, "非 void ⇒ 至少多一个实例")

	print("— §3.2 开启全部：把该盒剩余次数一次开完（寿命归零 ⇒ 盒子被摧毁）")
	var remaining := bx.uses_remaining
	eq(remaining > 0, true, "前置：还有剩余次数（%d）" % remaining)
	ItemService.grant_currency(ItemConstants.CURRENCY_GEM, 1000000,
		ItemConstants.CURRENCY_SOURCE_INIT)   # 给足原石，避免中途因余额不足停下
	scr.refresh()
	await get_tree().process_frame
	all_btn.pressed.emit()
	await get_tree().process_frame
	ok(wish.is_confirm_open(), "「开启全部」会毁盒 ⇒ **先弹确认**")
	wish.confirm_overlay().confirm_button().pressed.emit()
	await get_tree().process_frame
	eq(st.box_count(), 0, "全部开完 ⇒ 盒子寿命归零、已从清单移除")
	ok(ItemService.instances.size() >= inst_before, "产出仍在（不因盒子摧毁而丢失）")
	scr.queue_free()
	await get_tree().process_frame

	print("— §3.2 邮件里的盒子不可开（v0.26 的纪律在 UI 上也要成立）")
	_reset_world()
	ItemService.warehouse_capacity = 1
	var st2 := GameState.new_game()
	var b1 := _grant_test_boxes(st2, 2)
	eq(b1[0].location, ItemConstants.LOC_WAREHOUSE, "第一个盒子落仓库")
	eq(b1[1].location, ItemConstants.LOC_MAIL, "仓库满 ⇒ 第二个进邮件")
	var scr2 = await _make_screen()
	scr2.bind_state(st2)
	await get_tree().process_frame
	var wish2: Node = scr2.page_node("WishPage")
	eq(wish2.get_node("Controller").snapshot()["box_options"].size(), 1, "下拉**只列仓库里的盒子**（不含邮件那个）")
	scr2.queue_free()
	await get_tree().process_frame


# ══════════════════════════════════════════════════════════════════════════════
#  ④c ★ v0.88/v0.89：开盒结果浮层
#    左 = 干员数据 / 右 = 三角洲式容器（物品按尺寸占格 + 逐件搜索 + 每件标价）/
#    全部搜完金币从 0 递增 / 全屏遮盖
# ══════════════════════════════════════════════════════════════════════════════

func _test_result_overlay() -> void:
	print("— ★ v0.89 结果浮层：左干员 / 右三角洲式容器 / 搜索→揭示 / 金币递增 / 全屏遮盖")
	_reset_world()
	# 关掉干员出战 ⇒ 池子没有 BAN ⇒ void = 0 ⇒ 开 1 次必出物品（件数才可断言）
	OperatorService.reset()
	OperatorService.set_active(false)

	var st := GameState.new_game()
	_grant_test_boxes(st, 1)
	var scr = await _make_screen()
	if scr == null:
		return
	scr.bind_state(st)
	await get_tree().process_frame
	var wish: Node = scr.page_node("WishPage")
	var ctrl: Node = wish.get_node("Controller")
	var res_ov: BoxResultOverlay = wish.get_node("ResultOverlayLayer/ResultOverlay")
	eq(res_ov.visible, false, "初始隐藏（Control 不可见 ⇒ 不参与输入）")

	var one: Button = wish.get_node("Columns/Middle/OpenButtons/OpenOne")
	one.pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	var snap: Dictionary = ctrl.snapshot()

	# ── ① 全屏遮盖 + 层级 ────────────────────────────────────────────────────
	eq(res_ov.visible, true, "开盒后自动弹出")
	ok(res_ov.covers_viewport(scr.get_viewport_rect().size),
		"浮层（暗底 + 面板）铺满视口 %s" % str(scr.get_viewport_rect().size))
	eq(res_ov.mouse_filter, Control.MOUSE_FILTER_STOP, "浮层根拦截鼠标")
	eq((res_ov.get_node("Dim") as ColorRect).mouse_filter, Control.MOUSE_FILTER_STOP,
		"暗底也拦截鼠标（**遮盖期间点不到下面的页面**）")
	var layer: CanvasLayer = wish.get_node("ResultOverlayLayer")
	ok(layer.layer > 13, "结果层盖在其他浮层之上（layer=%d）" % layer.layer)

	# ── ② 左栏 = 干员的数据 ──────────────────────────────────────────────────
	var left: Node = res_ov.get_node("Frame/Layout/Columns/Left")
	ok(String((left.get_node("OperatorLevel") as Label).text).begins_with("Lv."),
		"左栏显示干员等级（%s）" % (left.get_node("OperatorLevel") as Label).text)
	eq((left.get_node("OperatorStatus") as Label).text, "未出战", "左栏显示干员出战状态")
	ok(String((left.get_node("OperatorRoute") as Label).text).find("路线") >= 0, "左栏显示养成路线")
	ok(String((left.get_node("SummaryOpened") as Label).text).find("开盒次数 1") >= 0,
		"左栏摘要：开盒次数（%s）" % (left.get_node("SummaryOpened") as Label).text)
	ok(String((left.get_node("SummaryGot") as Label).text).find("取得物品") >= 0, "左栏摘要：取得件数")

	# ── ③ 右栏 = 三角洲式容器：物品按尺寸占格，先全部「搜索中…」──────────────
	var grid: LootContainerGrid = res_ov.container()
	eq(grid.columns, LootContainerGrid.COLUMNS, "容器按 %d 列格子陈列" % LootContainerGrid.COLUMNS)
	eq(res_ov.item_count(), 1, "开 1 次 ⇒ 1 件物品 ⇒ 1 块")
	eq(grid.searching_count(), 1, "**每件物品先处于「搜索中…」状态**")
	eq(grid.block_label(0), LootContainerGrid.PENDING_TEXT, "块上先写「待搜索」")
	eq(res_ov.revealed_count(), 0, "搜索之前 0 件是具体信息")
	var blocks: Array = snap["open_blocks"]
	var block: Dictionary = blocks[0]
	eq(grid.block_size(0), block.get("size"), "物品按自己的尺寸占格（%s）" % str(block.get("size")))
	eq(res_ov.gold_text(), "0 金币", "金币从 0 起算")
	ok(res_ov.search_progress() < 1.0, "总搜索进度还没满（%.2f）" % res_ov.search_progress())
	ok(res_ov.is_search_progress_visible(), "搜索时容器顶部有进度条")
	ok(grid.rows() >= LootContainerGrid.MIN_ROWS,
		"容器至少 %d 行（%d）" % [LootContainerGrid.MIN_ROWS, grid.rows()])

	# ── ④ 逐件搜到 + 金币从 0 递增到合计价值（等它自己播完）──────────────────
	var total := int(snap.get("open_total_value", 0))
	ok(total > 0, "合计价值 = %d 金币" % total)
	var seen_mid := false
	var over_total := false
	var last := 0
	var waited := 0.0
	while res_ov.is_playing() and waited < 8.0:
		await get_tree().create_timer(0.05).timeout
		waited += 0.05
		var now: int = res_ov.displayed_total()
		if now > total:
			over_total = true
		if now > last and now < total:
			seen_mid = true
		last = now
	ok(not over_total, "递增过程中的数**从不越过**总值")
	ok(not res_ov.is_playing(), "动画自行播完（%.2fs）" % waited)
	eq(res_ov.displayed_total(), total, "**金币最终数 = 合计价值**")
	ok(seen_mid or total <= 1, "金币数字确实在递增（观察到中间值）")
	eq(res_ov.revealed_count(), res_ov.item_count(), "所有物品都已搜到")
	eq(grid.block_label(0), String(block.get("name")), "块上换成真实物品名（%s）" % grid.block_label(0))
	eq(grid.block_price(0), int(block.get("value", 0)), "块上标出金币价（%d）" % grid.block_price(0))
	eq(res_ov.search_progress(), 1.0, "总搜索进度 = 100%")
	ok(not res_ov.is_search_progress_visible(), "搜完后进度条收起")

	# ── ⑤ Esc 由浮层自己吃掉（不把游戏菜单"从背后"打开）──────────────────────
	var esc := InputEventAction.new()
	esc.action = "ui_cancel"
	esc.pressed = true
	scr.get_viewport().push_input(esc)
	await get_tree().process_frame
	eq(res_ov.visible, false, "Esc 收起结果浮层")
	var menu: GameMenuOverlay = scr.get_node("MenuOverlay")
	ok(not menu.is_open(), "结果浮层吞掉 Esc ⇒ **不会同时弹出游戏菜单**")

	# ── ⑥ 再开一次（开启全部）：一件一块、互不重叠、「关闭」收起 ─────────────
	var all_btn: Button = wish.get_node("Columns/Middle/OpenButtons/OpenAll")
	all_btn.pressed.emit()
	await get_tree().process_frame
	ok(wish.is_confirm_open(), "开启全部会毁盒 ⇒ 先弹确认")
	wish.confirm_overlay().confirm_button().pressed.emit()
	await get_tree().process_frame
	eq(res_ov.visible, true, "可以再次开盒（浮层重播）")
	eq(res_ov.revealed_count(), 0, "重播时又从「待搜索」开始")
	var opened := res_ov.item_count()
	ok(opened >= 2, "开启全部 ⇒ 容器里有多件（%d 块）" % opened)
	var blocks2: Array = ctrl.snapshot()["open_blocks"]
	eq(blocks2.size(), opened, "**一件一块**：块数 == 开出件数")
	var outside := false
	var overlap := false
	for i in opened:
		var r: Rect2i = grid.block_cell_rect(i)
		if r.position.x < 0 or r.position.x + r.size.x > grid.columns:
			outside = true
		for j in range(i + 1, opened):
			if r.intersects(grid.block_cell_rect(j)):
				overlap = true
	ok(not outside, "所有块都落在容器列宽内")
	ok(not overlap, "所有块**互不重叠**（三角洲式容器摆放）")
	ok(res_ov.skip_button().visible, "搜索时提供「跳过」")
	res_ov.skip_button().pressed.emit()
	await get_tree().process_frame
	eq(res_ov.revealed_count(), opened, "「跳过」一次搜完")
	(res_ov.close_button() as Button).pressed.emit()
	await get_tree().process_frame
	eq(res_ov.visible, false, "「关闭」收起结果浮层")

	# ── ⑦ 关掉之后还能回看上次结果（不用重开）──────────────────────────────
	ok(wish.last_result_button().visible, "有上次结果 ⇒ 页面上出现「回看上次开盒」")
	wish.last_result_button().pressed.emit()
	await get_tree().process_frame
	eq(res_ov.visible, true, "回看 ⇒ 结果浮层重新打开")
	eq(res_ov.item_count(), opened, "回看的是同一次结果（%d 块）" % opened)
	eq(res_ov.total_value(), int(ctrl.snapshot()["open_total_value"]), "合计价值也是同一次")
	res_ov.finish_now()
	(res_ov.close_button() as Button).pressed.emit()
	await get_tree().process_frame
	eq(res_ov.visible, false, "回看后关闭")

	OperatorService.reset()
	scr.queue_free()
	await get_tree().process_frame


# ══════════════════════════════════════════════════════════════════════════════
#  ④d ★ v0.90：开盒入口的价格 / 可开性 / 人话错误 / 毁盒确认
# ══════════════════════════════════════════════════════════════════════════════

func _test_open_gating() -> void:
	print("— ★ v0.90 开盒入口：显示价格、按可开性置灰、人话错误、毁盒确认")
	_reset_world()
	OperatorService.reset()
	var st := GameState.new_game()
	var items: Array[ItemDef] = []
	for want in [&"home_q1", &"energy_q1"]:
		var d0 := ItemCatalog.get_def(want)
		if d0 != null:
			items.append(d0)
	for id in ItemCatalog.all_item_ids():
		if items.size() >= 8:
			break
		var d := ItemCatalog.get_def(id)
		if d != null and not items.has(d):
			items.append(d)
	# 品质 2（可开）+ 品质 4（设备 1 级开不了）
	BoxTestKit.grant(st, 1, 2, items)
	BoxTestKit.grant(st, 1, 4, items)
	var scr = await _make_screen()
	if scr == null:
		return
	scr.bind_state(st)
	await get_tree().process_frame
	var wish: Node = scr.page_node("WishPage")
	var ctrl: Node = wish.get_node("Controller")
	var one: Button = wish.get_node("Columns/Middle/OpenButtons/OpenOne")

	# ① 价格：品质 2 盒子在 Lv.1 设备下 30 原石/次，按钮上直接写出来
	var s0: Dictionary = ctrl.snapshot()
	eq(int(s0["open_cost"]), 30, "开盒价 = 设备等级折扣后的原石价（30）")
	ok(String(one.text).find("30 原石") >= 0, "「开启一次」按钮自带价格（%s）" % one.text)
	ok(String(s0["cost_text"]).find("30 / 次") >= 0, "右栏给出原石/次与合计（%s）" % s0["cost_text"])
	eq(one.disabled, false, "能开 ⇒ 按钮可点")

	# ② 等级不足：选品质 4 ⇒ 三个按钮置灰 + 人话原因
	wish.set_selected_box(1)
	await get_tree().process_frame
	var s1: Dictionary = ctrl.snapshot()
	eq(bool(s1["open_one_disabled"]), true, "品质 4 盒在 Lv.1 下**置灰**（不再允许注定失败的点击）")
	ok(String(s1["open_hint"]).find("等级不足") >= 0, "置灰原因说人话（%s）" % s1["open_hint"])
	ok(String(one.tooltip_text).find("等级不足") >= 0, "原因放进按钮 tooltip（不再显示文字）")

	# 直接调 Model 也必须给中文（状态行不出现 device_level_low）
	ctrl.model.open(1, 1)
	ctrl.refresh()
	await get_tree().process_frame
	var raw := String(ctrl.snapshot()["result"])
	ok(raw.find("device_level_low") < 0, "状态行**不再出现内部错误码**（%s）" % raw)
	ok(raw.find("等级") >= 0, "状态行说清原因（%s）" % raw)

	# ③ 原石不足：给品质 2 盒、清空原石 ⇒ 置灰 + 人话原因
	wish.set_selected_box(0)
	ItemService.currencies.clear()
	ItemService.grant_currency(ItemConstants.CURRENCY_GEM, 0, ItemConstants.CURRENCY_SOURCE_INIT)
	scr.refresh()
	await get_tree().process_frame
	var s2: Dictionary = ctrl.snapshot()
	eq(bool(s2["open_one_disabled"]), true, "原石 0 ⇒ 开盒置灰")
	ok(String(s2["open_hint"]).find("原石不足") >= 0, "原石不足的原因（%s）" % s2["open_hint"])

	# ④ 只剩 1 次寿命：开盒前必须强提示"会摧毁此盒"，取消则不消耗
	_reset_world()
	OperatorService.reset()
	var st2 := GameState.new_game()
	var one_use := BoxTestKit.grant(st2, 1, 2, items, -1, 1)
	scr.bind_state(st2)
	await get_tree().process_frame
	var s3: Dictionary = ctrl.snapshot()
	eq(int(s3["open_remaining"]), 1, "前置：盒子只剩 1 次")
	one.pressed.emit()
	await get_tree().process_frame
	ok(wish.is_confirm_open(), "最后 1 次 ⇒ 先弹确认（U20 硬闸门）")
	var msg := String(wish.confirm_overlay().message_text())
	ok(msg.find("摧毁") >= 0, "确认里明示会摧毁此盒（%s）" % msg)
	wish.confirm_overlay().cancel_button().pressed.emit()
	await get_tree().process_frame
	eq(one_use[0].uses_remaining, 1, "取消 ⇒ 一次都不消耗")
	one.pressed.emit()
	await get_tree().process_frame
	wish.confirm_overlay().confirm_button().pressed.emit()
	await get_tree().process_frame
	eq(st2.box_count(), 0, "确认后开完 ⇒ 盒子被摧毁")

	# 先收掉这次开盒的结果浮层（它盖在最上面，会自己吞 Esc）
	var res_ov: BoxResultOverlay = wish.get_node("ResultOverlayLayer/ResultOverlay")
	if res_ov.visible:
		res_ov.finish_now()
		res_ov.close_button().pressed.emit()
		await get_tree().process_frame

	# ⑤ 浮层关闭方式一致：Esc 关、点暗底也关（盲盒 / 模块 / 池子都一样）
	(wish.get_node("Columns/Middle/BoxSection/BoxButton") as Button).pressed.emit()
	await get_tree().process_frame
	ok(wish.is_box_overlay_visible(), "盲盒浮层已打开")
	var esc := InputEventAction.new()
	esc.action = "ui_cancel"
	esc.pressed = true
	wish._input(esc)
	await get_tree().process_frame
	eq(wish.is_box_overlay_visible(), false, "Esc 关闭盲盒浮层")
	(wish.get_node("Columns/Middle/BoxSection/BoxButton") as Button).pressed.emit()
	await get_tree().process_frame
	var backdrop := wish.get_node("BoxOverlayLayer/BoxOverlay/Backdrop") as Control
	var click := InputEventMouseButton.new()
	click.pressed = true
	click.button_index = MOUSE_BUTTON_LEFT
	backdrop.gui_input.emit(click)
	await get_tree().process_frame
	eq(wish.is_box_overlay_visible(), false, "点暗底也关闭盲盒浮层")
	(wish.get_node("Columns/Right/InfoPanel/InfoBody/PoolButton") as Button).pressed.emit()
	await get_tree().process_frame
	ok(wish.is_pool_overlay_visible(), "池子浮层已打开")
	wish._input(esc)
	await get_tree().process_frame
	eq(wish.is_pool_overlay_visible(), false, "Esc 关闭池子浮层")

	scr.queue_free()
	await get_tree().process_frame


# ══════════════════════════════════════════════════════════════════════════════
#  ④b 许愿机页：三栏布局（★ v0.41）
# ══════════════════════════════════════════════════════════════════════════════

func _test_wish_machine_layout() -> void:
	print("— §3.2b 许愿机三栏：左=盲盒/模块/产出，中=干员，右=信息/三按钮")
	_reset_world()
	OperatorService.reset()
	var st := GameState.new_game()
	var boxes := _grant_test_boxes(st, 1)
	var bx: Box = boxes[0]
	var scr = await _make_screen()
	scr.bind_state(st)
	await get_tree().process_frame
	var wish: Node = scr.page_node("WishPage")

	# ── 三栏骨架（★ v0.73：左 = 干员，中 = 盲盒操作，右 = 盲盒信息）──────────
	var left: Node = wish.get_node_or_null("Columns/Left")
	var mid: Node = wish.get_node_or_null("Columns/Middle")
	var right: Node = wish.get_node_or_null("Columns/Right")
	ok(left != null and mid != null and right != null, "三栏都存在（Left / Middle / Right）")
	eq(left.get_index(), 1, "左栏 = 干员（第 1 个孩子，前面是页边距）")
	eq(mid.get_index(), 2, "中栏 = 盲盒操作（第 2 个孩子）")
	eq(right.get_index(), 3, "右栏 = 盲盒信息（第 3 个孩子）")
	# ★ v0.98：干员列没有外框（CenterContainer），肖像直接浮在页面上
	ok(left is CenterContainer, "干员列是无外框的 CenterContainer")
	ok(not (left is PanelContainer), "肖像外没有卡片边框")
	ok(wish.get_node_or_null("TopGap") != null, "页面顶部有留白")
	ok(wish.get_node_or_null("Columns/LeftMargin") != null, "左页边距存在")
	ok(wish.get_node_or_null("Columns/RightMargin") != null, "右页边距存在")
	eq((wish.get_node("Columns/LeftMargin") as Control).custom_minimum_size.x, 120.0,
		"左页边距 120（三栏整体居中）")
	eq((wish.get_node("Columns/RightMargin") as Control).custom_minimum_size.x, 120.0,
		"右页边距 120（三栏整体居中）")
	eq((wish.get_node("Columns") as HBoxContainer).get_theme_constant("separation"), 20,
		"三栏间距 = 20")
	# ★ v0.95：干员列只显示肖像；其余信息在鼠标进入后的浮层里
	var portrait := left.get_node_or_null("Portrait")
	ok(portrait is OperatorPortrait, "干员列只显示肖像（OperatorPortrait）")
	if portrait is Control:
		eq((portrait as Control).custom_minimum_size, Vector2(420, 560),
			"肖像尺寸 420×560（3:4，v0.97 定稿）")
	var op_hover := wish.get_node_or_null("OperatorTooltipLayer/OperatorTooltip") as Control
	ok(op_hover != null and not op_hover.visible, "干员 tooltip 默认隐藏")
	ok(left.get_node_or_null("OperatorTooltip") == null, "tooltip 不再挂在肖像里面（独立层）")
	if portrait != null and op_hover != null:
		portrait.mouse_entered.emit()
		await get_tree().process_frame
		await get_tree().process_frame
		ok(op_hover.visible, "鼠标进入肖像 ⇒ tooltip 出现")
		ok(String((op_hover.get_node("Body/TitleRow/OperatorLevel") as Label).text).begins_with("Lv."),
			"tooltip 里显示等级")
		# ★ v0.99：标准 tooltip 定位 —— 光标右下 18px，越界翻到左上并夹在视口内
		wish.call("_place_operator_tooltip", Vector2(800, 500))
		ok(absf(op_hover.global_position.x - 818.0) <= 2.0
			and absf(op_hover.global_position.y - 518.0) <= 2.0,
			"tooltip 在光标右下 18px（%s）" % str(op_hover.global_position))
		wish.call("_place_operator_tooltip", Vector2(1900, 1070))
		var vr: Rect2 = wish.get_viewport_rect()
		ok(op_hover.global_position.x + op_hover.size.x <= vr.size.x - 11.0
			and op_hover.global_position.y + op_hover.size.y <= vr.size.y - 11.0,
			"贴边时 tooltip 不越出视口")
		ok(op_hover.global_position.x < 1900.0 and op_hover.global_position.y < 1070.0,
			"右边/下边放不下 ⇒ 翻到光标左上")
		op_hover.mouse_exited.emit()
		await get_tree().create_timer(0.25).timeout
		ok(not op_hover.visible, "鼠标离开 tooltip（且不在肖像上）⇒ 延迟收起")
		portrait.mouse_entered.emit()
		await get_tree().process_frame
		ok(op_hover.visible, "再次进入肖像 ⇒ tooltip 出现")
		portrait.mouse_exited.emit()
		await get_tree().create_timer(0.25).timeout
		ok(not op_hover.visible, "鼠标离开肖像 ⇒ 延迟收起")
	ok(wish.get_node_or_null("OperatorTooltipLayer/OperatorTooltip/Body/OperatorToggle") != null,
		"出战切换在 tooltip 里（仍可操作）")
	ok(left.get_node_or_null("InfoChips") == null, "左栏**不放**盲盒信息")
	ok(mid.get_node_or_null("BoxSection/BoxButton") != null, "中栏 = 扭蛋机立绘（点击选盲盒）")
	ok(mid.get_node_or_null("BoxSection/BoxTitle") == null, "盲盒文字标题已移除")
	ok(mid.get_node_or_null("MachineBg") != null, "中栏有一整块扭蛋机背景")
	ok(mid.get_node_or_null("BoxSection/BoxButton/Label") == null, "立绘上没有盲盒文字")
	ok(mid.get_node_or_null("ModuleSection/ModuleTitle") == null, "模块镶嵌文字已移除")
	ok(mid.get_node_or_null("ModuleSection/SlotDetail") == null, "模块说明文字已移除")
	var slots := mid.get_node("ModuleSection/SlotRow") as GridContainer
	eq(slots.get_child_count(), 10, "模块区 10 个默认占位")
	eq(slots.get_theme_constant("h_separation"), 12, "模块按钮横向间距 = 12")
	eq(slots.get_theme_constant("v_separation"), 12, "模块按钮纵向间距 = 12")
	eq(slots.custom_minimum_size.x, 368.0, "模块按钮组宽 368（落在柜体内）")
	eq(slots.size_flags_horizontal, Control.SIZE_SHRINK_CENTER, "模块按钮组在柜体内居中")
	ok(mid.get_node_or_null("BoxSection/BoxHint") == null, "盲盒操作提示文字已移除")
	ok(mid.get_node_or_null("OpenHint") == null, "开盒原因文字已移除（改走 tooltip）")
	ok(mid.get_node_or_null("StatusLine") == null, "结果状态文字已移除")
	eq((slots.get_child(0) as Button).disabled, false, "前 N 个可用位可点")
	eq((slots.get_child(3) as Button).disabled, true, "超出可用位是暗色扩展占位")
	ok(mid.get_node_or_null("ModuleSection/SlotRow") != null, "中栏 = 模块镶嵌（逐位按钮）")
	eq(mid.get_node("OpenButtons").get_child_count(), 3, "中栏 = 3 个开启按钮")
	# ★ v0.81/v0.90：右栏改成 **4 张数字卡**（含开盒成本）
	var chips: Node = right.get_node_or_null("InfoPanel/InfoBody/InfoChips")
	ok(chips != null, "右栏 = 盲盒信息（数字卡容器）")
	eq(chips.get_child_count(), 4, "容器里 4 张卡（次数 / 单次期望 / 剩余合计 / 开盒成本）")
	# ★ v1.07：盲盒详情 = 带边框面板；标题 / 副标题 / 主读数 / 次读数分层
	var info_panel := right.get_node_or_null("InfoPanel") as PanelContainer
	ok(info_panel != null, "盲盒详情是带边框的面板")
	if info_panel != null:
		var isb := info_panel.get_theme_stylebox("panel") as StyleBoxFlat
		ok(isb != null and isb.border_width_left > 0, "详情面板有 1px 边框")
		ok(isb != null and isb.content_margin_left >= 16.0, "详情面板有内边距")
	var info_title := right.get_node_or_null("InfoPanel/InfoBody/InfoTitle") as Label
	ok(info_title != null and info_title.get_theme_font_size("font_size") >= 20, "标题 20px（层次 1）")
	ok(right.get_node_or_null("InfoPanel/InfoBody/InfoSubtitle") != null, "标题下有副标题（层次 2）")
	var primary_panel := chips.get_child(0) as PanelContainer
	var secondary_panel := chips.get_child(1) as PanelContainer
	var primary_value := (primary_panel.get_child(0) as VBoxContainer).get_child(1) as Label
	var secondary_value := (secondary_panel.get_child(0) as VBoxContainer).get_child(1) as Label
	ok(primary_value.get_theme_font_size("font_size") > secondary_value.get_theme_font_size("font_size"),
		"主读数比次读数大（28 > 18）")
	eq(primary_value.get_theme_color("font_color"), UiTokens.ACCENT, "主读数用强调色")
	ok(right.get_node_or_null("BoxButton") == null, "右栏**不放**操作控件")
	# ★ v0.70：没有"生成物品"段；结果走浮层
	ok(wish.get_node_or_null("OperatorTooltipLayer/OperatorTooltip/Body/ResultSection") == null,
		"**没有「生成物品」段**")
	ok(wish.get_node_or_null("Columns/Middle/ResultSection") == null, "**没有「生成物品」段**（中栏也没有）")
	ok(wish.get_node_or_null("ResultOverlayLayer/ResultOverlay") != null, "有开盒结果浮层")
	eq(wish.get_node("ResultOverlayLayer/ResultOverlay").visible, false, "结果浮层默认关闭")

	# ★ v0.73 守卫：**视图里每个 `@onready` 引用都必须解析成功**。
	#   场景重排最容易踩的坑就是"节点挪了、脚本里的 $ 路径没跟着改"——那时按钮字段是 null，
	#   页面照样能渲染，只是点了没反应（本轮就发生过一次：`_open_one` 为 null）。
	var view: Node = wish
	var null_fields: Array[String] = []
	for f in ["_box_btn", "_gacha", "_pool_btn",
			"_slot_row",
			"_chip_uses", "_chip_gross", "_chip_net", "_chip_cost",
			"_open_one", "_open_ten", "_open_all", "_last_result_btn",
			"_op_toggle", "_op_effect", "_confirm_overlay",
			"_mod_overlay", "_mod_rows", "_mod_close", "_res_overlay", "_ov_rows",
			"_box_overlay", "_box_rows", "_box_close"]:
		if view.get(f) == null:
			null_fields.append(f)
	eq(null_fields, [] as Array[String], "**所有 @onready 字段都解析到节点**（空 = 有漂移）")
	# ── 右栏信息读真实值 ──────────────────────────────────────────────────────
	var ctrl: Node = wish.get_node("Controller")
	var s: Dictionary = ctrl.snapshot()
	ok(String(s["box_uses"]).find("剩余开盒次数") >= 0, "使用次数读得到（%s）" % s["box_uses"])
	# ★ v0.47：期望改成**金币口径**，且扣掉模块成本
	ok(String(s["box_expectation"]).find("单次毛期望") >= 0, "单次毛期望读得到（%s）" % s["box_expectation"])
	ok(String(s["box_expectation"]).find("金币") >= 0, "用金币作单位（不再是 TVU）")
	ok(String(s["box_expectation"]).find("净期望") >= 0, "净期望读得到")
	ok(float(s["expectation_gold_per_open"]) > 0.0, "单次毛期望 > 0（%.2f）" % s["expectation_gold_per_open"])
	eq(int(s["expectation_module_cost"]), 0, "新盒子没镶模块 ⇒ 模块成本 0")
	near(
		float(s["expectation_net"]),
		float(s["expectation_gold_per_open"]) * float(bx.uses_remaining),
		1e-6, "净期望 == 单次毛期望 × 剩余次数（无模块成本时）"
	)
	ok(String(s["cost_text"]).find("/ 次") >= 0, "开盒成本是**原石/次**的读数（%s）" % s["cost_text"])
	ok(String(s["open_one_text"]).find("原石") >= 0, "开启按钮自带价格（%s）" % s["open_one_text"])

	# ── 左栏中段：模块镶嵌（真镶嵌、真扣金币、真进位子）─────────────────────────
	print("— §3.2b 模块镶嵌（★ v0.78 逐位按钮 + 浮层）：点空位 → 选模块 → 真扣金币、真消耗一件")
	eq((s["slot_items"] as Array).size(), bx.modules.size(), "位子数 == 该盒 socket_count")
	eq(mid.get_node_or_null("ModuleSection/ModuleButtons/UnsocketButton"), null,
		"★ v0.44：**「拆卸」按钮已从场景里删除**")

	# ★ v0.77：模块是仓库实物 ⇒ 镶嵌前先发一件（否则 no_module_item）
	BoxTestKit.grant_modules(st)
	scr.refresh()
	await get_tree().process_frame
	var gold_before := ItemService.currency_balance(ItemConstants.CURRENCY_GOLD)
	var rev_before := bx.item_pool.revision
	var insts_before := ItemService.instances.size()

	# ① 每个位子一个按钮（逐位暴露）
	var slot_row: GridContainer = mid.get_node("ModuleSection/SlotRow")
	eq(slot_row.get_child_count(), 10, "默认展示 10 个模块占位（%d 个）" % slot_row.get_child_count())
	ok(String((slot_row.get_child(0) as Button).text).find("＋") >= 0,
		"空位按钮是可添加样式「＋」（%s）" % (slot_row.get_child(0) as Button).text)

	# ② 点空位 ⇒ 弹模块浮层
	ok(not wish.is_module_overlay_visible(), "点之前浮层是关的")
	(slot_row.get_child(0) as Button).pressed.emit()
	await get_tree().process_frame
	ok(wish.is_module_overlay_visible(), "**点空位 ⇒ 模块浮层出现**")
	var mod_rows: VBoxContainer = wish.get_node("ModuleOverlayLayer/ModuleOverlay/Frame/Body/Scroll/Rows")
	ok(mod_rows.get_child_count() >= 1, "浮层里列出可镶模块（%d 项）" % mod_rows.get_child_count())
	ok(String((mod_rows.get_child(0) as Button).text).find("镶嵌") >= 0,
		"每一项写明镶嵌金币成本（%s）" % (mod_rows.get_child(0) as Button).text)

	# ③ 点模块 ⇒ **先弹确认**（不可逆：花金币 + 消耗实物 + 扣 1 次寿命 + 永久锁定）
	(mod_rows.get_child(0) as Button).pressed.emit()
	await get_tree().process_frame
	ok(wish.is_confirm_open(), "点模块 ⇒ **先弹确认**（不可逆动作不再一点就生效）")
	var confirm: ConfirmOverlay = wish.confirm_overlay()
	ok(String(confirm.message_text()).find("1 次寿命") >= 0, "确认里写明扣 1 次寿命")
	ok(String(confirm.message_text()).find("永久锁定") >= 0, "确认里写明永久锁定")
	ok(String(confirm.message_text()).find("效果") >= 0, "确认里给出模块效果")
	var rev_cancel := bx.item_pool.revision
	confirm.cancel_button().pressed.emit()
	await get_tree().process_frame
	eq(bx.item_pool.revision, rev_cancel, "取消 ⇒ 不镶嵌、revision 不变")
	eq(wish.is_confirm_open(), false, "取消后确认浮层关闭")
	# 重新打开模块浮层并确认
	(slot_row.get_child(0) as Button).pressed.emit()
	await get_tree().process_frame
	ok(wish.is_module_overlay_visible(), "重新打开模块浮层")
	var mod_rows2: VBoxContainer = wish.get_node("ModuleOverlayLayer/ModuleOverlay/Frame/Body/Scroll/Rows")
	(mod_rows2.get_child(0) as Button).pressed.emit()
	await get_tree().process_frame
	ok(wish.is_confirm_open(), "再次弹出确认")
	wish.confirm_overlay().confirm_button().pressed.emit()
	await get_tree().process_frame
	var s2: Dictionary = ctrl.snapshot()
	ok(String(s2["result"]).find("镶嵌成功") >= 0, "镶嵌成功（%s）" % s2["result"])
	ok(bx.modules[0] != null, "第 1 位真的装上了模块")
	eq(bx.item_pool.revision, rev_before + 1, "revision +1（池子编辑的唯一失效依据）")
	ok(ItemService.currency_balance(ItemConstants.CURRENCY_GOLD) < gold_before, "金币真扣")
	eq(ItemService.instances.size(), insts_before - 1, "**消耗一件模块实物**（实例数 −1）")
	ok(not wish.is_module_overlay_visible(), "镶完浮层自动关闭")
	eq((mid.get_node("ModuleSection/SlotRow").get_child(0) as Button).disabled, true,
		"已镶的位子按钮**置灰**（永久锁定，无拆卸）")

	# ★ v0.47：镶了模块 ⇒ 模块成本 C 进读数，净期望 = 毛期望 × 剩余次数 − C
	eq(int(s2["expectation_module_cost"]), 20, "模块成本 = 该模块的 gold_cost（20）")
	near(
		float(s2["expectation_net"]),
		float(s2["expectation_gold_per_open"]) * float(bx.uses_remaining) - 20.0,
		1e-6, "净期望 = 单次毛期望 × 剩余次数 − 20（一次性全额扣，不摊）"
	)
	eq(bx.modules[0].module_id, &"mod_ban_home_q1", "装的是 20 金币的那个模块")

	print("— §3.2b 占用位终局：镶上即锁定，UI 不再提供任何取下入口")
	scr.refresh()
	await get_tree().process_frame
	# ★ v0.78：占用位 = 按钮置灰（点不动），不再有"镶嵌按钮"这一层
	var slot0 := mid.get_node("ModuleSection/SlotRow").get_child(0) as Button
	eq(slot0.disabled, true, "已占用的位子**按钮置灰**（没有替换、没有拆卸）")
	ok(String(slot0.text).find("mod_ban_home_q1") >= 0 or String(slot0.text).find("排除") >= 0,
		"按钮上写着镶的是什么（%s）" % slot0.text)
	eq(bx.modules[0].module_id, &"mod_ban_home_q1", "原位子的模块名 = mod_ban_home_q1（原封不动）")

	# ── 中栏：干员出战切换（免费、即时影响排除）───────────────────────────────
	print("— §3.2b 中栏干员：出战切换影响排除目标")
	var op0: Dictionary = ctrl.snapshot()["operator"]
	eq(op0["active"], true, "默认出战")
	ok(String(op0["bans"]).find("排除：") >= 0, "显示排除目标（%s）" % op0["bans"])
	ok(String(op0["bans"]).find("无") < 0, "出战时排除目标非空")
	var toggle: Button = wish.get_node("OperatorTooltipLayer/OperatorTooltip/Body/OperatorToggle")
	toggle.pressed.emit()
	await get_tree().process_frame
	var op1: Dictionary = ctrl.snapshot()["operator"]
	eq(op1["active"], false, "点击后撤回")
	ok(String(op1["bans"]).find("无") >= 0, "未出战 ⇒ 排除目标清空（%s）" % op1["bans"])
	scr.queue_free()
	await get_tree().process_frame


# ══════════════════════════════════════════════════════════════════════════════
#  ④c 许愿机页：池子（显示 / 隐藏 / 禁用 + 添加）★ v0.45
# ══════════════════════════════════════════════════════════════════════════════

func _test_pool_overlay() -> void:
	print("— §3.2d 看池子浮层：玩家视角的 物品 / 概率 / 价值 / 状态（不再漏内部 bp）")
	_reset_world()
	OperatorService.reset()
	var st := GameState.new_game()
	var boxes := _grant_test_boxes(st, 1)
	var bx: Box = boxes[0]
	var scr = await _make_screen()
	scr.bind_state(st)
	await get_tree().process_frame
	var wish: Node = scr.page_node("WishPage")
	var overlay: Control = wish.get_node("PoolOverlayLayer/PoolOverlay")
	var rows: VBoxContainer = wish.get_node("PoolOverlayLayer/PoolOverlay/Frame/Body/Scroll/Rows")
	var note: Label = wish.get_node("PoolOverlayLayer/PoolOverlay/Frame/Body/Note")
	var totals: Label = wish.get_node("PoolOverlayLayer/PoolOverlay/Frame/Body/Totals")
	var close_btn: Button = wish.get_node("PoolOverlayLayer/PoolOverlay/Frame/Body/CloseButton")

	var data_btn: Button = wish.get_node("Columns/Right/InfoPanel/InfoBody/PoolButton")
	ok(data_btn != null, "看池子的按钮在**盲盒详情（右栏）**")
	eq(data_btn.text, "查看能开出什么", "按钮文案是玩家能懂的话")
	eq(overlay.visible, false, "默认不显示浮层")

	# 基础表格：8 件全显示 ⇒ 8 行；每行 = 物品 / 概率 / 价值 / 状态
	eq(rows.get_child_count(), bx.item_pool.base_items.size(),
		"浮层列出 %d 行（= 池内件数）" % bx.item_pool.base_items.size())
	var first := rows.get_child(0) as HBoxContainer
	ok(first != null, "有数据行")
	if first != null:
		eq(first.get_child_count(), 4, "一行四列：物品 / 概率 / 价值 / 状态")
		var item_box := first.get_child(0) as HBoxContainer
		ok(item_box != null and item_box.get_child_count() >= 2, "物品列 = 品质色点 + 名称/品质")
		if item_box != null and item_box.get_child_count() >= 2:
			var name_lbl := item_box.get_child(1).get_child(0) as Label
			ok(name_lbl != null and name_lbl.text != "", "物品名非空（%s）" % (name_lbl.text if name_lbl != null else ""))
		ok(String((first.get_child(1) as Label).text).ends_with("%"),
			"概率用百分比（%s）" % (first.get_child(1) as Label).text)
		ok(String((first.get_child(2) as Label).text).find("金币") >= 0,
			"价值用金币（%s）" % (first.get_child(2) as Label).text)
	ok(String(totals.text).find("空手") >= 0, "合计行写「空手概率」（%s）" % totals.text)
	ok(String(totals.text).find("金币") >= 0, "合计行给出金币期望")
	ok(String(totals.text).find("bp") < 0, "**不再把内部权重(bp)漏给玩家**")
	ok(String(note.text).find("隐藏") < 0, "没有隐藏项 ⇒ 不提示隐藏")

	print("— §3.2d 点按钮开浮层；隐藏项行在、信息打码")
	data_btn.pressed.emit()
	await get_tree().process_frame
	eq(overlay.visible, true, "点击后浮层可见")
	close_btn.pressed.emit()
	await get_tree().process_frame
	eq(overlay.visible, false, "「关闭」把它收起来")

	# 造一个隐藏项 + 一个禁用项，再刷新
	var hidden_id: StringName = bx.item_pool.base_items[0].item_id
	bx.item_pool.set_state(hidden_id, ItemPool.ItemState.HIDDEN)
	var disabled_id: StringName = bx.item_pool.base_items[1].item_id
	PoolBuff.disable(st, bx.box_id, disabled_id)
	bx.item_pool.revision += 1
	scr.refresh()
	await get_tree().process_frame
	eq(rows.get_child_count(), bx.item_pool.base_items.size(),
		"隐藏项**仍占一行**（行在、信息打码；禁用项也在表里）")
	ok(String(note.text).find("隐藏") >= 0, "提示里说明有隐藏项（%s）" % note.text)

	var found_hidden := false
	var found_disabled := false
	for ch in rows.get_children():
		var r := ch as HBoxContainer
		if r == null or r.get_child_count() < 4:
			continue
		var item_box2 := r.get_child(0) as HBoxContainer
		var nm := String((item_box2.get_child(1).get_child(0) as Label).text)
		var st_txt := String((r.get_child(3) as Label).text)
		if nm == "？？？" and st_txt == "隐藏":
			found_hidden = true
			eq((r.get_child(1) as Label).text, "—", "隐藏行不显示概率")
			eq((r.get_child(2) as Label).text, "—", "隐藏行不显示价值")
		if st_txt == "禁用":
			found_disabled = true
			eq((r.get_child(1) as Label).text, "0.00%", "禁用行概率显示 0.00%")
	ok(found_hidden, "隐藏行在、信息打码")
	ok(found_disabled, "禁用行确实在表里（概率 0）")

	print("— §3.2d 排序：概率↓ / 价值↓ 真的换顺序（且不动数据）")
	var sort_picker: OptionButton = wish.get_node("PoolOverlayLayer/PoolOverlay/Frame/Body/SortRow/SortPicker")
	eq(sort_picker.item_count, WishMachineModel.SORT_MODES.size(), "排序下拉有 3 个选项（★ v0.52：售价并入价值）")
	eq(sort_picker.selected, 0, "默认 = 池内顺序")

	var rev_before := bx.item_pool.revision
	var weights_before := PoolService.get_pool_state(st, bx.box_id).weights_bp.duplicate()

	# 价值 ↓：首行价值必须是全表最大（价值 = 第 2 列）
	sort_picker.select(2)
	sort_picker.item_selected.emit(2)
	await get_tree().process_frame
	var first_val := 0
	var max_val := -1
	for ch in rows.get_children():
		var r := ch as HBoxContainer
		if r == null or r.get_child_count() < 4:
			continue
		var txt := String((r.get_child(2) as Label).text)
		if txt != "—":
			max_val = maxi(max_val, int(txt.split(" ")[0]))
	if rows.get_child_count() > 0:
		first_val = int(String((rows.get_child(0).get_child(2) as Label).text).split(" ")[0])
	eq(first_val, max_val, "价值 ↓：首行价值 == 全表最大值（%d）" % max_val)

	# 概率 ↓
	sort_picker.select(1)
	sort_picker.item_selected.emit(1)
	await get_tree().process_frame
	var first_prob := String((rows.get_child(0).get_child(1) as Label).text)
	var max_prob := 0.0
	for ch in rows.get_children():
		var r := ch as HBoxContainer
		if r == null or r.get_child_count() < 4:
			continue
		var txt := String((r.get_child(1) as Label).text)
		if txt != "—":
			max_prob = maxf(max_prob, txt.trim_suffix("%").to_float())
	eq(String(first_prob).trim_suffix("%").to_float(), max_prob, "概率 ↓：首行概率 == 全表最大值")

	# 排序不碰数据
	eq(bx.item_pool.revision, rev_before, "排序不推进 revision（不是写入）")
	eq(PoolService.get_pool_state(st, bx.box_id).weights_bp, weights_before, "排序不改分布")

	# 回到池内顺序
	sort_picker.select(0)
	sort_picker.item_selected.emit(0)
	await get_tree().process_frame
	eq(first_val >= 0, true, "回到池内顺序也能正常渲染")
	ok(String(note.text).find("池内顺序") >= 0, "说明行标明当前排序（%s）" % note.text)

	print("— §3.2d ★ v0.52b 打开浮层会先取最新数据（外部改动也算）")
	var tail_id: StringName = bx.item_pool.base_items[bx.item_pool.base_items.size() - 1].item_id
	bx.item_pool.set_state(tail_id, ItemPool.ItemState.DISABLED)
	bx.item_pool.revision += 1
	overlay.visible = false
	data_btn.pressed.emit()
	await get_tree().process_frame
	eq(overlay.visible, true, "按钮把浮层打开了")
	var found_tail := false
	for ch in rows.get_children():
		var r := ch as HBoxContainer
		if r != null and r.get_child_count() >= 4 and String((r.get_child(3) as Label).text) == "禁用":
			found_tail = true
	ok(found_tail, "打开时重新取数 ⇒ 外部改的禁用项立刻反映在表里")

	print("— §3.2d ★ v0.52c 浮层开着时也始终最新（订阅 pool_changed）")
	eq(overlay.visible, true, "前置：浮层是开着的")
	var rows_before := rows.get_child_count()
	var victim: StringName = &""
	for d in bx.item_pool.base_items:
		if d != null and bx.item_pool.state_of(d.item_id) == ItemPool.ItemState.SHOWN:
			victim = d.item_id
			break
	ok(victim != &"", "前置：找到一件显示态的物件（%s）" % victim)
	ok(PoolBuff.disable(st, bx.box_id, victim)["ok"], "用 buff 禁用（发出 pool_changed）")
	await get_tree().process_frame
	eq(rows.get_child_count(), rows_before, "行数不变（禁用不删行）")
	var live_ok := false
	for ch in rows.get_children():
		var r := ch as HBoxContainer
		if r != null and r.get_child_count() >= 4 and String((r.get_child(3) as Label).text) == "禁用":
			live_ok = true
	ok(live_ok, "**没有手动 refresh，浮层也立刻反映这次禁用**（订阅生效）")
	scr.queue_free()
	await get_tree().process_frame

# ══════════════════════════════════════════════════════════════════════════════
#  ①c tab 样式必须在"真实进入流程"里就位（★ v0.53）
# ══════════════════════════════════════════════════════════════════════════════

## 复现真实流程：**只把场景加进树、让它自己 `_ready`**，不调 `bind_state` / `refresh`。
##
## 这条测试是为了钉住一个真实缺陷：`_ready` 里打的 tab 覆盖会在**首次布局后被清掉**，
## 而之后直到玩家点 tab 才有下一次 `refresh()` ⇒ **一进游戏 tab 还是小的**。
## 所以这里刻意"什么都不额外调用"，只等布局完成。
func _test_tab_style_survives_first_layout() -> void:
	print("— §3.0c tab 样式在首次布局后仍生效（真实进入路径：只 _ready + 布局）")
	_reset_world()
	var st := GameState.new_game()
	GameSession.state = st
	var packed: PackedScene = load("res://src/flow/scenes/game_screen.tscn")
	var scr: Node = packed.instantiate()
	add_child(scr)                       # 不加 bind_state、不调 refresh
	await get_tree().process_frame
	await get_tree().process_frame
	var tabs: TabContainer = scr.get_node("Tabs")
	var bar: TabBar = tabs.get_tab_bar()
	eq(bar.get_theme_font_size("font_size"), scr.TAB_FONT_SIZE,
		"布局结束后字体仍是 %d（没被清回 16）" % scr.TAB_FONT_SIZE)
	var rect := bar.get_tab_rect(0)
	ok(rect.size.y >= 40.0, "布局结束后 tab 高度仍 ≥ 40px（实际 %.0f）" % rect.size.y)
	ok(rect.size.x >= 90.0, "布局结束后 tab 宽度仍 ≥ 90px（实际 %.0f）" % rect.size.x)
	scr.queue_free()
	await get_tree().process_frame

# ══════════════════════════════════════════════════════════════════════════════
#  ⑤b 市场页：生成盲盒（★ v0.57：用物品品质换盲盒，不消耗该物品）
# ══════════════════════════════════════════════════════════════════════════════

## ★ v0.62：市场**不再有"生成盲盒"入口**（用户裁决），本用例只测"待售盲盒"与"卖盲盒"。
func _test_market_boxes() -> void:
	_reset_world()
	MarketService.reset()
	var st := GameState.new_game()
	GameSession.state = st
	# ★ v0.74：页面与 tab 条之间必须有间距（选中的 tab 背景比其它高约 10px，贴住会压掉页面第一行）
	var scr = await _make_screen()
	scr.bind_state(st)
	await get_tree().process_frame
	var mkt: Node = scr.page_node("MarketPage")
	var ctrl: Node = mkt.get_node("Controller")
	print("— §3.5d 市场：刷新生成 8 个待售盲盒，每张卡一个购买按钮")
	var box_grid: GridContainer = mkt.get_node("BoxScroll/BoxGrid")
	eq(box_grid.columns, 2, "盲盒区同样一行 2 列")
	var box_cards: Array = ctrl.snapshot()["box_cards"]
	eq(box_cards.size(), MarketService.BOX_SLOTS, "本次上架 8 个盲盒")
	# 每张卡都有"购买盲盒"按钮
	var buy_buttons := 0
	for btn in _all_buttons(box_grid):
		if String(btn.text) == "购买盲盒":
			buy_buttons += 1
	eq(buy_buttons, box_cards.size(), "**每个盲盒都有自己的购买按钮**（%d 个）" % buy_buttons)
	# 买第一个：金币 −买价、盒子上架少一个、进玩家清单
	var first_card: Dictionary = box_cards[0]
	var gold_before_box_buy := ItemService.currency_balance(ItemConstants.CURRENCY_GOLD)
	var boxes_in_state := st.box_count()
	var first_btn := _first_button_in(box_grid)
	ok(first_btn != null, "能取到第一张卡的购买按钮")
	first_btn.pressed.emit()
	await get_tree().process_frame
	var s_buy: Dictionary = ctrl.snapshot()
	ok(String(s_buy["result"]).find("买入盲盒成功") >= 0, "买盒成功（%s）" % s_buy["result"])
	eq(ItemService.currency_balance(ItemConstants.CURRENCY_GOLD),
		gold_before_box_buy - int(first_card["price"]), "金币 −买价")
	eq((s_buy["box_cards"] as Array).size(), MarketService.BOX_SLOTS - 1, "上架少一个")
	eq(st.box_count(), boxes_in_state + 1, "盒子进了玩家仓库")

	scr.queue_free()
	await get_tree().process_frame

## ★ v0.58：取网格里第一张卡片上的"购买"按钮（卡片是代码建的，结构固定：Panel>VBox>3 子）。
func _first_buy_button(grid: GridContainer) -> Button:
	for card in grid.get_children():
		if card is PanelContainer:
			for ch in card.get_children():
				if ch is VBoxContainer:
					for sub in ch.get_children():
						if sub is Button:
							return sub
	return null

## ★ v0.60：取网格里第一个 Button（盲盒卡片结构：Panel>VBox>[Label,Label,Label,Button]）。
func _first_button_in(grid: GridContainer) -> Button:
	var all := _all_buttons(grid)
	return all[0] if all.size() > 0 else null


## 递归收集某个节点下的所有 Button（卡片内部结构变了也不用改测试）。
func _all_buttons(node: Node) -> Array[Button]:
	var out: Array[Button] = []
	for ch in node.get_children():
		if ch is Button:
			out.append(ch)
		out.append_array(_all_buttons(ch))
	return out

## ★ v0.61：套系删除 ⇒ 测试用"按品质造盒"（取内容表前 8 件，顺序确定）。
func _grant_test_boxes(st: GameState, count: int) -> Array[Box]:
	var items: Array[ItemDef] = []
	# 必须包含模块内容的目标物品（`home_q1` / `energy_q1`），否则"可镶嵌模块"过滤后为空
	for want in [&"home_q1", &"energy_q1"]:
		var d0 := ItemCatalog.get_def(want)
		if d0 != null:
			items.append(d0)
	for id in ItemCatalog.all_item_ids():
		if items.size() >= 8:
			break
		var d := ItemCatalog.get_def(id)
		if d != null and not items.has(d):
			items.append(d)
	return BoxTestKit.grant(st, count, 2, items)

## ★ v0.65：池子数据里"隐藏项不显示信息"——下拉用 ？？？ 占位、浮层不陈列它们。
func _test_pool_hidden_info() -> void:
	print("— ★ v0.68 池子数据：隐藏项行在、信息打码（池子编辑控件已移除）")
	_reset_world()
	var st := GameState.new_game()
	GameSession.state = st
	var scr = await _make_screen()
	scr.bind_state(st)
	await get_tree().process_frame
	var wm: Node = scr.page_node("WishPage").get_node("Controller")
	# 生成一个盒子：材料显示、其余隐藏
	var gen_r := GachaService.generate_box(st, &"home_q3", 6, 777)
	ok(gen_r["ok"], "生成一个 6 件盒")
	var gb: Box = gen_r["box"]
	var boxes: Array = st.pending_boxes
	var idx := -1
	for i in boxes.size():
		if (boxes[i] as Box).box_id == gb.box_id:
			idx = i
	if wm.has_method("set_box_index"):
		wm.set_box_index(idx)
	scr.refresh()
	await get_tree().process_frame
	# 隐藏项的名字集合
	var names: Array[String] = []
	for d in gb.item_pool.base_items:
		if d != null and gb.item_pool.state_of(d.item_id) == ItemPool.ItemState.HIDDEN:
			names.append(d.display_name)
	# ★ 浮层表格：行在、信息打码
	var table: Dictionary = wm.snapshot()
	var rows: Array = table.get("pool_table_rows", [])
	eq(rows.size(), 6, "浮层列出全部 6 件（隐藏项也占一行）")
	var masked_rows := 0
	var leaks := 0
	for r in rows:
		if bool(r.get("masked", false)):
			masked_rows += 1
			eq(String(r["name"]), "？？？", "打码行不显示名称")
			eq(int(r["weight_bp"]), 0, "打码行不显示权重")
			eq(float(r["prob"]), 0.0, "打码行不显示概率")
			eq(int(r["value"]), 0, "打码行不显示价值")
		else:
			for nm in names:
				if String(r["name"]).contains(nm):
					leaks += 1
	eq(masked_rows, names.size(), "**%d 个隐藏项各占一行、全部打码**" % masked_rows)
	eq(leaks, 0, "**未打码的行里不出现隐藏项的名字**（泄露 %d 次）" % leaks)
	var note := String(table.get("pool_table_note", ""))
	ok(note.find("隐藏") >= 0, "注脚说明隐藏项信息不展示（%s）" % note)
	# ★ 页面结构：池子编辑控件不存在（只有「池子数据」按钮）
	var wish: Node = scr.page_node("WishPage")
	ok(wish.get_node_or_null("OperatorTooltipLayer/OperatorTooltip/Body/PoolSection") == null, "页面**没有**池子编辑段")
	ok(wish.get_node_or_null("Columns/Right/InfoPanel/InfoBody/PoolButton") != null,
		"看池子的按钮在盲盒详情（右栏，玩家能找到）")
	scr.queue_free()
	await get_tree().process_frame


func _test_tab_switch_refreshes() -> void:
	print("— §3.4 切 tab 刷新：别处加物品后切回仓库页能看到")
	_reset_world()
	var st := GameState.new_game()
	var scr = await _make_screen()
	scr.bind_state(st)
	await get_tree().process_frame
	var wh: Node = scr.page_node("WarehousePage")
	var items_lbl: Label = wh.get_node("Columns/Right/Items")

	ok(String(items_lbl.text).find("还没有物品") >= 0, "前置：开局仓库无物品（View 已渲染）")

	# 直接 grant 一件物品（不经过 scr.refresh()）——模拟在别的页开盒 / 买进物品
	ItemService.grant(&"home_q1", {"kind": ItemConstants.KIND_UNLOCK})
	# ★ View 的 Label 文本是上次 render 写的，未切 tab 不更新
	ok(String(items_lbl.text).find("还没有物品") >= 0, "未切 tab ⇒ View 仍是旧值（尚未刷新）")

	# ★ v0.54：默认落在许愿机（0）⇒ 切到仓库页（1）就会触发 `tab_changed` ⇒ 重新渲染出新物品
	var tabs: TabContainer = scr.get_node("Tabs")
	eq(tabs.current_tab, 0, "前置：默认在许愿机（第一个 tab）")
	tabs.current_tab = 1          # 切到仓库页
	await get_tree().process_frame
	ok(String(items_lbl.text).find("家居物品") >= 0, "切到仓库页 ⇒ View 显示新物品")
	ok(String(items_lbl.text).find("白×1") >= 0, "档位计数也更新")
	scr.queue_free()
	await get_tree().process_frame


func _test_company_page() -> void:
	print("— §3.5 公司页：显示等级 / 路线 / 升级配方 / 产出 / 库存 / 金币")
	_reset_world()
	CompanyService.reset()
	var st := GameState.new_game()
	var scr = await _make_screen()
	scr.bind_state(st)
	await get_tree().process_frame
	var cmp: Node = scr.page_node("CompanyPage")
	var ctrl: Node = cmp.get_node("Controller")
	var s: Dictionary = ctrl.snapshot()

	ok(String(s["level"]).find("Lv.1 / Lv.5") >= 0, "显示公司等级（%s）" % s["level"])
	ok(String(s["route"]).find("标准线") >= 0, "显示培养路线（%s）" % s["route"])
	ok(String(s["upgrade_text"]).find("升级") >= 0, "显示升级按钮文案（%s）" % s["upgrade_text"])
	ok(String(s["gold"]).find("金币") >= 0, "显示金币余额（%s）" % s["gold"])

	print("— §3.5 公司页：升级真提交物品")
	# 开局仓库无物品 ⇒ 升级置灰（配方物品不足）
	eq(s["upgrade_disabled"], true, "配方物品不足 ⇒ 升级置灰")
	# 提交配方物品（home_q1 ×1）
	ItemService.grant(&"home_q1", {"kind": ItemConstants.KIND_UNLOCK})
	scr.refresh()
	await get_tree().process_frame
	var s2: Dictionary = ctrl.snapshot()
	eq(s2["upgrade_disabled"], false, "配方物品够 ⇒ 升级可点")
	var up_btn: Button = cmp.get_node("UpgradeButton")
	up_btn.pressed.emit()
	await get_tree().process_frame
	var s3: Dictionary = ctrl.snapshot()
	ok(String(s3["result"]).find("升级成功") >= 0, "升级成功（%s）" % s3["result"])
	ok(String(s3["level"]).find("Lv.2") >= 0, "面板等级刷新（%s）" % s3["level"])

	print("— §3.5 公司页：买盲盒真扣金币发盒")
	# 产出库存 + 给金币
	CompanyService.ensure_produced(1000)
	ItemService.grant_currency(ItemConstants.CURRENCY_GOLD, 100000,
		ItemConstants.CURRENCY_SOURCE_INIT)
	scr.refresh()
	await get_tree().process_frame
	var s4: Dictionary = ctrl.snapshot()
	eq(s4["buy_disabled"], false, "有库存 + 金币够 ⇒ 买盲盒可点")
	var box_before := st.box_count()
	var buy_btn: Button = cmp.get_node("BuyButton")
	buy_btn.pressed.emit()
	await get_tree().process_frame
	var s5: Dictionary = ctrl.snapshot()
	ok(String(s5["result"]).find("买入成功") >= 0, "买盲盒成功（%s）" % s5["result"])
	eq(st.box_count(), box_before + 1, "盲盒 +1（发进清单）")
	scr.queue_free()
	await get_tree().process_frame


func _test_operator_page() -> void:
	print("— §3.6 干员页：显示等级 / 路线 / 排除目标 / 出战状态")
	_reset_world()
	OperatorService.reset()
	var st := GameState.new_game()
	var scr = await _make_screen()
	scr.bind_state(st)
	await get_tree().process_frame
	var opr: Node = scr.page_node("OperatorPage")
	var ctrl: Node = opr.get_node("Controller")
	var s: Dictionary = ctrl.snapshot()

	ok(String(s["level"]).find("Lv.1 / Lv.5") >= 0, "显示干员等级（%s）" % s["level"])
	ok(String(s["route"]).find("精准线") >= 0, "显示养成路线（%s）" % s["route"])
	ok(String(s["bans"]).find("排除") >= 0, "显示排除目标（%s）" % s["bans"])
	eq(s["toggle_active"], true, "默认出战（active == true）")
	ok(String(s["toggle_text"]).find("出战中") >= 0, "出战按钮文案（%s）" % s["toggle_text"])

	print("— §3.6 干员页：出战切换（无代价，即时生效）")
	var toggle_btn: Button = opr.get_node("ToggleButton")
	toggle_btn.pressed.emit()
	await get_tree().process_frame
	var s2: Dictionary = ctrl.snapshot()
	eq(s2["toggle_active"], false, "点击后未出战")
	ok(String(s2["bans"]).find("无排除") >= 0, "未出战 ⇒ 排除目标清空（%s）" % s2["bans"])
	toggle_btn.pressed.emit()
	await get_tree().process_frame
	var s3: Dictionary = ctrl.snapshot()
	eq(s3["toggle_active"], true, "再点恢复出战")

	print("— §3.6 干员页：升级真提交物品")
	eq(s3["upgrade_disabled"], true, "配方物品不足 ⇒ 升级置灰")
	ItemService.grant(&"home_q1", {"kind": ItemConstants.KIND_UNLOCK})
	scr.refresh()
	await get_tree().process_frame
	var s4: Dictionary = ctrl.snapshot()
	eq(s4["upgrade_disabled"], false, "配方物品够 ⇒ 升级可点")
	var up_btn: Button = opr.get_node("UpgradeButton")
	up_btn.pressed.emit()
	await get_tree().process_frame
	var s5: Dictionary = ctrl.snapshot()
	ok(String(s5["result"]).find("升级成功") >= 0, "升级成功（%s）" % s5["result"])
	ok(String(s5["level"]).find("Lv.2") >= 0, "面板等级刷新（%s）" % s5["level"])
	scr.queue_free()
	await get_tree().process_frame

# ══════════════════════════════════════════════════════════════════════════════
#  ⑥ 市场页（★ v0.68：卡片买入、无卖出控件、无生成入口）
# ══════════════════════════════════════════════════════════════════════════════

func _test_market_page() -> void:
	print("— §3.3 市场页：金币/倒计时/上架卡片（无卖出、无生成入口）")
	_reset_world()
	MarketService.reset()
	var st := GameState.new_game()
	GameSession.state = st
	var scr = await _make_screen()
	scr.bind_state(st)
	await get_tree().process_frame
	var mkt: Node = scr.page_node("MarketPage")
	var ctrl: Node = mkt.get_node("Controller")
	var s: Dictionary = ctrl.snapshot()

	ok(String(s["gold"]).find("金币") >= 0, "显示金币余额（%s）" % s["gold"])
	ok(String(s["refresh"]).find("距刷新") >= 0, "显示刷新倒计时（%s）" % s["refresh"])
	eq((s["listing_cards"] as Array).size(), MarketService.SLOT_COUNT, "上架卡片 = SLOT_COUNT")
	var grid: GridContainer = mkt.get_node("Scroll/Grid")
	eq(grid.columns, 2, "上架清单一行 2 列")
	eq(grid.get_child_count(), MarketService.SLOT_COUNT, "网格里铺了 SLOT_COUNT 张卡片")
	eq(mkt.has_node("SellRow") or mkt.has_node("SellBoxRow"), false, "**没有卖出控件**")
	eq(mkt.has_node("GenRow"), false, "**没有「生成盲盒」入口**")

	print("— §3.3 市场页：买入真扣金币、真发实例")
	ItemService.grant_currency(ItemConstants.CURRENCY_GOLD, 100000,
		ItemConstants.CURRENCY_SOURCE_INIT)
	scr.refresh()
	await get_tree().process_frame
	var gold_before := ItemService.currency_balance(ItemConstants.CURRENCY_GOLD)
	var inst_before := ItemService.instances.size()
	var buy_btn: Button = _first_button_in(grid)
	ok(buy_btn != null, "第一张卡片有购买按钮")
	buy_btn.pressed.emit()
	await get_tree().process_frame
	var s2: Dictionary = ctrl.snapshot()
	ok(String(s2["result"]).find("买入成功") >= 0, "买入成功（%s）" % s2["result"])
	ok(ItemService.currency_balance(ItemConstants.CURRENCY_GOLD) < gold_before, "金币真扣")
	ok(ItemService.instances.size() > inst_before, "真发了一个实例")
	scr.queue_free()
	await get_tree().process_frame

## ★ v0.69 回归：**在市场页买入后，顶栏金币读数立刻更新**（不必切 tab）。
## 根因：顶栏只在 `GameScreen.refresh()` 时重读，页面内事务不会触发它。
func _test_top_bar_updates_after_buy() -> void:
	print("— ★ v0.69 顶栏：市场买入后金币读数即时更新")
	_reset_world()
	MarketService.reset()
	var st := GameState.new_game()
	GameSession.state = st
	ItemService.grant_currency(ItemConstants.CURRENCY_GOLD, 5000,
		ItemConstants.CURRENCY_SOURCE_INIT)
	var scr = await _make_screen()
	scr.bind_state(st)
	await get_tree().process_frame
	var gold_lbl: Label = scr.get_node("TopBar/Gold")
	var before := gold_lbl.text
	var mkt: Node = scr.page_node("MarketPage")
	var grid: GridContainer = mkt.get_node("Scroll/Grid")
	var btn := _first_button_in(grid)
	ok(btn != null, "市场有可买卡片")
	# 记下这一件的买价（快照里带 price）
	var ctrl: Node = mkt.get_node("Controller")
	var cards: Array = ctrl.snapshot()["listing_cards"]
	var price := int((cards[0] as Dictionary)["price"])
	btn.pressed.emit()
	await get_tree().process_frame
	var after := gold_lbl.text
	ok(before != after, "**买入后顶栏立刻变化**（%s → %s）" % [before, after])
	eq(int(after.replace("金币 ", "")), int(before.replace("金币 ", "")) - price,
		"顶栏金币正好减去这一件的买价 %d" % price)
	scr.queue_free()
	await get_tree().process_frame

## ★ v0.74 回归：**页面顶部必须留 `PAGE_TOP_GAP`**，否则选中的 tab 背景压住页面第一行。
func _test_page_top_gap() -> void:
	print("— ★ v0.74 页面顶部间距：页面起点 = tab 高 + PAGE_TOP_GAP")
	var st := GameState.new_game()
	var scr = await _make_screen()
	scr.bind_state(st)
	await get_tree().process_frame
	await get_tree().process_frame
	var tabs: TabContainer = scr.get_node("Tabs")
	var bar: TabBar = tabs.get_tab_bar()
	var page: Control = tabs.get_child(0)
	var bar_bottom := bar.global_position.y + bar.size.y
	ok(float(GameTabs.PAGE_TOP_GAP) > 0.0, "间距规格 > 0（%0.1f）" % GameTabs.PAGE_TOP_GAP)
	near(page.global_position.y, bar_bottom + GameTabs.PAGE_TOP_GAP, 0.5,
		"页面起点 = tab 条底 %.1f + 间距 %.1f（实际 %.1f）" % [
			bar_bottom, GameTabs.PAGE_TOP_GAP, page.global_position.y])
	# 页面里第一个控件也不能压到 tab 条上（★ v0.93：Header 删除后第一个孩子是 Columns）
	var first: Control = page.get_node("Columns")
	ok(first.global_position.y >= bar_bottom + GameTabs.PAGE_TOP_GAP - 0.5,
		"首个控件在 tab 条之下（%.1f ≥ %.1f）" % [first.global_position.y, bar_bottom + GameTabs.PAGE_TOP_GAP])
	scr.queue_free()
	await get_tree().process_frame

## ★ v0.75 回归：**切 tab 之后页面偏移不能被 TabContainer 覆盖**（否则内容又盖住 tab）。
func _test_page_offset_survives_tab_switch() -> void:
	print("— ★ v0.75 切 tab 后偏移仍成立")
	var st := GameState.new_game()
	var scr = await _make_screen()
	scr.bind_state(st)
	await get_tree().process_frame
	await get_tree().process_frame
	var tabs: TabContainer = scr.get_node("Tabs")
	var bar: TabBar = tabs.get_tab_bar()
	var want := bar.global_position.y + bar.size.y + GameTabs.PAGE_TOP_GAP
	# 依次切到每个 tab，每次切换后都检查"当前页"的偏移
	var ok_all := true
	var worst := 0.0
	for i in tabs.get_tab_count():
		tabs.current_tab = i
		await get_tree().process_frame
		await get_tree().process_frame
		var page: Control = tabs.get_child(i)
		var dy := absf(page.global_position.y - want)
		if dy > 0.5:
			ok_all = false
			worst = maxf(worst, dy)
	ok(ok_all, "**每个 tab 切过去后页面偏移都 == tab 底 + 间距**（最大偏差 %.2f）" % worst)
	scr.queue_free()
	await get_tree().process_frame

## ★ v0.80 回归：**切换盲盒不会改变版面**（位子数 3 → 5 也不许把三栏挤变形）。
func _test_layout_stable_across_box_switch() -> void:
	print("— ★ v0.80 切盒不改版面：三栏宽度 / 各行位置不变")
	_reset_world()
	var st := GameState.new_game()
	GameSession.state = st
	# 两个位子数不同的盒子：品质 2 ⇒ 3 位；品质 4 ⇒ 5 位
	GachaService.grant_random_box(st, 2, 8, &"a", 1)
	GachaService.grant_random_box(st, 4, 12, &"b", 2)
	var scr = await _make_screen()
	scr.bind_state(st)
	await get_tree().process_frame
	await get_tree().process_frame
	var page: Node = scr.page_node("WishPage")
	var cols: Node = page.get_node("Columns")
	var left: Control = cols.get_node("Left")
	var mid: Control = cols.get_node("Middle")
	var right: Control = cols.get_node("Right")
	var row: Control = page.get_node("Columns/Middle/ModuleSection/SlotRow")
	var open_row: Control = page.get_node("Columns/Middle/OpenButtons")
	var before := [left.size, mid.size, right.size, row.position, row.size, open_row.position]
	eq(row.get_child_count(), 10, "默认展示 10 个模块占位")
	var first_slot := row.get_child(0) as Button
	eq(first_slot.text, "＋", "可用空位是「＋」可添加样式")
	eq(first_slot.disabled, false, "可用空位可点")
	# 切到 5 位的盒子：仍是 10 个占位，靠后的占位置灰
	page.set_selected_box(1)
	await get_tree().process_frame
	await get_tree().process_frame
	eq(row.get_child_count(), 10, "切换盒子后仍是 10 个占位")
	eq((row.get_child(5) as Button).disabled, true, "超出当前盒子位数的占位置灰")
	var after := [left.size, mid.size, right.size, row.position, row.size, open_row.position]
	eq(after, before, "**三栏尺寸与各行位置完全不变**")
	# 10 个按钮都排得下（不溢出中栏）
	ok(row.size.x <= mid.size.x + 0.5, "位子行没有溢出中栏（%.1f ≤ %.1f）" % [row.size.x, mid.size.x])
	scr.queue_free()
	await get_tree().process_frame


# ══════════════════════════════════════════════════════════════════════════════
#  ★ v0.87：Esc 菜单浮层（存档 / 返回菜单；只在 Esc 按下时出现）
# ══════════════════════════════════════════════════════════════════════════════

func _test_pause_overlay() -> void:
	print("— §3.9 Esc 菜单浮层（存档 / 返回菜单 / 只在 Esc 时出现）")
	# 存档写到临时文件：**不碰玩家的真实档**（与 flow 测试同一纪律）
	GameSession.save_path = "user://test_game_screen_save.json"
	SaveService.delete_save(GameSession.save_path)

	FlowService.reset_flow()
	GameSession.state = GameState.new_game()
	var scr = await _make_screen()
	if scr == null:
		return

	var overlay: GameMenuOverlay = scr.get_node_or_null("MenuOverlay")
	ok(overlay != null, "游戏场景里有 `MenuOverlay` 节点")
	if overlay == null:
		return
	eq(scr.get_child(scr.get_child_count() - 1), overlay, "浮层是最后一个孩子（画在 tab 与顶栏之上）")
	ok(not overlay.visible, "浮层**默认隐藏**（进游戏不会先弹出来）")
	eq(overlay.mouse_filter, Control.MOUSE_FILTER_STOP, "浮层根节点拦截鼠标（隐藏时 Control 不参与输入）")

	# Esc 的真实绑定：内置动作 `ui_cancel`（默认 = Escape）。不硬编码键码 ⇒ 玩家改键后仍然有效。
	ok(InputMap.has_action("ui_cancel"), "内置动作 `ui_cancel` 存在")
	var bound_to_escape := false
	for ev in InputMap.action_get_events("ui_cancel"):
		if ev is InputEventKey and (ev as InputEventKey).keycode == KEY_ESCAPE:
			bound_to_escape = true
	ok(bound_to_escape, "`ui_cancel` 默认绑定到 Escape（**Esc 就是它**）")

	# ① **只有 Esc 会弹出**：别的输入一律不弹
	var other := InputEventAction.new()
	other.action = "ui_accept"
	other.pressed = true
	scr._unhandled_input(other)
	ok(not overlay.is_open(), "非 Esc 输入**不会**弹出浮层")

	FlowService.transition(FlowService.NODE_GAME, false)
	eq(FlowService.current, FlowService.NODE_GAME, "前置：当前在游戏节点")

	var esc := InputEventAction.new()
	esc.action = "ui_cancel"
	esc.pressed = true
	scr._unhandled_input(esc)
	ok(overlay.is_open(), "**按下 Esc ⇒ 浮层弹出**")
	eq(overlay.status_text(), GameMenuOverlay.SAVE_HINT, "打开时状态行给出「返回菜单前请先存档」的固定提示")

	# 布局真的生效（不是"建了节点但尺寸为 0"）
	await get_tree().process_frame
	await get_tree().process_frame
	var panel: Control = overlay.get_node("Center/Panel")
	ok(panel.size.x >= GameMenuOverlay.PANEL_MIN_WIDTH and panel.size.y > 0.0,
		"面板被真正布局出来（宽 %.0f ≥ %.0f、高 %.0f）"
			% [panel.size.x, GameMenuOverlay.PANEL_MIN_WIDTH, panel.size.y])

	# ② 再按 Esc ⇒ 关闭（开关语义，不是只能开）
	scr._unhandled_input(esc)
	ok(not overlay.is_open(), "再按 Esc ⇒ 浮层关闭")

	# ③ 「存档」：真的写盘（临时路径），状态行 = 已存档
	scr._unhandled_input(esc)
	ok(overlay.is_open(), "第三次 Esc ⇒ 重新打开")
	overlay.save_button().pressed.emit()
	eq(overlay.status_text(), "已存档", "存档成功 ⇒ 状态行「已存档」")
	ok(SaveService.has_save(GameSession.save_path), "**存档文件真的写出来了**（不是只改了文案）")

	# ④ 存档失败：路径不可写 ⇒ 状态行给原因（不静默）
	GameSession.save_path = "user://no_such_dir/save.json"
	overlay.save_button().pressed.emit()
	ok(overlay.status_text().begins_with("存档失败："), "存档失败 ⇒ 状态行以「存档失败：」开头")
	eq(overlay.status_text(), "存档失败：%s" % SaveService.reason_text(SaveService.R_WRITE_FAILED),
		"失败原因 = 「存档写入失败」（UI 只翻译原因码）")
	GameSession.save_path = "user://test_game_screen_save.json"

	# ⑤ 「返回菜单」：流程真的回菜单，浮层关闭
	overlay.return_button().pressed.emit()
	eq(FlowService.current, FlowService.NODE_MENU, "**返回菜单 ⇒ 流程节点回到菜单**")
	ok(not overlay.is_open(), "返回菜单时浮层关闭")

	# ⑥ 「继续游戏」：只关闭浮层，不动流程
	scr._unhandled_input(esc)
	overlay.resume_button().pressed.emit()
	ok(not overlay.is_open(), "「继续游戏」⇒ 浮层关闭")
	eq(FlowService.current, FlowService.NODE_MENU, "「继续游戏」不改变流程节点")

	# ⑦ 没有进行中的一局（回菜单后 state 被清掉）⇒ 存档给 no_session 文案
	SaveService.delete_save(GameSession.save_path)     # 先清掉 ③ 写的那份，才能断言"没写空档"
	GameSession.clear()
	scr._unhandled_input(esc)
	overlay.save_button().pressed.emit()
	eq(overlay.status_text(), "存档失败：%s" % SaveService.reason_text(SaveService.R_NO_SESSION),
		"没有进行中的一局 ⇒ 「存档失败：还没有进行中的游戏」")
	ok(not FileAccess.file_exists(GameSession.save_path), "没有进行中的一局时**不写空档**")

	scr.queue_free()
	await get_tree().process_frame
	SaveService.delete_save(GameSession.save_path)
	GameSession.save_path = SaveService.SAVE_PATH