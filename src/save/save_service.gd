## 存档系统（★ v0.86 新增；**实现层**——设计口径归 `10-progression.md` §4 / §7.4，
## 本实现的说明与验收见 `docs/systems/16-save.md`）。
##
## **它只做四件事**：把各系统已有的 `to_save_dict()` 组装成一封信、原子写盘、读回并迁移、
## 把结果提交回各系统。**它不定义任何游戏数据**：
##   · `pending_boxes` / `devices` / `draw_log` / `draw_index` 来自 `GameState`（01 / 04 / 10）；
##   · `inventory`（实例 / 位置 / 容量 / 计数器 / 余额）来自 02（`ItemService.to_save_dict()`）；
##   · `market` / `company` / `operator` 来自 13 / 14 / 15 各自的 `to_save_dict()`。
## 本类只负责"放在哪、什么顺序、怎么写才不丢"，**不持有任何游戏状态**。
##
## 三条纪律（与全库"单一事实来源"同一精神）：
##   1. **只落"输入"**：派生值（`count_index` / `warehouse_used` / 池子的当前权重）一律不入档，
##      载入后由各自系统重建（`ItemService.rebuild_all()`、`PoolService` 逐盒重建）。
##   2. **载入先校验、后提交**：`decode()` **不碰任何全局状态**，全部校验通过才 `commit()`；
##      坏档 ⇒ 响亮报错，**绝不半应用**（也不把"档坏了"伪装成"档正常"）。
##   3. **写出的档必须能读回**：`save()` 写盘前做一遍结构自检（`_validate_for_save()`）——
##      宁可不写，也不写一份读不回来的档。
##
## 文件（§6.3）：
##   · `user://save.json`   主档
##   · `user://save.bak`    上一份（写主档前备份）
##   · `user://save.json.tmp` 临时档（先写它，再改名成主档）
## 写盘顺序 = 写临时档 → 备份旧主档 → 删旧主档 → 临时档改名为主档。
## 崩在最后一步之前：主档不在、备份在 ⇒ `read_document()` **自动回退到备份**。
##
## 为什么是静态类、不注册 autoload：与 `DeviceService` 同一先例——它**不持状态**，
## 只是"数据 → 文本"的纯转换 + 文件 I/O；持有"这一局"的仍然是 `GameSession`。
class_name SaveService
extends RefCounted

## 当前存档格式版本。**改动字段形态就必须 +1 并补一条 `migrate_vN_to_vN+1()`**（§7.4）。
const SCHEMA_VERSION := 6

## 能迁移到当前版本的最低版本。更老的档（v1–v4）在当前内容模型下**无法忠实还原**
## （v0.61 起套系已删除，旧档的 `series_id` 解不出池子）⇒ **拒绝载入**，不静默降级。
const MIN_MIGRATABLE_VERSION := 5

const SAVE_PATH := "user://save.json"
const BACKUP_PATH := "user://save.bak"
const TMP_PATH := "user://save.json.tmp"

# ── 原因码（失败一律给码，不返回裸 false）──────────────────────────────────────
const R_OK := &""
const R_NO_SESSION := &"no_session"                 # 没有进行中的一局
const R_NO_FILE := &"no_file"                       # 主档与备份都不在
const R_READ_FAILED := &"read_failed"               # 打不开 / 读不出
const R_BAD_JSON := &"bad_json"                     # 不是合法 JSON 对象
const R_BAD_ENVELOPE := &"bad_envelope"             # 顶层块缺失
const R_UNSUPPORTED_VERSION := &"unsupported_version"
const R_BAD_STATE := &"bad_state"                   # 数值 / 块形态非法
const R_BAD_BOX := &"bad_box"                       # 盒子无法还原
const R_BAD_DEVICE := &"bad_device"                 # 设备清单非法
const R_BAD_LOG := &"bad_log"                       # 开箱日志键集 / 不变量不成立
const R_WRITE_FAILED := &"write_failed"


# ══════════════════════════════════════════════════════════════════════════════
#  序列化（内存 → 信封）
# ══════════════════════════════════════════════════════════════════════════════

