## 仓库系统（★ v0.34 新增，第 12 个系统，`docs/systems/12-warehouse.md`）。
##
## **职责：管理用户的持有物（物品 + 盲盒）——放在哪、放得下吗、怎么取。**
## 数据只有两个来源（用户裁决）：
##   1. **初始化内容**：`initialize(state)` —— 新游戏开局发的内容（★ v0.67：**当前为空**，
##      开局不再送盲盒；将来"开局物品"也加在这里）；
##   2. **存档**：`hydrate(state, data)` —— 从 10 的存档把"仓库/邮件里有什么"注入回来
##      （**文件读写仍归 10**，本系统只收"持有的内容"，不碰 save.json 封装）。
##
## ★ **与 02 的边界（本次重构的契约，见 12-warehouse.md §2）**：
##   · 仓库系统（12）**接管**：位置（warehouse / mail）、容量账、领取（claim）；
##   · 02 物品系统**收缩**为：物品定义（`ItemDef`）、实例身份（`ItemInstance`）、发放/销毁；
##   · **迁移是分步的**：本文件先落"数据源"这一半（初始化 + 存档注入），
##     "把 `ItemService` 的 location / capacity / mail / claim 迁到 12"在下一批做
##     （涉及几十条测试与多个系统，必须等 runner 恢复后分步迁移，见 §7 迁移计划）。
##
## 本系统**不定义物品长什么样**（那是 02），**不写 save.json**（那是 10），
## **不画面板**（那是 08 / 11 的页面）。它只回答"这一局的持有物在哪、能不能放下"。
extends Node

## ★ 数据源一：新游戏初始化内容。开局发的初始盲盒（内容归 10 / 内容配置）。

## ★ v0.35（W1-a）：**盲盒的仓库占位账**归本系统（从 `ItemService.box_warehouse_used` 迁来）。
##
## 盲盒与物品记进**同一份容量账**（v0.26 口径），但**判定点逐步收敛到本系统**：
##  · 本系统持有"盲盒占位"（`box_used`）；
##  · 物品占位与容量仍暂在 02（`ItemService.warehouse_used` / `warehouse_capacity`），
##   本系统**只读**它们来做盲盒判定（W1 后续刀再把它们整体迁过来）。
var box_used: int = 0

## ★ v0.36（B1）：**物品实例的位置映射**（`instance_id -> location`）。
##
## `location` 从 `ItemInstance` **移出**，变为本系统维护的映射——"这件东西在哪"
## **只有本系统这一份答案**（12-warehouse.md §7 方案 B 的第一步）。
## 键 = `instance_id`（String，与 `ItemInstance.instance_id` 同型）；值 = `StringName`（`LOC_WAREHOUSE` / `LOC_MAIL`）。
## 缺键 = 默认 `warehouse`（与旧 `ItemInstance.location` 的默认值一致，避免"凭空造位置"）。
var locations: Dictionary = {}


## 查询一个实例的当前位置。**缺键返回默认 `warehouse`**（旧实例默认值口径）。
func location_of(instance_id: String) -> StringName:
	return StringName(locations.get(instance_id, String(ItemConstants.LOC_WAREHOUSE)))


## 写入一个实例的位置（**只有"产出落位 / 领取 / 读档还原"可以写**）。
func set_location(instance_id: String, loc: StringName) -> void:
	locations[instance_id] = loc


## 移除一个实例的位置记录（**实例被销毁时**必须清掉，否则映射会泄漏）。
func remove_location(instance_id: String) -> void:
	locations.erase(instance_id)


## 该实例是否在仓库里。
func is_warehouse(instance_id: String) -> bool:
	return location_of(instance_id) == ItemConstants.LOC_WAREHOUSE


## 该实例是否在邮件里。
func is_mail(instance_id: String) -> bool:
	return location_of(instance_id) == ItemConstants.LOC_MAIL


## 清空全部位置映射（新游戏 / 测试重置时由外部调用）。
func reset_locations() -> void:
	locations.clear()


## ★ v0.36（B4）：位置段的存档形状——`{instance_id: "warehouse"|"mail"}`。
## 键序不敏感（字典），但值统一为 String，供 JSON 序列化与字节级稳定。
## 只输出**现存实例**的位置（已销毁实例的位置由 02 在 `_detach` 时移除，不会残留）。
func locations_to_dict() -> Dictionary:
	var out := {}
	for k in locations.keys():
		out[k] = String(locations[k])
	return out


## ★ v0.36（B4）：从存档位置段还原映射。**覆盖式**（调用方已先 `reset_locations()`）。
## 只接受 `warehouse` / `mail` 两种取值，其它一律按缺键处理（默认 warehouse）。
func locations_from_dict(d: Dictionary) -> void:
	for k in d.keys():
		var v := String(d[k])
		if v == String(ItemConstants.LOC_WAREHOUSE) or v == String(ItemConstants.LOC_MAIL):
			locations[k] = StringName(v)


## ★ v0.85：**按仓库分别记账**（`warehouse_id -> 盒子占格数`）。
## `box_used` 保留为"**所有仓库合计**"的派生只读值，旧调用方（UI / 测试）不用改。
var box_used_by: Dictionary = {}


## 某一间里盒子占的格数。
func box_used_in(wid: int) -> int:
	return int(box_used_by.get(wid, 0))


## 把合计写回 `box_used`（每次改动后调用，保持旧口径一致）。
func _recompute_box_used() -> void:
	var total := 0
	for k in box_used_by.keys():
		total += int(box_used_by[k])
	box_used = total


