## 许愿机 —— Model（★ v0.30 MVC；★ v0.41 三栏重构）。
##
## **纯数据与业务，不碰任何 UI**（不知道 Button / Label 的存在）。
## 它只回答四类问题，全部通过既有系统的入口（本类不自己算数）：
##   1. 这台"许愿机"（= 设备）长什么样：名字 / 等级 / 本级两条效果 / 原石 / 升级价；
##   2. 升级：走 `DeviceService.upgrade_device()`（价格问 `upgrade_cost()`）；
##   3. 开盒（**单次 / 10 连 / 全部**）：走 `DeviceService.redeem()`，逐次累计结果；
##   4. 模块镶嵌（★ v0.41）：位子展示走 `PoolService.get_modules()`，镶嵌走
##      `DeviceService.socket()`（**本类不写池子数据**）。
##      ★ v0.44：**拆卸已删除**——模块镶上即永久锁定，本类不再有"取下"的入口。
##
## ★ v0.41：界面扩成三栏（左=盲盒/模块/产出，中=干员，右=信息/开启），
##   因此快照额外提供 `slot_items` / `slot_detail` / `operator` 等键；
##   **既有键（`device_name` / `level` / `box_options` / `open_disabled` / `result` /
##   `box_uses` / `box_expectation` …）一律保留**，避免上层与测试断链。
##
## 纪律：不读档、不写档、不改 `GameState` / `ItemService` 的写入（`11-flow.md` §2）。
class_name WishMachineModel
extends RefCounted

var state: GameState = null

## 开盒 / 镶嵌 / 升级共用的结果行（一次操作覆盖上一次）。
var open_result: String = ""

## ★ v0.70：**开盒结果的结构化副本**（浮层按它渲染）。每次 `open()` 重置。
## ★ v0.88：每件物品补上**仓库陈列需要的字段**——
## `{item_id, name, quality(品质名，兼容旧键), quality_no, count, mailed, size, value, icon,
##   category, category_name}`。同一物品出现多次会合并计数。
var open_items: Array[Dictionary] = []
## 浮层顶部的一句话（"3 连开出 2 件、void 1 次"）
var open_note: String = ""
## 浮层底部的一句话（★ v0.88：只写"哪些进了邮件"；合计价值由金币数字递增展示）
var open_foot: String = ""
## ★ v0.88：本次开盒的**合计价值（金币）**——金币数字从 0 递增到它。
var open_total_value: int = 0
## ★ v0.88：本次开盒摘要 `{opened, got, voids, mailed, box_quality}`（浮层左栏"本次开盒"段）。
var open_summary: Dictionary = {}
## ★ v0.89：**一件一块**的战利品清单（三角洲式容器陈列用）——同种物品出现两次就是两块。
## 元素：`{item_id, name, quality_no, quality_name, size, value, icon, mailed, category, category_name}`。
var open_blocks: Array[Dictionary] = []

## ★ v0.51：**浮层表格的排序**。0 = 池内顺序，1 = 概率降序，2 = 价值降序，3 = 售价降序。
## 存在 Model 而不是 View：它是**表格数据的口径**（同一份数据的不同呈现顺序），
## 放 View 会让"渲染"承担业务排序；放这里也能被测试直接断言。
const SORT_MODES: Array[String] = ["池内顺序", "概率 ↓", "价值 ↓"]
var pool_sort_mode: int = 0


## 设排序（越界 ⇒ 回落到池内顺序）。**不改任何池子数据**，只是下一次 snapshot 的顺序变了。
func set_pool_sort(mode: int) -> void:
	pool_sort_mode = clampi(mode, 0, SORT_MODES.size() - 1)


## 绑定这一局。View 用 `snapshot()` 拉取展示数据。
func bind(s: GameState) -> void:
	state = s