## 把当前这一局组装成存档信封（**纯函数**：不写盘、不改任何状态）。
##
## 键序由 `JSON.stringify(..., sort_keys = true)` 统一成字母序（canonical），
## 因此这里**不需要**手工排序；需要保证的是**内容**：整数保持整数、数组顺序保持原样。
##
## `now_unix < 0` ⇒ 取系统时间；测试传固定值以获得字节级可复现的输出。
static func to_dict(state: GameState, now_unix: int = -1) -> Dictionary:
	var boxes: Array = []
	var devices: Array = []
	var log: Array = []
	var draw_index := 0
	if state != null:
		for b in state.pending_boxes:
			if b != null:
				boxes.append(b.to_dict())
		for d in state.devices:
			if d != null:
				devices.append(d.to_dict())
		for e in state.draw_log:
			log.append(canonical_log_entry(e))
		draw_index = state.draw_index

	# 02 的存档字典：`currencies` 的**落点是 `progression.resources`**（10 的布局），
	# 因此从 `inventory` 里取出，**不在两处各留一份**。
	var inv := ItemService.to_save_dict()
	var resources: Dictionary = {}
	var raw_cur = inv.get("currencies", {})
	if raw_cur is Dictionary:
		for k in (raw_cur as Dictionary).keys():
			resources[String(k)] = int((raw_cur as Dictionary)[k])
	inv.erase("currencies")

	return {
		"schema_version": SCHEMA_VERSION,
		"saved_at_unix": now_unix if now_unix >= 0 else int(Time.get_unix_time_from_system()),
		"draw_index": int(draw_index),
		"draw_log": log,
		"pending_boxes": boxes,
		"inventory": inv,
		"progression": {
			"devices": devices,
			"resources": resources,
		},
		"market": MarketService.to_save_dict(),
		"company": CompanyService.to_save_dict(),
		"operator": OperatorService.to_save_dict(),
	}


## 开箱日志条目的**规范形态**（恰好 6 键 + 快照 4 键，整数化）。
##
## ★ 为什么键集里没有 `series_id`：v0.61 起套系已删除，`GachaService.draw_log_entry()`
##   也不再产出它（核心 §14.2.7 的 7 键版属套系时代，见 `16-save.md` §4.2 的沿革说明）。
## ★ 这里做的是**投影**（只取已知键、把 JSON 读回的 float 还原成 int）——
##   它是"写档"一侧的规范化；**读档一侧 `_parse_draw_log()` 会严格校验键集**。
static func canonical_log_entry(entry) -> Dictionary:
	var d: Dictionary = entry if entry is Dictionary else {}
	var snap: Dictionary = {}
	var raw_snap = d.get("pool_snapshot", {})
	if raw_snap is Dictionary:
		var weights: Dictionary = {}
		var raw_w = (raw_snap as Dictionary).get("weights_bp", {})
		if raw_w is Dictionary:
			for k in (raw_w as Dictionary).keys():
				weights[String(k)] = int((raw_w as Dictionary)[k])
		snap = {
			"box_id": String((raw_snap as Dictionary).get("box_id", "")),
			"revision": int((raw_snap as Dictionary).get("revision", 0)),
			"void_mass_bp": int((raw_snap as Dictionary).get("void_mass_bp", 0)),
			"weights_bp": weights,
		}
	return {
		"box_id": String(d.get("box_id", "")),
		"seed": int(d.get("seed", 0)),
		"pool_snapshot": snap,
		"item_id": String(d.get("item_id", "")),
		"quality": int(d.get("quality", 1)),
		"is_void": bool(d.get("is_void", false)),
	}


# ══════════════════════════════════════════════════════════════════════════════
#  写档
# ══════════════════════════════════════════════════════════════════════════════