## 盲盒在仓库里占的容量之和（派生值，不入档：载入后由 01 逐个 `place_box()` 重建）。
func box_fits(sz: int = 1) -> bool:
	return ItemService.first_warehouse_with_room(sz) > 0


## 给一个新盒子**判定落位**：放得下 → `warehouse`（并记账）；放不下 → `mail`（不记账）。
## ★ v0.85：可指定仓库；不指定 ⇒ 第一间装得下的。
func place_box(sz: int = 1, wid: int = 0) -> StringName:
	if wid <= 0:
		wid = ItemService.first_warehouse_with_room(sz)
	if wid > 0:
		box_used_by[wid] = box_used_in(wid) + sz
		_recompute_box_used()
		return ItemConstants.LOC_WAREHOUSE
	return ItemConstants.LOC_MAIL


## 盒子被摧毁时释放它占的那一份容量（★ v0.85：从**它所在那间**扣）。
func release_box(sz: int = 1, wid: int = 0) -> void:
	if wid <= 0:
		wid = _first_nonempty_warehouse()
	if wid > 0:
		box_used_by[wid] = maxi(box_used_in(wid) - sz, 0)
	_recompute_box_used()


## 第一个还有盒子占位的仓库号（`release_box` 未指定仓库时用）。
func _first_nonempty_warehouse() -> int:
	for k in box_used_by.keys():
		if int(box_used_by[k]) > 0:
			return int(k)
	return 0


## 领取：把邮件里的盒子搬回仓库（**放得下才搬**）。
func claim_box(sz: int = 1, wid: int = 0) -> bool:
	if wid <= 0:
		wid = ItemService.first_warehouse_with_room(sz)
	if wid <= 0:
		return false
	box_used_by[wid] = box_used_in(wid) + sz
	_recompute_box_used()
	return true


## 读档时**按存档里的位置**重建盲盒占位（不重新判定落位）。
## ★ v0.85：优先按存档里的 `warehouse_id` 还到原仓；缺省 ⇒ 1 号仓。
func restore_box_occupancy(sz: int = 1, wid: int = 1) -> void:
	var w := maxi(wid, 1)
	box_used_by[w] = box_used_in(w) + sz
	_recompute_box_used()


## 清账（新游戏 / 测试重置时由外部调用）。
func reset_box_usage() -> void:
	box_used = 0
	box_used_by.clear()


## 初始化一局的持有物（覆盖式，用于"新游戏"）。
## ★ 当前内容 = 一个初始盲盒；开局物品将来也加在这里。
## ★ v0.67（用户裁决）：**开局不再默认送盲盒**——新游戏的仓库是空的。
## 盒子只从"市场买 / 公司产 / 任务发"这三条产出路径来。
func initialize(state: GameState) -> void:
	if state == null:
		return
	reset_box_usage()
	reset_locations()


## 数据源二：从存档注入持有物。
## ★ **占位实现**：读档归 10；本方法收一份"持有物内容"的字典并据此重建，
##   但**不解释 save.json 的封装**（信封、版本、迁移都归 10）。
##   接上 10 的读档流程后，这里按 `data["warehouse"]` / `data["mail"]` 重建实例与盒子。
func hydrate(state: GameState, data: Dictionary) -> void:
	if state == null:
		return
	# ★ 本版占位：真实注入待 10 的读档流程落地（12-warehouse.md §5 / §7）。
	pass

# ══════════════════════════════════════════════════════════════════════════════
#  ★ v0.85：**仓库租用**（用户裁决：1 号免费；2/3/4/5 号价格递增；每间同容量）
# ══════════════════════════════════════════════════════════════════════════════

## 最多能拥有几间仓库（含免费的第 1 间）。
const MAX_WAREHOUSES := 5

## 租第 2/3/4/5 间的价格（金币）。**表长 = MAX_WAREHOUSES − 1**。
const RENT_COSTS: Array[int] = [5000, 15000, 40000, 100000]

const R_OK := &""
const R_ALREADY_MAX := &"already_max"
const R_CURRENCY_INSUFFICIENT := &"currency_insufficient"


## 下一间仓库的价格（已经满 ⇒ 0）。
func next_rent_cost() -> int:
	var idx := ItemService.warehouses_rented - 1      # 第 2 间对应 RENT_COSTS[0]
	if idx < 0 or idx >= RENT_COSTS.size():
		return 0
	return RENT_COSTS[idx]


## 还能不能租（满间 / 钱不够各自给原因）。
func can_rent() -> Dictionary:
	if ItemService.warehouses_rented >= MAX_WAREHOUSES:
		return {"ok": false, "reason": R_ALREADY_MAX, "cost": 0}
	var cost := next_rent_cost()
	var gold := ItemService.currency_balance(ItemConstants.CURRENCY_GOLD)
	if gold < cost:
		return {"ok": false, "reason": R_CURRENCY_INSUFFICIENT, "cost": cost, "gold": gold}
	return {"ok": true, "reason": R_OK, "cost": cost, "gold": gold}


## **租一间新仓库**：扣金币 → 间数 +1。失败时**什么都不改**。
func rent() -> Dictionary:
	var can := can_rent()
	if can["ok"] != true:
		return can
	var cost := int(can["cost"])
	var pay := ItemService.transact([{
		"op": ItemConstants.OP_CURRENCY,
		"kind": ItemConstants.CURRENCY_GOLD,
		"delta": -cost,
	}])
	if not pay["ok"]:
		return {"ok": false, "reason": StringName(pay["reason"]), "cost": cost}
	ItemService.warehouses_rented += 1
	return {"ok": true, "reason": R_OK, "cost": cost,
		"warehouses": ItemService.warehouses_rented}