## 只读快照：**View 唯一的数据来源**（Model 算好，View 只渲染）。
##
## `box_index` 是 **View 的选中项下标**（-1 = 未选）；★ v0.78：位子/模块不再有"选中项"。
##
## ★ **未选即取第 0 项**（`_norm_box` / `_norm_slot`）：首次 `render` 时下拉还是空的，
##   View 报的是 -1；若照 -1 算，位子与模块列表都会是空表，而**程序设置 `selected`
##   不会发 `item_selected`** ⇒ 页面永远停在"空"上（实测踩过）。归一化后首帧就自洽。
func snapshot(box_index: int = -1) -> Dictionary:
	var dev: Device = null if state == null else DeviceService.primary_device(state)
	var boxes := _boxes()
	box_index = _norm_box(box_index, boxes)

	if dev == null:
		return {
			"device_name": "还没有许愿机",
			"description": "开局应当发一台；若这里是空的，说明这一局没有建档",
			"level": "", "effect": "", "gem": "原石 0",
			"upgrade_text": "升级", "upgrade_disabled": true,
			"box_options": [] as Array[String],
			"open_disabled": true, "open_all_disabled": true,
			"open_one_disabled": true, "open_ten_disabled": true,
			"open_one_text": "开启一次", "open_ten_text": "开启 10 次", "open_all_text": "开启全部",
			"open_cost": -1, "open_cost_text": "—", "open_cost_total_text": "—",
			"cost_text": "—", "open_hint": "还没有许愿机",
			"open_remaining": 0, "open_ten_times": 10,
			"box_hint": "仓库里还没有盲盒 · 去「市场」买一个，或等「公司」产出",
			"has_last_result": has_last_result(),
			"result": open_result,
		"open_items": open_items,
		"open_note": open_note,
		"open_foot": open_foot,
		"open_total_value": open_total_value,
		"open_summary": open_summary,
		"open_blocks": open_blocks,
			"box_uses": "剩余开盒次数 —", "box_expectation": "期望 —",
		"uses_text": "—", "gross_text": "—", "net_text": "—",
			"expectation_gold_per_open": 0.0, "expectation_module_cost": 0,
			"expectation_net": 0.0,
			"box_items": [] as Array[Dictionary],
		"slot_items": [] as Array[Dictionary], "slot_detail": "—",
					"pool_table_rows": [] as Array,
			"pool_table_note": "", "pool_table_totals": "", "pool_table_sort_mode": 0,
			"operator": _operator_block(),
		}

	var def: DeviceDef = DeviceCatalog.get_device(dev.device_id)
	var name := String(dev.device_id)
	var desc := ""
	if def != null:
		name = def.display_name
		desc = def.description

	var max_lv: int = def.max_level() if def != null else dev.level
	var level_text := "等级 Lv.%d / Lv.%d" % [dev.level, max_lv]

	var effect := ""
	if def != null:
		var spec: DeviceLevelSpec = def.spec_for_level(dev.level)
		effect = "可开盲盒品质 ≤ %d" % (spec.unlock_quality_max if spec != null else 0)
		# 满折扣时不必再写"成本 100%"——实际价格已经写在开盒按钮上了
		var cost_bp := spec.open_cost_bp if spec != null else 10000
		if cost_bp < 10000:
			effect += " · 开盒成本 %d%%" % int(round(cost_bp / 100.0))

	var cost: int = DeviceService.upgrade_cost(state, dev.device_id)
	var upgrade_text := "升级"
	var upgrade_disabled := true
	if dev.level >= max_lv:
		upgrade_text = "已满级"
	elif cost < 0:
		upgrade_text = "升级"
	else:
		upgrade_text = "升级（%d 原石）" % cost
		upgrade_disabled = cost > ItemService.currency_balance(ItemConstants.CURRENCY_GEM)

	var gem := "原石 %d" % ItemService.currency_balance(ItemConstants.CURRENCY_GEM)

	var opts: Array[String] = []
	for b in boxes:
		# ★ v0.61：套系删除后没有"套系名"可显示 ⇒ 用**品质 + 剩余寿命**（比 id 可读）
		opts.append("品质 %d · 剩余 %d 次" % [b.quality, b.uses_remaining])

	var stats := _box_stats(box_index, boxes)
	var slots := _slots_block(box_index, boxes)
	var open := _open_block(box_index, boxes, dev)
	var box_items := _box_items(boxes, box_index)

	var table := _pool_table_block(box_index, boxes)

	return {
		"device_name": name, "description": desc,
		"level": level_text, "effect": effect, "gem": gem,
		"upgrade_text": upgrade_text, "upgrade_disabled": upgrade_disabled,
		"box_options": opts,
		# 兼容旧键：任一开盒入口被挡 ⇒ 旧键也置灰（测试 / 外部仍可读）
		"open_disabled": bool(open["open_one_disabled"]),
		"open_all_disabled": bool(open["open_all_disabled"]),
		"open_one_disabled": open["open_one_disabled"],
		"open_ten_disabled": open["open_ten_disabled"],
		"open_one_text": open["open_one_text"],
		"open_ten_text": open["open_ten_text"],
		"open_all_text": open["open_all_text"],
		"open_cost": open["open_cost"],
		"open_cost_text": open["open_cost_text"],
		"open_cost_total_text": open["open_cost_total_text"],
		"cost_text": open["cost_text"],
		"open_hint": open["open_hint"],
		"open_remaining": open["open_remaining"],
		"open_ten_times": open["open_ten_times"],
		"open_max": open["open_max"],
		"box_hint": "",
		"has_last_result": has_last_result(),
		"result": open_result,
		"open_items": open_items,
		"open_note": open_note,
		"open_foot": open_foot,
		"open_total_value": open_total_value,
		"open_summary": open_summary,
		"open_blocks": open_blocks,
		"box_uses": stats["uses"], "box_expectation": stats["expectation"],
		# ★ v0.81：右栏数字卡（只吃"值"；说明文字在卡片 caption 里）
		"uses_text": "%d 次" % int(stats.get("uses_value", 0)),
		"gross_text": "≈ %.1f 金币" % float(stats.get("expectation_gold_per_open", 0.0)),
		"net_text": "≈ %d 金币" % int(round(float(stats.get("expectation_net", 0.0)))),
		"expectation_gold_per_open": stats.get("expectation_gold_per_open", 0.0),
		"expectation_module_cost": stats.get("expectation_module_cost", 0),
		"expectation_net": stats.get("expectation_net", 0.0),
		"box_items": box_items,
		"slot_items": slots["items"], "slot_detail": slots["detail"],
		"pool_table_rows": table["rows"],
		"pool_table_note": table["note"],
		"pool_table_totals": table["totals"],
		"pool_table_sort_mode": table.get("sort_mode", 0),
		"operator": _operator_block(),
	}