## 写一份存档。返回 `{ok, reason, detail, path, bytes, saved_at_unix}`。
##
## 失败时**不留下半份主档**：要么旧主档还在，要么备份可用（见文件头）。
## `path` 可换（测试用），备份 / 临时档名随之派生（真实主档仍用 `save.bak`）。
static func save(state: GameState, path: String = SAVE_PATH, now_unix: int = -1) -> Dictionary:
	if state == null:
		return {"ok": false, "reason": R_NO_SESSION, "detail": "还没有进行中的一局",
			"path": path, "bytes": 0, "saved_at_unix": 0}
	var doc := to_dict(state, now_unix)
	var check := _validate_for_save(doc)
	if check["ok"] != true:
		return {"ok": false, "reason": check["reason"], "detail": check.get("detail", ""),
			"path": path, "bytes": 0, "saved_at_unix": 0}

	var text := JSON.stringify(doc, "", true)
	var tmp := _tmp_of(path)
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return {"ok": false, "reason": R_WRITE_FAILED,
			"detail": "打不开临时档 `%s`（%s）" % [tmp, error_string(FileAccess.get_open_error())],
			"path": path, "bytes": 0, "saved_at_unix": 0}
	f.store_string(text)
	f.flush()
	var werr := f.get_error()
	f.close()
	if werr != OK:
		return {"ok": false, "reason": R_WRITE_FAILED,
			"detail": "写临时档 `%s` 失败（%s）" % [tmp, error_string(werr)],
			"path": path, "bytes": 0, "saved_at_unix": 0}

	# 备份旧主档：备份失败**不阻塞**（旧主档仍在，最坏只是少一层保险）。
	if FileAccess.file_exists(path):
		var bak := _backup_of(path)
		if FileAccess.file_exists(bak):
			DirAccess.remove_absolute(bak)
		var cerr := DirAccess.copy_absolute(path, bak)
		if cerr != OK:
			push_warning("SaveService: 备份旧档失败（%s），继续写主档" % error_string(cerr))
		DirAccess.remove_absolute(path)

	var rerr := DirAccess.rename_absolute(tmp, path)
	if rerr != OK:
		return {"ok": false, "reason": R_WRITE_FAILED,
			"detail": "临时档改名为主档失败（%s）；旧档若已删则可用备份 `%s`"
				% [error_string(rerr), _backup_of(path)],
			"path": path, "bytes": 0, "saved_at_unix": 0}

	return {
		"ok": true, "reason": R_OK, "detail": "",
		"path": path, "bytes": text.to_utf8_buffer().size(),
		"saved_at_unix": int(doc["saved_at_unix"]),
	}


## 写盘前的结构自检：**写出去的档必须读得回来**。
## 只做便宜的结构检查（不重建池子——那是载入时的事），覆盖三类"必坏"的情形：
## 没有设备（读回必被拒）、盒子池子为空（读回必被拒）、日志块不是数组。
static func _validate_for_save(doc: Dictionary) -> Dictionary:
	var prog = doc.get("progression", {})
	if not (prog is Dictionary):
		return _fail(R_BAD_ENVELOPE, "`progression` 不是字典")
	var devices = (prog as Dictionary).get("devices", [])
	if not (devices is Array) or (devices as Array).is_empty():
		return _fail(R_BAD_DEVICE,
			"当前局没有任何设备——写出去的档会永久锁死（开不了盒、装不了模块）")
	for e in (devices as Array):
		if not (e is Dictionary) or not (e as Dictionary).has("id") or not (e as Dictionary).has("level"):
			return _fail(R_BAD_DEVICE, "设备条目形态非法：%s" % str(e))
	var boxes = doc.get("pending_boxes", [])
	if not (boxes is Array):
		return _fail(R_BAD_BOX, "`pending_boxes` 不是数组")
	for raw in (boxes as Array):
		if not (raw is Dictionary):
			return _fail(R_BAD_BOX, "盒子条目不是字典")
		var bd: Dictionary = raw
		var bid := String(bd.get("box_id", ""))
		if bid == "":
			return _fail(R_BAD_BOX, "盒子缺 `box_id`")
		var pool = bd.get("item_pool", null)
		if not (pool is Dictionary):
			return _fail(R_BAD_BOX, "盒子 `%s` 缺 `item_pool`" % bid)
		var ids = (pool as Dictionary).get("pool_item_ids", null)
		if not (ids is Array) or (ids as Array).is_empty():
			return _fail(R_BAD_BOX, "盒子 `%s` 的池子为空（读回时会拒绝载入）" % bid)
	if not (doc.get("draw_log", []) is Array):
		return _fail(R_BAD_LOG, "`draw_log` 不是数组")
	return {"ok": true, "reason": R_OK, "detail": ""}


# ══════════════════════════════════════════════════════════════════════════════
#  读档
# ══════════════════════════════════════════════════════════════════════════════