# ══════════════════════════════════════════════════════════════════════════════
#  左栏 · 盲盒 / 模块 / 产出
# ══════════════════════════════════════════════════════════════════════════════

## 仓库里可用的盒子（邮件里的不可配置 / 不可开，v0.26）。
## ★ v0.78：外部（控制器）要拿"当前盒子清单"传给 `socketable_modules()`。
func boxes() -> Array:
	return _boxes()


func _boxes() -> Array:
	return [] if state == null else state.boxes_in(ItemConstants.LOC_WAREHOUSE)


func _selected_box(box_index: int, boxes: Array) -> Box:
	if box_index < 0 or box_index >= boxes.size():
		return null
	return boxes[box_index]


## 盲盒下标归一化：**未选（-1）/ 越界 ⇒ 取第 0 项**（空清单 ⇒ -1）。
func _norm_box(box_index: int, boxes: Array) -> int:
	if boxes.is_empty():
		return -1
	if box_index < 0 or box_index >= boxes.size():
		return 0
	return box_index


## 位子下标归一化：**未选（-1）/ 越界 ⇒ 取第 0 位**（该盒没有位子 ⇒ -1）。
func _norm_slot(slot_index: int, box: Box) -> int:
	if box == null or box.modules.is_empty():
		return -1
	if slot_index < 0 or slot_index >= box.modules.size():
		return 0
	return slot_index


## ★ v0.90：开盒入口的**可开性与价格**（按钮文案 / 置灰 / 原因都从这里来）。
##
## 规则来源全部是 04 / 01 的入口（本类不自己判门槛）：
## `DeviceService.open_cost()` 返回 -1 = 等级不够 / 无设备；`can_open` 的判定在 04。
func _open_block(box_index: int, boxes: Array, dev: Device) -> Dictionary:
	var out := {
		"open_cost": -1, "open_cost_text": "—", "open_cost_total_text": "—",
		"cost_text": "—",
		"open_one_text": "开启一次", "open_ten_text": "开启 10 次", "open_all_text": "开启全部",
		"open_one_disabled": true, "open_ten_disabled": true, "open_all_disabled": true,
		"open_hint": "仓库里还没有盲盒：去「市场」买一个，或等「公司」产出",
		"open_remaining": 0, "open_ten_times": 10, "open_max": 0,
	}
	var b := _selected_box(box_index, boxes)
	if b == null:
		return out
	var remaining := maxi(b.uses_remaining, 0)
	out["open_remaining"] = remaining
	var cost := DeviceService.open_cost(state, b)
	var gem := ItemService.currency_balance(ItemConstants.CURRENCY_GEM)
	var cap := _device_quality_cap(dev)
	var blocked := ""
	if cost < 0:
		blocked = "许愿机等级不足：这盒品质 %d，当前只能开品质 ≤ %d（先升级）" % [b.quality, cap]
	elif remaining <= 0:
		blocked = "这个盒子没有剩余次数了"
	var affordable := 0
	if cost >= 0:
		affordable = remaining if cost == 0 else (gem / cost)
	if cost >= 0 and remaining > 0 and affordable <= 0:
		blocked = "原石不足：开一次要 %d，当前只有 %d" % [cost, gem]
	var max_open := mini(remaining, affordable)
	out["open_max"] = max_open
	out["open_cost"] = maxi(cost, 0)
	out["open_cost_text"] = ("%d 原石 / 次" % cost) if cost >= 0 else "—"
	out["open_cost_total_text"] = (
		"剩余 %d 次共 %d 原石" % [remaining, cost * remaining]
		if cost >= 0 and remaining > 0 else "—"
	)
	out["cost_text"] = (
		"%d / 次 · 共 %d" % [cost, cost * remaining]
		if cost >= 0 and remaining > 0 else "—"
	)
	out["open_one_text"] = ("开启一次（%d 原石）" % cost) if cost >= 0 else "开启一次"
	var ten := mini(10, max_open)
	out["open_ten_times"] = maxi(ten, 1)
	out["open_ten_text"] = (
		"开启 %d 次（%d 原石）" % [ten, ten * cost]
		if ten > 0 and cost >= 0 else "开启 10 次"
	)
	if remaining > 0 and cost >= 0:
		if max_open >= remaining:
			out["open_all_text"] = "开启全部（%d 次 · %d 原石）" % [remaining, remaining * cost]
		else:
			out["open_all_text"] = "开启全部（原石只够 %d 次 · %d 原石）" % [max_open, max_open * cost]
	else:
		out["open_all_text"] = "开启全部"
	out["open_one_disabled"] = blocked != "" or max_open <= 0
	out["open_ten_disabled"] = blocked != "" or max_open <= 0
	out["open_all_disabled"] = blocked != "" or remaining <= 0
	out["open_hint"] = blocked
	return out


## 当前设备等级能开的最高盲盒品质（无设备 / 无定义 ⇒ 0）。
func _device_quality_cap(dev: Device) -> int:
	if dev == null:
		return 0
	var def := DeviceCatalog.get_device(dev.device_id)
	if def == null:
		return 0
	var spec: DeviceLevelSpec = def.spec_for_level(dev.level)
	return spec.unlock_quality_max if spec != null else 0


## ★ v0.90：有没有可回看的上一次开盒。
func has_last_result() -> bool:
	return not open_blocks.is_empty() or open_note != ""


## ★ v0.48：池内物品下标归一化——**未选 / 越界 ⇒ 取第 0 项**（与 `_norm_box` / `_norm_slot` 同一惯例）。
## 空池子 ⇒ -1。
func _box_stats(box_index: int, boxes: Array) -> Dictionary:
	var empty := {"uses": "剩余开盒次数 —", "expectation": "期望 —", "uses_value": 0}
	var b := _selected_box(box_index, boxes)
	if b == null:
		return empty

	var ps := PoolService.get_pool_state(state, b.box_id)
	var ev := EvalService.evaluate_pool(ps)
	var per_open := EvalService.m_bar_gold(ev)
	var module_cost := EvalService.module_gold_cost(b)
	var remaining := maxi(b.uses_remaining, 0)
	var net := per_open * float(remaining) - float(module_cost)

	var text := "单次毛期望 ≈ %.1f 金币" % per_open
	if remaining <= 0:
		text += "\n净期望 —（这个盒子已经没有开盒次数）"
	else:
		text += "\n净期望 ≈ %.0f 金币（剩余 %d 次全开完，已扣模块 %d 金币）" % [
			net, remaining, module_cost,
		]
	return {
		"uses": "剩余开盒次数 %d" % b.uses_remaining,
		"uses_value": b.uses_remaining,
		"expectation": text,
		# 结构化数值（测试 / 将来别处复用；不要让下游再解析字符串）
		"expectation_gold_per_open": per_open,
		"expectation_module_cost": module_cost,
		"expectation_net": net,
	}


## 该盒的**定长位子**：★ v0.78（用户裁决）**逐位暴露**——每位一个按钮。
##
## 返回 `items: [{index, label, occupied, module_id}]`（`label` 直接可当按钮文字）。
func _slots_block(box_index: int, boxes: Array) -> Dictionary:
	var b := _selected_box(box_index, boxes)
	if b == null:
		return {"items": [] as Array[Dictionary], "detail": "先选一个盲盒"}
	var items: Array[Dictionary] = []
	for i in b.modules.size():
		var m: Module = b.modules[i]
		items.append({
			"index": i,
			"occupied": m != null,
			"module_id": String(m.module_id) if m != null else "",
			# ★ v0.80：空位标签**短**（"位 N：空"）——5 位时也要排得下；
			#   "点了能镶"的提示放在上面的 `slot_detail` 一行里。
			"label": ("位 %d：%s" % [i + 1, _module_name(m.module_id)]) if m != null else ("位 %d：空" % (i + 1)),
		})
	var detail := "可用 %d 位 · 已占 %d · 点＋选模块（镶嵌会扣该盒 1 次寿命）" % [b.modules.size(), b.occupied_count()]
	return {"items": items, "detail": detail}



# ══════════════════════════════════════════════════════════════════════════════
#  左栏 · 池子（★ v0.45：成员与三态 = 池子上的可编辑字段，不走模块）
# ══════════════════════════════════════════════════════════════════════════════