## 是否存在可继续的存档（主档或备份里有一份**能过结构自检**的档）。
## ★ 它做三件**便宜**的事：读得出 / 版本可迁移 / 结构自检通过（`_validate_for_save()`）。
##   **不重建池子**（那是读档时的事）——所以它是"菜单该不该点亮「继续」"的判断，
##   而不是"这份档一定读得进来"的保证；后者只有 `load_state()` 能回答。
static func has_save(path: String = SAVE_PATH) -> bool:
	var read := read_document(path)
	if read["ok"] != true:
		return false
	var migrated := migrate(read["doc"])
	if migrated["ok"] != true:
		return false
	return _validate_for_save(migrated["doc"])["ok"] == true


## 读档并提交到各系统，返回 `{ok, reason, detail, state, source, warnings, from_version}`。
##
## **成功时才会动全局状态**（`ItemService` / `WarehouseService` / 13 / 14 / 15），
## 失败时**一个字段都不改**——调用方（`GameSession.load()`）只需判断 `ok`。
static func load_state(path: String = SAVE_PATH) -> Dictionary:
	var read := read_document(path)
	if read["ok"] != true:
		return {"ok": false, "reason": read["reason"], "detail": read.get("detail", ""),
			"state": null, "source": "", "warnings": read.get("warnings", []), "from_version": 0}
	var decoded := decode(read["doc"])
	if decoded["ok"] != true:
		return decoded
	commit(decoded)
	var out := decoded.duplicate()
	out["source"] = read.get("source", "save")
	out["warnings"] = (read.get("warnings", []) as Array) + (decoded.get("warnings", []) as Array)
	return out


## 读原始文档（**不迁移、不校验内容**）：主档优先，坏 / 缺则回退到备份。
## 返回 `{ok, reason, detail, doc, source, warnings}`；`source ∈ {"save", "bak", ""}`。
static func read_document(path: String = SAVE_PATH) -> Dictionary:
	var warnings: Array = []
	var main := _read_one(path)
	if main["ok"] == true:
		main["warnings"] = warnings
		main["source"] = "save"
		return main
	var bak := _backup_of(path)
	if FileAccess.file_exists(bak):
		var back := _read_one(bak)
		if back["ok"] == true:
			warnings.append("主档不可用（%s），已从备份 `%s` 载入" % [main["reason"], bak])
			back["warnings"] = warnings
			back["source"] = "bak"
			return back
		return {"ok": false, "reason": main["reason"], "detail": main.get("detail", ""),
			"doc": {}, "source": "", "warnings": warnings}
	main["warnings"] = warnings
	main["source"] = ""
	return main


static func _read_one(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": false, "reason": R_NO_FILE, "detail": "存档不存在：`%s`" % path, "doc": {}}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {"ok": false, "reason": R_READ_FAILED,
			"detail": "打不开 `%s`（%s）" % [path, error_string(FileAccess.get_open_error())], "doc": {}}
	var text := f.get_as_text()
	f.close()
	# 用 `JSON` 实例的 `parse()`（返回错误码）而不是 `JSON.parse_string()`：
	# 后者在坏档时会往 stderr 打一条引擎 ERROR——"备份回退"是本系统**预期内**的路径，
	# 不该在日志里冒充成一次崩溃。
	var parser := JSON.new()
	var perr := parser.parse(text)
	if perr != OK:
		return {"ok": false, "reason": R_BAD_JSON,
			"detail": "`%s` 不是合法 JSON（第 %d 行：%s）"
				% [path, parser.get_error_line(), parser.get_error_message()], "doc": {}}
	if not (parser.data is Dictionary):
		return {"ok": false, "reason": R_BAD_JSON,
			"detail": "`%s` 不是 JSON 对象" % path, "doc": {}}
	return {"ok": true, "reason": R_OK, "detail": "", "doc": parser.data}


## 删除主档 / 备份 / 临时档（测试与"删档重来"用）。**不存在也不报错**。
static func delete_save(path: String = SAVE_PATH) -> void:
	for p in [path, _backup_of(path), _tmp_of(path)]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


# ══════════════════════════════════════════════════════════════════════════════
#  迁移
# ══════════════════════════════════════════════════════════════════════════════

## 版本迁移。返回 `{ok, reason, detail, doc, from_version, warnings}`。
##
## **只支持 v5 → v6**（v6 原样通过）。v1–v4 拒绝：v0.61 删除套系后，
## 旧档的 `series_id` 再也解不出池子——"看起来能读"的迁移只能靠编造，故明确报错。
static func migrate(doc: Dictionary) -> Dictionary:
	var warnings: Array = []
	if not doc.has("schema_version"):
		return {"ok": false, "reason": R_BAD_ENVELOPE, "detail": "缺 `schema_version`",
			"doc": {}, "from_version": 0, "warnings": warnings}
	var v := int(doc["schema_version"])
	if v == SCHEMA_VERSION:
		return {"ok": true, "reason": R_OK, "detail": "", "doc": doc,
			"from_version": v, "warnings": warnings}
	if v < MIN_MIGRATABLE_VERSION or v > SCHEMA_VERSION:
		return {"ok": false, "reason": R_UNSUPPORTED_VERSION,
			"detail": "`schema_version = %d` 不在可迁移范围 [%d, %d]" % [v, MIN_MIGRATABLE_VERSION, SCHEMA_VERSION],
			"doc": {}, "from_version": v, "warnings": warnings}

	return migrate_v5_to_v6(doc)


## v5 → v6：`devices` 条目加 `level`（旧形态是 id 字符串）+ 新增 `resources`。
## **命名沿用 10 §7.4 的约定**（`migrate_vN_to_vN+1()`），供将来串成迁移链时直接调用。
static func migrate_v5_to_v6(doc: Dictionary) -> Dictionary:
	var warnings: Array = []
	var v := int(doc.get("schema_version", 5))
	if v != 5:
		return {"ok": true, "reason": R_OK, "detail": "", "doc": doc,
			"from_version": v, "warnings": warnings}
	var out := doc.duplicate(true)
	var prog = out.get("progression", null)
	if not (prog is Dictionary):
		prog = {}
	var pd: Dictionary = prog
	if pd.has("devices"):
		var raw_devices = pd["devices"]
		if not (raw_devices is Array):
			return {"ok": false, "reason": R_BAD_DEVICE, "detail": "`progression.devices` 不是数组",
				"doc": {}, "from_version": v, "warnings": warnings}
		var migrated_devices: Array = []
		for e in (raw_devices as Array):
			if e is String or e is StringName:
				# v5：只有 id。v0.18 之前设备没有成长轴 ⇒ 1 级是唯一忠实的还原。
				migrated_devices.append({"id": String(e), "level": 1})
			elif e is Dictionary:
				migrated_devices.append((e as Dictionary).duplicate(true))
			else:
				return {"ok": false, "reason": R_BAD_DEVICE,
					"detail": "`devices` 条目类型非法：%s" % str(e),
					"doc": {}, "from_version": v, "warnings": warnings}
		pd["devices"] = migrated_devices
		warnings.append("v5 → v6：`devices` 的字符串条目已补成 `{ id, level = 1 }`")
	if not (pd.get("resources", null) is Dictionary):
		# v5 没有这个键 ⇒ 回填"开局那两笔"（与 `GameState.new_game()` **同一处来源**）。
		# 回填 0 会让老档"只能看、不能玩"（原石 0 ⇒ 开不了盒；金币 0 ⇒ 装不了模块）。
		pd["resources"] = {
			String(ItemConstants.CURRENCY_GEM): ItemConstants.INIT_GEM,
			String(ItemConstants.CURRENCY_GOLD): ItemConstants.INIT_GOLD,
		}
		warnings.append("v5 → v6：`progression.resources` 缺失，按开局初始值回填（%d 原石 / %d 金币）"
			% [ItemConstants.INIT_GEM, ItemConstants.INIT_GOLD])
	out["progression"] = pd
	out["schema_version"] = SCHEMA_VERSION
	return {"ok": true, "reason": R_OK, "detail": "", "doc": out,
		"from_version": v, "warnings": warnings}


# ══════════════════════════════════════════════════════════════════════════════
#  解码（纯） / 提交（唯一的全局写入）
# ══════════════════════════════════════════════════════════════════════════════