func _pool_table_block(box_index: int, boxes: Array) -> Dictionary:
	var b := _selected_box(box_index, boxes)
	if b == null or b.item_pool == null:
		return {"rows": [] as Array, "note": "先选一个盲盒", "totals": ""}
	var ps := PoolService.get_pool_state(state, b.box_id)
	if ps == null:
		return {"rows": [] as Array, "note": "池子不可用", "totals": ""}

	var ev := EvalService.evaluate_pool(ps)
	var prob_of: Dictionary = {}
	if ev != null:
		for i in ev.item_ids.size():
			prob_of[ev.item_ids[i]] = float(ev.probs[i])

	# ★ v0.66（用户裁决）：**隐藏项也出行**，只是**这一行不显示任何信息**（名称/权重/概率/价值全部打码）。
	#   统计口径仍按**全池**算（隐藏项权重照旧参与，零和不变）。
	# ★ v0.90：行里补上**品质 / 尺寸 / 状态**，给玩家看的表格用（不再展示内部 bp）。
	var rows: Array = []
	var hidden := 0
	for d in b.item_pool.base_items:
		if d == null:
			continue
		var st := b.item_pool.state_of(d.item_id)
		var p := float(prob_of.get(d.item_id, 0.0))
		if st == ItemPool.ItemState.HIDDEN:
			hidden += 1
			rows.append({
				"name": "？？？",
				"quality_no": 0,
				"quality_name": "",
				"size": Vector2i.ONE,
				"state": "隐藏",
				"weight_bp": 0,
				"prob": 0.0,
				"value": 0,
				"masked": true,
			})
			continue
		rows.append({
			"name": d.display_name if d.display_name != "" else String(d.item_id),
			"quality_no": d.quality,
			"quality_name": ItemConstants.quality_name(d.quality),
			"size": d.size,
			"state": "" if st == ItemPool.ItemState.SHOWN else "禁用",
			"weight_bp": ps.weight_of(d.item_id),
			"prob": p,
			"value": d.value,
			"masked": false,
		})

	# ★ v0.51：排序。**只在"呈现顺序"上动**——`rows` 是副本，池子数据与分布一概不变。
	#   同值时的并列按池内顺序（下标）稳定，避免每次刷新顺序抖动。
	if pool_sort_mode > 0:
		var key := "prob" if pool_sort_mode == 1 else "value"
		var order: Dictionary = {}      # name -> 池内下标（稳定并列用）
		for i in rows.size():
			order[rows[i]["name"]] = i
		rows.sort_custom(func(a, b) -> bool:
			# ★ v0.66：打码行（隐藏）没有可比值 ⇒ 一律沉底，避免混进排名里泄露"它大概值多少"
			var ma := bool(a.get("masked", false))
			var mb := bool(b.get("masked", false))
			if ma != mb:
				return mb
			var va := float(a[key])
			var vb := float(b[key])
			if va != vb:
				return va > vb
			return int(order[a["name"]]) < int(order[b["name"]])
		)

	var note := "共 %d 件 · 排序：%s" % [rows.size(), SORT_MODES[pool_sort_mode]]
	if hidden > 0:
		note += " · 其中 %d 件隐藏（不展示信息，但仍可能抽到）" % hidden
	var totals := "空手概率 %.2f%%　｜　单次期望 ≈ %.1f 金币" % [
		float(ps.void_mass_bp) / 100.0, EvalService.m_bar_gold(ev),
	]
	return {"rows": rows, "note": note, "totals": totals, "sort_mode": pool_sort_mode}


func _state_name(st: int) -> String:
	match st:
		ItemPool.ItemState.HIDDEN:
			return "隐藏"
		ItemPool.ItemState.DISABLED:
			return "禁用"
		_:
			return ""


## ★ v0.48：**揭示**选中的池内物品（隐藏 → 显示）。
## 用户裁决的三态是一条**单向链**：添加→显示、隐藏→(揭示)→显示、显示→(禁用)→禁用；
## 没有"显示 → 隐藏"，也没有"禁用 → 显示"（终局）。所以 UI 是**两个按钮**，不是一个循环。
func _targets_in_pool(mdef: ModuleDef, pool_ids: Array) -> bool:
	if mdef.targets.is_empty():
		return false
	for t in mdef.targets:
		if not pool_ids.has(t):
			return false
	return true


# ══════════════════════════════════════════════════════════════════════════════
#  中栏 · 干员
# ══════════════════════════════════════════════════════════════════════════════

## 干员块（读 15；本类只展示，不改它的规则）。
func _operator_block() -> Dictionary:
	var route := OperatorService.current_route()
	var bans := OperatorService.active_bans()
	var names: PackedStringArray = PackedStringArray()
	for id in bans:
		var d := ItemCatalog.get_def(id)
		names.append(d.display_name if d != null else String(id))
	var effect_text := ""
	if not OperatorService.active:
		effect_text = "未出战：不排除任何物品（排除会把该物品约 40% 的权重变成「空手」）。"
	elif names.size() > 0:
		effect_text = "出战：排除「%s」；它不再产出，约 40%% 权重蒸发为「空手」，60%% 摊给其余物品。" \
			% "、".join(names)
	else:
		effect_text = "出战：当前路线没有排除目标。"
	return {
		"name": "干员",
		"level": "Lv.%d / Lv.%d" % [OperatorService.level, OperatorService.MAX_LEVEL],
		"route": String(route.get("name", "未选择")),
		"bans": "排除：%s" % "、".join(names) if names.size() > 0 else "排除：无",
		"effect_text": effect_text,
		"active": OperatorService.active,
		"toggle_text": "撤回（取消排除）" if OperatorService.active else "出战（提供排除）",
	}


## 出战 / 撤回（无代价，即时生效；`OperatorService` 会负责丢池子缓存）。
func toggle_operator() -> void:
	OperatorService.toggle_active()
	open_result = "干员已出战" if OperatorService.active else "干员已撤回（未出战）"


# ══════════════════════════════════════════════════════════════════════════════
#  行为入口
# ══════════════════════════════════════════════════════════════════════════════

## 升级：走 04；结果写进 `open_result`（与开盒共用一条结果行）。
func upgrade() -> void:
	var dev: Device = null if state == null else DeviceService.primary_device(state)
	if dev == null:
		open_result = "升级失败：没有许愿机"
		return
	var r := DeviceService.upgrade_device(state, dev.device_id)
	if r["ok"]:
		open_result = "升级成功：Lv.%d" % DeviceService.primary_device(state).level
	else:
		open_result = "升级失败：%s" % ReasonText.of(r.get("reason", &""))


## 开盒：`times` 连开（同一选中盒子）。`box_index` 是 View 的选中项下标。
## **`times <= 0` = 把该盒剩余次数全部开完**（右栏「开启全部」）。
func open(times: int, box_index: int) -> void:
	if state == null:
		open_result = "尚未开局"
		return
	var boxes := _boxes()
	box_index = _norm_box(box_index, boxes)
	var box := _selected_box(box_index, boxes)
	if box == null:
		open_result = "请先选择要开的盲盒"
		return

	# ★ v0.90：**先按"次数 × 价格"预检**，再决定开几次——
	#   · 剩余次数不足 ⇒ 夹到剩余次数（"开启 10 次"不会中途撞上"盒子没了"）；
	#   · 原石不足 ⇒ 夹到买得起的次数；一次都买不起 ⇒ 直接给人话原因。
	var remaining := maxi(box.uses_remaining, 0)
	if remaining <= 0:
		open_result = "这个盒子已经没有开盒次数了"
		return
	var cost := DeviceService.open_cost(state, box)
	if cost < 0:
		open_result = "开盒失败：%s" % ReasonText.of(DeviceService.R_DEVICE_LEVEL_LOW)
		return
	var gem := ItemService.currency_balance(ItemConstants.CURRENCY_GEM)
	var affordable := remaining if cost == 0 else (gem / cost)
	var wanted := remaining if times <= 0 else mini(times, remaining)
	wanted = mini(wanted, affordable)
	if wanted <= 0:
		open_result = "开盒失败：原石不足（开一次要 %d，当前只有 %d）" % [cost, gem]
		return

	# ★ v0.90：预检都过了才清空上一轮结果 ⇒ **失败不会把"上次开盒"抹掉**。
	open_items.clear()
	open_note = ""
	open_foot = ""
	open_total_value = 0
	open_summary = {}
	open_blocks.clear()

	var hit: Array[String] = []
	var voids := 0
	var mailed := 0
	var opened := 0
	var failure: StringName = &""
	var agg: Dictionary = {}          # item_id -> 浮层用的物品块（★ v0.88 带尺寸 / 图像 / 单价）
	var total_value := 0
	for _i in wanted:
		var r := DeviceService.redeem(state, box)
		if not r.ok:
			# 预检之后仍失败（极端情况）：**不丢弃已开出的部分**，统一在下面收尾。
			failure = r.error
			break
		opened += 1
		if r.is_void:
			voids += 1
		else:
			var d := ItemCatalog.get_def(r.item_id)
			var iname := "%s（%s）" % [
				d.display_name if d != null else String(r.item_id),
				ItemConstants.quality_name(d.quality if d != null else 1),
			]
			# ★ v0.38：**落位可感知**——仓库放不下 ⇒ 进邮件。文案要说得出来（P5：产出永不丢失，
			#   但玩家得知道它去哪了，否则"东西凭空消失"的错觉比真丢还糟）。
			if r.mailed:
				mailed += 1
				hit.append("%s → 邮件" % iname)
			else:
				hit.append(iname)
			# ★ v0.70：结构化聚合（浮层用）；★ v0.88 补仓库陈列需要的字段
			var key := String(r.item_id)
			if not agg.has(key):
				var cat := ItemCatalog.get_category(d.category) if d != null else null
				agg[key] = {
					"item_id": key,
					"name": d.display_name if d != null else String(r.item_id),
					# 兼容旧键：`quality` = 品质名（字符串）；结构化数值在 `quality_no`
					"quality": ItemConstants.quality_name(d.quality if d != null else 1),
					"quality_no": d.quality if d != null else 1,
					"count": 0,
					"mailed": bool(r.mailed),
					# 仓库式陈列：块的形状 = 尺寸；图像优先用贴图（当前内容为空 ⇒ 走代码画的徽记）
					"size": d.size if d != null else Vector2i.ONE,
					"value": d.value if d != null else 0,
					"icon": d.icon if d != null else null,
					"category": String(d.category) if d != null else "",
					"category_name": cat.display_name if cat != null else "",
				}
			agg[key]["count"] = int(agg[key]["count"]) + 1
			# ★ v0.89：**一件一块**（三角洲式容器里同种物品也是两件分开摆）
			open_blocks.append({
				"item_id": key,
				"name": d.display_name if d != null else String(r.item_id),
				"quality_no": d.quality if d != null else 1,
				"quality_name": ItemConstants.quality_name(d.quality if d != null else 1),
				"size": d.size if d != null else Vector2i.ONE,
				"value": d.value if d != null else 0,
				"icon": d.icon if d != null else null,
				"mailed": bool(r.mailed),
				"category": String(d.category) if d != null else "",
			})
			total_value += int(d.value) if d != null else 0

	if failure != &"":
		open_result = "开盒中断：已开 %d 次，原因：%s" % [opened, ReasonText.of(failure)]
	else:
		# ★ v0.70：**页面只留一句话**（细节全在浮层）——否则"生成物品"等于又回到了版面上
		open_result = "开盒完成：共 %d 次%s%s" % [
			opened,
			"" if voids == 0 else "（空手 %d 次）" % voids,
			"" if mailed == 0 else "，%d 件存入邮件" % mailed,
		]
	if opened == 0:
		# 一次都没开成：不要弹一个空的结果浮层
		open_note = ""
		open_foot = ""
		open_total_value = 0
		open_summary = {}
		return
	# ★ v0.70：浮层数据（按"件数 ↓、名称"排序，读起来稳）
	open_items.clear()
	for k in agg.keys():
		open_items.append(agg[k])
	open_items.sort_custom(func(a, b) -> bool:
		if int(a["count"]) != int(b["count"]):
			return int(a["count"]) > int(b["count"])
		return String(a["name"]) < String(b["name"]))
	open_note = "共开 %d 次 · 得到 %d 件 · 空手 %d 次" % [opened, hit.size(), voids]
	# ★ v0.88：合计价值单独给出（浮层用它把金币数字从 0 递增到总值）；
	#   `open_foot` 只留"哪些进了邮件"，不再重复写一遍总数。
	open_total_value = total_value
	open_foot = "" if mailed == 0 else "其中 %d 件因仓库放不下，已存入邮件" % mailed
	open_summary = {
		"opened": opened,
		"got": hit.size(),
		"voids": voids,
		"mailed": mailed,
		# ★ v0.89：容器标题用（"开盒所得 · 品质 N 盲盒"）
		"box_quality": box.quality,
	}