## 把文档解成"待提交"的形态。**不碰任何全局状态**（唯一例外见 `GameState.box_from_dict`
## 的 `restore_occupancy = false`——占位留到 `commit()` 才重建）。
## 返回 `{ok, reason, detail, state, inventory, market, company, operator, from_version, warnings}`。
static func decode(doc: Dictionary) -> Dictionary:
	var migrated := migrate(doc)
	if migrated["ok"] != true:
		return migrated
	var d: Dictionary = migrated["doc"]
	var warnings: Array = migrated.get("warnings", [])

	if not (d.get("inventory", null) is Dictionary):
		return _fail(R_BAD_ENVELOPE, "缺 `inventory` 块")
	if not (d.get("pending_boxes", null) is Array):
		return _fail(R_BAD_ENVELOPE, "缺 `pending_boxes` 块")
	if not (d.get("progression", null) is Dictionary):
		return _fail(R_BAD_ENVELOPE, "缺 `progression` 块")
	var inv: Dictionary = d["inventory"]
	var prog: Dictionary = d["progression"]

	# ① 容量 / 间数（越界即拒绝：不静默截断）
	var capacity := int(inv.get("warehouse_capacity", ItemService.WAREHOUSE_CAPACITY))
	if capacity < 1:
		return _fail(R_BAD_STATE, "`warehouse_capacity = %d`（容量必须 >= 1）" % capacity)
	var rented := int(inv.get("warehouses_rented", 1))
	if rented < 1 or rented > WarehouseService.MAX_WAREHOUSES:
		return _fail(R_BAD_STATE, "`warehouses_rented = %d`（合法范围 1–%d）"
			% [rented, WarehouseService.MAX_WAREHOUSES])

	# ② 实例（身份必须齐全且唯一、物品必须已注册——否则读进来也是一件"看不见、用不了"的东西）
	var inst_res := _parse_instances(inv.get("instances", []))
	if inst_res["ok"] != true:
		return inst_res

	# ③ 盒子（逐盒重建；任何一盒还原不了 ⇒ 整档拒绝，不静默少一件）
	var boxes: Array[Box] = []
	for raw in (d["pending_boxes"] as Array):
		if not (raw is Dictionary):
			return _fail(R_BAD_BOX, "`pending_boxes` 条目不是字典")
		var b := GameState.box_from_dict(raw, false)
		if b == null:
			return _fail(R_BAD_BOX, "盒子无法还原（缺 `pool_item_ids` / 池内物品全部失效）：`%s`"
				% String((raw as Dictionary).get("box_id", "")))
		boxes.append(b)

	# ④ 开箱日志（键集 + `box_id` 不变量）
	var log_res := _parse_draw_log(d.get("draw_log", []))
	if log_res["ok"] != true:
		return log_res

	# ⑤ 设备（缺键 ⇒ 补发开局那台；空数组 ⇒ 拒绝；等级越界 ⇒ 拒绝）
	var dev_res := _parse_devices(prog.get("devices", null), prog.has("devices"))
	if dev_res["ok"] != true:
		return dev_res
	if dev_res.has("warning"):
		warnings.append(dev_res["warning"])

	# ⑥ 资源余额（缺键时兼容 v0.18 之前的 `inventory.currencies` 形态）
	var res_res := _parse_resources(prog, inv)
	if res_res["ok"] != true:
		return res_res

	# ⑦ 兑现序号（全局单调递增，读档不得重置；负数是损坏，不静默归零）
	var draw_index := int(d.get("draw_index", 0))
	if draw_index < 0:
		return _fail(R_BAD_STATE, "`draw_index = %d`（必须 >= 0）" % draw_index)

	# ⑧ 组装 GameState（**新对象**：不动当前这一局）
	var st := GameState.new()
	st.draw_index = draw_index
	st.devices = dev_res["devices"]
	st.pending_boxes = boxes
	st.draw_log = log_res["entries"]

	var inv_out := inv.duplicate(true)
	inv_out["currencies"] = res_res["resources"]

	return {
		"ok": true, "reason": R_OK, "detail": "",
		"state": st,
		"inventory": inv_out,
		"market": d.get("market", {}),
		"company": d.get("company", {}),
		"operator": d.get("operator", {}),
		"from_version": migrated.get("from_version", SCHEMA_VERSION),
		"warnings": warnings,
	}