## ★ v0.78：**点空位 → 选模块**——直接按 (位子, 模块 id) 镶嵌（不再有"选中项"中间态）。
func socket_module_into(box_index: int, slot: int, module_id: StringName) -> void:
	var boxes := _boxes()
	box_index = _norm_box(box_index, boxes)
	var b := _selected_box(box_index, boxes)
	if b == null:
		open_result = "镶嵌失败：请先选择盲盒"
		return
	var r := DeviceService.socket(state, b.box_id, module_id, slot)
	if r["ok"]:
		if bool(r.get("destroyed", false)):
			open_result = "镶嵌成功，但该盒寿命归零 ⇒ 盒子已被摧毁"
		else:
			open_result = "镶嵌成功：%s → 位 %d" % [_module_name(module_id), slot + 1]
	else:
		open_result = "镶嵌失败：%s" % ReasonText.of(r.get("reason", &""))


## 镶嵌：把第 `module_index` 个候选模块装进第 `slot_index` 位。
## 走 `DeviceService.socket()`（校验 + 计价 + 转发）；**本类不写 `Box.modules`**。
func socket_module(box_index: int, slot_index: int, module_index: int) -> void:
	var boxes := _boxes()
	box_index = _norm_box(box_index, boxes)
	var box := _selected_box(box_index, boxes)
	if box == null:
		open_result = "镶嵌失败：请先选择盲盒"
		return
	slot_index = _norm_slot(slot_index, box)
	var mids := _socketable_ids(box)
	if module_index < 0 or module_index >= mids.size():
		open_result = "镶嵌失败：请先选择模块"
		return
	var r := DeviceService.socket(state, box.box_id, mids[module_index], slot_index)
	if r["ok"]:
		if bool(r.get("destroyed", false)):
			open_result = "镶嵌成功，但该盒寿命归零 ⇒ 盒子已被摧毁"
		else:
			open_result = "镶嵌成功：%s → 位 %d" % [_module_name(mids[module_index]), slot_index + 1]
	else:
		open_result = "镶嵌失败：%s" % ReasonText.of(r.get("reason", &""))