## 把解码结果**提交**到各系统。**只有 `decode()` 通过后才会被调用**。
##
## 顺序是硬的：先 02（实例 / 位置 / 容量 / 余额），再清空盲盒占位并按存档重建，
## 最后 13 / 14 / 15。`GameSession.state` **不在这里赋值**——那是会话容器的职责。
static func commit(decoded: Dictionary) -> void:
	ItemService.from_save_dict(decoded["inventory"])
	# 盲盒占位是派生值（不入档）：清掉上一局的账，再按存档逐盒重建。
	WarehouseService.reset_box_usage()
	var st: GameState = decoded["state"]
	for b in st.pending_boxes:
		if b.location == ItemConstants.LOC_WAREHOUSE:
			WarehouseService.restore_box_occupancy(b.size, b.warehouse_id)
	MarketService.from_save_dict(decoded.get("market", {}))
	CompanyService.from_save_dict(decoded.get("company", {}))
	OperatorService.from_save_dict(decoded.get("operator", {}))


# ══════════════════════════════════════════════════════════════════════════════
#  分块校验
# ══════════════════════════════════════════════════════════════════════════════

## 实例清单：`instance_id` 必须非空且唯一（它是幂等键）、`item_id` 必须已注册。
##
## ★ **为什么这两条要拒绝而不是"跳过"**：一条没有身份或指向已下线物品的实例，
##   读进来也是一件"看不见、用不了、还占着守恒式"的东西——它会让
##   `count_index` 与玩家看到的仓库**永久对不上**。玩家资产不适用"跳过并告警"
##   （那是市场库存的例外，见 `16-save.md` §5.10）。
static func _parse_instances(raw) -> Dictionary:
	if raw == null:
		return {"ok": true}
	if not (raw is Array):
		return _fail(R_BAD_STATE, "`inventory.instances` 不是数组")
	var seen: Dictionary = {}
	for e in (raw as Array):
		if not (e is Dictionary):
			return _fail(R_BAD_STATE, "`inventory.instances` 条目不是字典")
		var d: Dictionary = e
		var iid := String(d.get("instance_id", ""))
		if iid == "":
			return _fail(R_BAD_STATE, "实例缺 `instance_id`（它是幂等键，不能为空）")
		if seen.has(iid):
			return _fail(R_BAD_STATE, "实例 `instance_id` 重复：`%s`" % iid)
		seen[iid] = true
		var item_id := StringName(d.get("item_id", ""))
		if ItemCatalog.get_def(item_id) == null:
			return _fail(R_BAD_STATE, "实例 `%s` 的 `item_id` 未注册：`%s`" % [iid, item_id])
	return {"ok": true}


## 开箱日志：**恰好 6 键**，快照**恰好 4 键**，且 `entry.box_id == pool_snapshot.box_id`。
## 任一不成立 ⇒ 拒绝该档（不静默补正、不降级——沿用"载入失败必须报错"的既有铁律）。
static func _parse_draw_log(raw) -> Dictionary:
	if raw == null:
		return {"ok": true, "entries": []}
	if not (raw is Array):
		return _fail(R_BAD_LOG, "`draw_log` 不是数组")
	var out: Array[Dictionary] = []
	for e in (raw as Array):
		if not (e is Dictionary):
			return _fail(R_BAD_LOG, "`draw_log` 条目不是字典")
		var d: Dictionary = e
		var keys: Array = d.keys()
		keys.sort()
		if keys != ["box_id", "is_void", "item_id", "pool_snapshot", "quality", "seed"]:
			return _fail(R_BAD_LOG, "`draw_log` 条目的键集不合法（期望 6 键）：%s" % str(keys))
		var snap = d.get("pool_snapshot", null)
		if not (snap is Dictionary):
			return _fail(R_BAD_LOG, "`pool_snapshot` 不是字典")
		var sk: Array = (snap as Dictionary).keys()
		sk.sort()
		if sk != ["box_id", "revision", "void_mass_bp", "weights_bp"]:
			return _fail(R_BAD_LOG, "`pool_snapshot` 的键集不合法（期望 4 键）：%s" % str(sk))
		if String(d.get("box_id", "")) != String((snap as Dictionary).get("box_id", "")):
			return _fail(R_BAD_LOG,
				"条目级 `box_id` 与 `pool_snapshot.box_id` 不一致（`%s` vs `%s`）"
				% [String(d.get("box_id", "")), String((snap as Dictionary).get("box_id", ""))])
		out.append(canonical_log_entry(d))
	return {"ok": true, "entries": out}