## ── 墓碑：`unsocket_module()` 已于 **v0.44 删除**（用户裁决）─────────────────────────
##
## 许愿机页原有一个「拆卸」按钮（把位子置空、零返还）。**拆卸与替换一起取消**后，
## 这个入口没有任何可用语义了：**模块一旦镶上就永久锁定，直到盒子被摧毁**。
## 不要把它加回来——理由与 `PoolService.unsocket()` 的墓碑一致（防"能取下来"的后门）。


## 可镶嵌模块（**仓库里真有货** + 目标在池内）——★ v0.78：模块是实物，没有库存的不可选。
func socketable_modules(box_index: int, boxes: Array) -> Array[Dictionary]:
	var b := _selected_box(box_index, boxes)
	var out: Array[Dictionary] = []
	if b == null or b.item_pool == null:
		return out
	var pool_ids := b.item_pool.item_ids()
	for mid in GachaCatalog.all_module_ids():
		var mdef := GachaCatalog.get_module(mid)
		if mdef == null:
			continue
		if not _targets_in_pool(mdef, pool_ids):
			continue
		var owned := 0
		for inst in ItemService.instances:
			if inst.item_id == mid and WarehouseService.is_warehouse(inst.instance_id):
				owned += 1
		if owned <= 0:
			continue                       # 没有实物 ⇒ 镶不了，不列出来误导玩家
		out.append({
			"module_id": String(mid),
			"name": mdef.display_name if String(mdef.display_name) != "" else String(mid),
			"quality": mdef.quality,
			"cost": mdef.gold_cost,
			"owned": owned,
			# ★ v0.90：把"这一下会发生什么"写全——效果 / 扣 1 次寿命 / 永久锁定 / 毁盒警告
			"effect": _module_effect_text(mdef),
			"use_cost": 1,
			"destroy_warning": b.uses_remaining == 1,
		})
	return out


## 模块效果的一句话说明（给玩家看的；不改变任何规则）。
func _module_effect_text(mdef: ModuleDef) -> String:
	var names := PackedStringArray()
	for t in mdef.targets:
		var d := ItemCatalog.get_def(t)
		names.append(d.display_name if d != null else String(t))
	var target := "、".join(names)
	match mdef.op_type:
		ModuleDef.OpType.BAN:
			return "排除「%s」：它不再产出；约 40%% 权重蒸发为「空手」，60%% 摊给其余物品。" % target
		ModuleDef.OpType.BOOST:
			return "提升「%s」×%.1f：它更容易出，其余物品按比例缩水。" % [target, mdef.magnitude]
		_:
			return "回收（未开放）"


## 可镶嵌模块的 id 列表（旧"下拉"路径保留给 `socket_module()`，v0.78 起 UI 走 `socketable_modules()`）。
func _socketable_ids(b: Box) -> Array[StringName]:
	var out: Array[StringName] = []
	if b == null or b.item_pool == null:
		return out
	var pool_ids := b.item_pool.item_ids()
	for mid in GachaCatalog.all_module_ids():
		var mdef := GachaCatalog.get_module(mid)
		if mdef == null:
			continue
		if _targets_in_pool(mdef, pool_ids):
			out.append(mid)
	return out


func _module_name(mid: StringName) -> String:
	var mdef := GachaCatalog.get_module(mid)
	if mdef == null:
		return String(mid)
	return mdef.display_name if mdef.display_name != "" else String(mid)

## ★ v0.79：**盲盒选择浮层**的数据：仓库里的每个盒子。
## ★ v0.90：补上**品质名 / 开盒价 / 池子件数 / 能不能开**——浮层里就能看出
##   "这盒值不值得选、为什么开不了"，而不是选中之后回主界面才发现点不动。
func _box_items(boxes: Array, box_index: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var cap := _device_quality_cap(DeviceService.primary_device(state))
	for i in boxes.size():
		var b: Box = boxes[i]
		if b == null:
			continue
		var qname := ItemConstants.quality_name(b.quality)
		var pool_count := 0 if b.item_pool == null else b.item_pool.item_ids().size()
		var cost := DeviceService.open_cost(state, b)
		var remaining := maxi(b.uses_remaining, 0)
		var can := cost >= 0 and remaining > 0
		var blocked := ""
		if cost < 0:
			blocked = "等级不足（当前可开 ≤ %d）" % cap
		elif remaining <= 0:
			blocked = "没有剩余次数"
		var sub := ""
		if cost >= 0:
			sub = "开盒 %d 原石 · 池子 %d 件" % [cost, pool_count]
			if not can:
				sub += " · " + blocked
		else:
			sub = "池子 %d 件 · %s" % [pool_count, blocked]
		out.append({
			"index": i,
			"box_id": b.box_id,
			"quality": b.quality,
			"quality_name": qname,
			"uses": b.uses_remaining,
			"current": i == box_index,
			"cost": cost,
			"can_open": can,
			"blocked": blocked,
			"pool_count": pool_count,
			"label": "品质 %d（%s）· 剩余 %d 次" % [b.quality, qname, b.uses_remaining],
			"sub": sub,
		})
	return out