## 设备清单：**缺键 ⇒ 补发开局那台**（属迁移）；**空数组 ⇒ 拒绝**（非法态）；
## 键存在且非空 ⇒ 一律用档里的值（等级越界 / 定义未注册 ⇒ 拒绝，不静默截断）。
static func _parse_devices(raw, has_key: bool) -> Dictionary:
	var out: Array[Device] = []
	if not has_key:
		out.append(Device.make(DeviceConstants.STARTING_DEVICE_ID, 1))
		return {"ok": true, "devices": out,
			"warning": "缺 `progression.devices` ⇒ 补发开局那台基础装置（属迁移）"}
	if not (raw is Array):
		return _fail(R_BAD_DEVICE, "`progression.devices` 不是数组")
	if (raw as Array).is_empty():
		return _fail(R_BAD_DEVICE,
			"`progression.devices` 是空数组——设备只增不减，空清单在当前规则下不可达（损坏或手改的档）")
	for e in (raw as Array):
		if not (e is Dictionary):
			return _fail(R_BAD_DEVICE, "`devices` 条目不是字典：%s" % str(e))
		var dv := Device.from_dict(e)
		if dv == null:
			return _fail(R_BAD_DEVICE, "`devices` 条目缺 `id` / `level` 或 `level < 1`：%s" % str(e))
		var def := DeviceCatalog.get_device(dv.device_id)
		if def == null:
			return _fail(R_BAD_DEVICE, "设备定义未注册：`%s`" % dv.device_id)
		if dv.level > def.levels.size():
			return _fail(R_BAD_DEVICE, "设备 `%s` 的 `level = %d` 越界（定义只有 %d 级）"
				% [dv.device_id, dv.level, def.levels.size()])
		out.append(dv)
	return {"ok": true, "devices": out}


## 资源余额：非负、币种已注册、整数化。缺键时兼容旧形态（`inventory.currencies`）。
static func _parse_resources(prog: Dictionary, inv: Dictionary) -> Dictionary:
	var raw = prog.get("resources", null)
	if raw == null:
		raw = inv.get("currencies", {})
	if not (raw is Dictionary):
		return _fail(R_BAD_STATE, "`progression.resources` 不是字典")
	var out: Dictionary = {}
	for k in (raw as Dictionary).keys():
		var v := int((raw as Dictionary)[k])
		if v < 0:
			return _fail(R_BAD_STATE, "资源余额为负：`%s = %d`" % [String(k), v])
		if v != 0:
			out[String(k)] = v
	for k in out.keys():
		if not ItemCatalog.has_currency(StringName(k)):
			return _fail(R_BAD_STATE, "未注册的币种：`%s`" % String(k))
	return {"ok": true, "resources": out}


# ══════════════════════════════════════════════════════════════════════════════
#  小工具
# ══════════════════════════════════════════════════════════════════════════════

static func _fail(reason: StringName, detail: String = "") -> Dictionary:
	return {"ok": false, "reason": reason, "detail": detail, "state": null, "warnings": []}


## 备份档名：真实主档用 `user://save.bak`（§6.3 的命名），其余路径派生 `<path>.bak`。
static func _backup_of(path: String) -> String:
	return BACKUP_PATH if path == SAVE_PATH else path + ".bak"


## 临时档名：真实主档用 `user://save.json.tmp`，其余路径派生 `<path>.tmp`。
static func _tmp_of(path: String) -> String:
	return TMP_PATH if path == SAVE_PATH else path + ".tmp"


## 原因码 → 玩家可读文案（UI 只显示它，不自己解释原因码）。
static func reason_text(reason: StringName) -> String:
	match reason:
		R_OK: return "成功"
		R_NO_SESSION: return "还没有进行中的游戏"
		R_NO_FILE: return "没有找到存档"
		R_READ_FAILED: return "存档打不开"
		R_BAD_JSON: return "存档内容损坏（不是合法 JSON）"
		R_BAD_ENVELOPE: return "存档结构不完整"
		R_UNSUPPORTED_VERSION: return "存档版本不受支持"
		R_BAD_STATE: return "存档里的数值非法"
		R_BAD_BOX: return "存档里有盒子无法还原"
		R_BAD_DEVICE: return "存档里的设备清单非法"
		R_BAD_LOG: return "存档里的开箱日志不合法"
		R_WRITE_FAILED: return "存档写入失败"
	return String(reason)
