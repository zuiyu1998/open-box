## 存档系统测试（`docs/systems/16-save.md` §10）。
##
## 无头运行：
##   Godot_v4.5.1-stable_win64_console.exe --headless --path . res://src/save/tests/test_save_service.tscn
## 或跑全量：`src/tests/run_tests.ps1`。
##
## 退出码 0 = 全绿，1 = 有失败。
##
## 覆盖：
##   S1 信封形状（顶层键集 / 版本号 / 资源落点 / 派生值不入档）；
##   S2 往返字节级稳定（存 → 读 → 存，10 轮）；
##   S3 真实文件写 / 读（状态指纹逐项相等 + 派生占位重建）；
##   S4 备份回退（主档损坏 ⇒ 自动读备份，并给出告警）；
##   S5 版本闸门（v4 / v99 拒绝；v5 → v6 迁移）；
##   S6 设备规则（缺键补发 / 空数组拒绝 / 等级越界拒绝）；
##   S7 开箱日志规则（键集恰好 6 键、`box_id` 不变量、兑现才写）；
##   S8 写档自检（没有设备的局 ⇒ 拒绝写档，不写读不回来的档）；
##   S9 坏档载入**不半应用**（失败时当前这一局逐项不变）；
##   S10 `has_save` / `delete_save`。
extends Node

## 测试专用存档路径：**不碰玩家的真实档**（`user://save.json`）。
const TEST_PATH := "user://test_save_service.json"
## 固定时间戳：往返字节级稳定的前提（`saved_at_unix` 每次取系统时间就不可复现）。
const FIXED_UNIX := 1730000000

var _pass := 0
var _fail := 0


func _ready() -> void:
	print("=== 存档系统测试（16-save.md §10）===\n")
	SaveService.delete_save(TEST_PATH)

	_test_envelope_shape()
	_test_roundtrip_bytes()
	_test_file_save_and_load()
	_test_backup_fallback()
	_test_version_gate()
	_test_migrate_v5_to_v6()
	_test_devices_rules()
	_test_draw_log_rules()
	_test_save_refuses_invalid_state()
	_test_failed_load_does_not_touch_state()
	_test_reject_bad_inventory()
	_test_has_save_and_delete()
	_test_redeem_writes_draw_log()

	SaveService.delete_save(TEST_PATH)
	print("\n=== 结果：%d 通过 / %d 失败 ===" % [_pass, _fail])
	get_tree().quit(0 if _fail == 0 else 1)


# ══════════════════════════════════════════════════════════════════════════════
#  断言助手
# ══════════════════════════════════════════════════════════════════════════════

func ok(cond: bool, what: String) -> void:
	if cond:
		_pass += 1
		print("  [PASS] %s" % what)
	else:
		_fail += 1
		print("  [FAIL] %s" % what)


func eq(a, b, what: String) -> void:
	if a == b:
		_pass += 1
		print("  [PASS] %s" % what)
	else:
		_fail += 1
		print("  [FAIL] %s  期望=%s 实际=%s" % [what, str(b), str(a)])


# ══════════════════════════════════════════════════════════════════════════════
#  夹具
# ══════════════════════════════════════════════════════════════════════════════

## 内容表：2 个类别 × 3 档品质 + 两种货币（与其它系统的测试夹具同构）。
func _setup_catalog() -> void:
	ItemCatalog.clear()
	for cat_id in [&"stardust", &"crystal"]:
		var c := ItemCategoryDef.new()
		c.category_id = cat_id
		c.display_name = String(cat_id)
		ItemCatalog.register_category(c)
	for kind in ItemConstants.ALL_CURRENCIES:
		var cur := CurrencyDef.new()
		cur.id = kind
		cur.display_name = String(kind)
		cur.description = "夹具"
		ItemCatalog.register_currency(cur)
	for cat in [&"stardust", &"crystal"]:
		for q in [1, 2, 3]:
			var d := ItemDef.new()
			d.item_id = StringName("%s_q%d" % [cat, q])
			d.display_name = "%s q%d" % [cat, q]
			d.category = cat
			d.quality = q
			d.value = q * 2
			d.size = Vector2i(1, 1)
			d.rarity = 60 - q * 10
			ItemCatalog.register(d)
	# 一个真实注册的模块（BAN `stardust_q1`）：盒子里的 `modules` 必须能重建，
	# 否则 `PoolService.rebuild()` 会以"未注册的 module_id"拒绝（那是正确行为）。
	var mdef := ModuleDef.new()
	mdef.id = &"mod_test"
	mdef.display_name = "测试模块"
	mdef.quality = 2
	mdef.op_type = ModuleDef.OpType.BAN
	mdef.targets = [&"stardust_q1"]
	mdef.gold_cost = 10
	GachaCatalog.register_module(mdef)


func _reset() -> void:
	_setup_catalog()
	ItemService.reset()
	ItemService.warehouse_capacity = ItemService.WAREHOUSE_CAPACITY
	ItemService.warehouses_rented = 1
	MarketService.reset()
	CompanyService.reset()
	OperatorService.reset()
	GameSession.clear()
	WarehouseService.reset_box_usage()
	WarehouseService.reset_locations()


## 一局的完整夹具：02 的持有 + 01 的盒子 + 10 的设备 + 13 / 14 / 15 的状态。
func _fixture() -> GameState:
	_reset()
	var st := GameState.new()
	st.draw_index = 7
	st.devices.append(Device.make(DeviceConstants.STARTING_DEVICE_ID, 2))

	# 02：余额 / 实例（含邮件侧一件）/ 序列号计数器
	ItemService.grant_currency(ItemConstants.CURRENCY_GEM, 1234, ItemConstants.CURRENCY_SOURCE_INIT)
	ItemService.grant_currency(ItemConstants.CURRENCY_GOLD, 567, ItemConstants.CURRENCY_SOURCE_INIT)
	ItemService.warehouses_rented = 2
	ItemService.grant(&"stardust_q1",
		{"kind": ItemConstants.KIND_GACHA, "box_seed": 42, "draw_index": 1})
	ItemService.grant(&"crystal_q2", {"kind": ItemConstants.KIND_CONVERT})
	var mailed := ItemService.grant(&"stardust_q3", {"kind": ItemConstants.KIND_MIGRATE})
	if mailed != null:
		WarehouseService.set_location(mailed.instance_id, ItemConstants.LOC_MAIL)

	# 01：两个盒子——b1 在仓库、镶了 1 个模块、寿命被扣过；b2 在邮件、未配置
	var items: Array[ItemDef] = []
	for id in [&"stardust_q1", &"stardust_q2", &"stardust_q3", &"crystal_q1"]:
		items.append(ItemCatalog.get_def(id))
	var b1 := Box.make(2, items, 3, 12, 40, &"task_a")
	var m := Module.new()
	m.module_id = &"mod_test"
	m.quality = 2
	m.socketed_at = FIXED_UNIX
	b1.modules[0] = m
	b1.item_pool.revision = 3
	b1.uses_remaining = 10
	GachaService.grant_box(st, b1)                     # 落位 + 占位记账（真实入口）
	var b2 := Box.make(1, items, 2, 9, 25, &"task_b")
	b2.location = ItemConstants.LOC_MAIL               # 邮件里的盒子：不占仓库
	st.pending_boxes.append(b2)

	# 10：开箱日志（用规范形态构造，保证与写档一侧同形）
	st.draw_log.append(SaveService.canonical_log_entry({
		"box_id": b1.box_id,
		"seed": 918273645,
		"pool_snapshot": {
			"box_id": b1.box_id,
			"revision": 3,
			"void_mass_bp": 0,
			"weights_bp": {"stardust_q1": 4000, "stardust_q2": 3000, "stardust_q3": 3000},
		},
		"item_id": "stardust_q1",
		"quality": 1,
		"is_void": false,
	}))

	GameSession.state = st

	# 13 / 14 / 15
	MarketService.refresh(2024, FIXED_UNIX)
	CompanyService.level = 3
	CompanyService.route_id = &"standard"
	OperatorService.level = 2
	OperatorService.active = false
	return st


## 状态指纹：把"这一局有什么"压成一个可逐字比较的字符串。
## 用 JSON 而不是 Dictionary 比较：**键序无关、内容逐项**，失败时还能直接看出差在哪。
func _fingerprint(st: GameState) -> String:
	var boxes: Array = []
	for b in st.pending_boxes:
		boxes.append(b.to_dict())
	var devices: Array = []
	for d in st.devices:
		devices.append(d.to_dict())
	return JSON.stringify({
		"draw_index": st.draw_index,
		"draw_log": st.draw_log.duplicate(true),
		"boxes": boxes,
		"devices": devices,
		"inventory": ItemService.to_save_dict(),
		"market": MarketService.to_save_dict(),
		"company": CompanyService.to_save_dict(),
		"operator": OperatorService.to_save_dict(),
	}, "", true)


# ══════════════════════════════════════════════════════════════════════════════
#  S1 信封形状
# ══════════════════════════════════════════════════════════════════════════════

func _test_envelope_shape() -> void:
	print("— S1 信封形状（16-save.md §4）")
	var st := _fixture()
	var doc := SaveService.to_dict(st, FIXED_UNIX)
	var keys: Array = doc.keys()
	keys.sort()
	eq(keys, ["company", "draw_index", "draw_log", "inventory", "market", "operator",
		"pending_boxes", "progression", "saved_at_unix", "schema_version"],
		"顶层键集恰好 10 键（字母序）")
	eq(int(doc["schema_version"]), SaveService.SCHEMA_VERSION, "`schema_version` = 6")
	eq(int(doc["saved_at_unix"]), FIXED_UNIX, "`saved_at_unix` 用传入的固定值")

	var inv: Dictionary = doc["inventory"]
	ok(not inv.has("currencies"),
		"资源余额**不在** `inventory` 里（落点 = `progression.resources`，不在两处各留一份）")
	for k in ["instances", "locations", "warehouse_capacity", "warehouses_rented",
			"serial_counters", "total_granted", "total_consumed"]:
		ok(inv.has(k), "`inventory` 含 `%s`（02 的存档形状）" % k)

	var prog: Dictionary = doc["progression"]
	ok(prog.has("devices") and prog.has("resources"), "`progression` 含 devices + resources")
	eq(int((prog["resources"] as Dictionary)[String(ItemConstants.CURRENCY_GEM)]), 1234,
		"`progression.resources.gem` = 1234")
	eq(int((prog["resources"] as Dictionary)[String(ItemConstants.CURRENCY_GOLD)]), 567,
		"`progression.resources.gold` = 567")
	var dev: Dictionary = (prog["devices"] as Array)[0]
	eq(String(dev["id"]), String(DeviceConstants.STARTING_DEVICE_ID), "设备条目 = `{ id, level }`")
	eq(int(dev["level"]), 2, "设备等级入档")

	eq(int(doc["draw_index"]), 7, "`draw_index` 入档（全局单调递增，读档不得重置）")
	eq((doc["draw_log"] as Array).size(), 1, "`draw_log` 入档")
	eq((doc["pending_boxes"] as Array).size(), 2, "两个盒子都入档")

	# 反向断言：派生值一个都不入档
	var box_dict: Dictionary = (doc["pending_boxes"] as Array)[0]
	for bad in ["weights_bp", "void_mass_bp", "probs", "socketed",
			"base_items", "base_weights", "series_quality"]:
		ok(not box_dict.has(bad), "盒子条目**不含**派生键 `%s`（派生值不入档）" % bad)


# ══════════════════════════════════════════════════════════════════════════════
#  S2 往返字节级稳定
# ══════════════════════════════════════════════════════════════════════════════

func _test_roundtrip_bytes() -> void:
	print("— S2 往返字节级稳定（存 → 读 → 存，10 轮）")
	var st := _fixture()
	var first := JSON.stringify(SaveService.to_dict(st, FIXED_UNIX), "", true)
	var cur := first
	var stable := true
	for i in 10:
		var parsed = JSON.parse_string(cur)
		if not (parsed is Dictionary):
			stable = false
			break
		var decoded := SaveService.decode(parsed)
		if decoded["ok"] != true:
			stable = false
			break
		cur = JSON.stringify(SaveService.to_dict(decoded["state"], FIXED_UNIX), "", true)
		if cur != first:
			stable = false
			break
	ok(stable, "连续 10 轮字节级完全一致")


# ══════════════════════════════════════════════════════════════════════════════
#  S3 真实文件写 / 读
# ══════════════════════════════════════════════════════════════════════════════

func _test_file_save_and_load() -> void:
	print("— S3 真实文件写 / 读（16-save.md §7）")
	SaveService.delete_save(TEST_PATH)
	var st := _fixture()
	var before := _fingerprint(st)
	var res := SaveService.save(st, TEST_PATH, FIXED_UNIX)
	eq(res["ok"], true, "写档成功")
	ok(FileAccess.file_exists(TEST_PATH), "主档落在 `%s`" % TEST_PATH)
	ok(int(res["bytes"]) > 0, "写出的字节数 > 0")

	# 把当前状态**彻底清掉**，证明读档真的从文件里还原（而不是"本来就还在"）
	ItemService.reset()
	MarketService.reset()
	CompanyService.reset()
	OperatorService.reset()
	GameSession.clear()
	WarehouseService.reset_box_usage()
	eq(ItemService.instances.size(), 0, "读档前：实例已清空")
	eq(WarehouseService.box_used, 0, "读档前：盲盒占位已清空")

	var loaded := SaveService.load_state(TEST_PATH)
	eq(loaded["ok"], true, "读档成功")
	eq(loaded["source"], "save", "来源 = 主档（没有用到备份）")
	eq(loaded["from_version"], SaveService.SCHEMA_VERSION, "版本 = 当前版本（无需迁移）")
	var st2: GameState = loaded["state"]
	eq(_fingerprint(st2), before, "读回的指纹与写档前**逐项相等**")

	# 逐项点名（指纹之外，把关键事实再断一次——失败时能直接看出是哪一项）
	eq(st2.pending_boxes.size(), 2, "盒子数 = 2")
	var b1 := st2.find_box((st.pending_boxes[0] as Box).box_id)
	ok(b1 != null, "b1 按 box_id 找回")
	if b1 != null:
		eq(b1.uses_remaining, 10, "`uses_remaining` 读回原值（不按品质补满）")
		eq(b1.item_pool.revision, 3, "`item_pool.revision` 读回原值（不归零）")
		eq(b1.modules.size(), 3, "`modules` 还原成定长数组（长度 = socket_count）")
		ok(b1.modules[0] != null and b1.modules[0].module_id == &"mod_test",
			"第 0 位模块还原（`index` 落盘的意义）")
		eq(b1.location, ItemConstants.LOC_WAREHOUSE, "仓库里的盒子仍在仓库")
	var b2 := st2.find_box((st.pending_boxes[1] as Box).box_id)
	ok(b2 != null and b2.location == ItemConstants.LOC_MAIL, "邮件里的盒子仍在邮件")
	eq(st2.draw_index, 7, "`draw_index` 读回 7")
	eq(st2.draw_log.size(), 1, "开箱日志读回 1 条")
	eq(st2.devices.size(), 1, "设备读回 1 台")
	eq(st2.devices[0].level, 2, "设备等级读回 2")

	eq(ItemService.currency_balance(ItemConstants.CURRENCY_GEM), 1234, "原石余额读回")
	eq(ItemService.currency_balance(ItemConstants.CURRENCY_GOLD), 567, "金币余额读回")
	eq(ItemService.instances.size(), 3, "实例数读回 3（含邮件侧那件）")
	eq(ItemService.warehouses_rented, 2, "仓库间数读回 2")
	eq(ItemService.count(&"stardust", 1), 1, "仓库口径 `count()` 只数仓库侧")
	ok(ItemService.check_conservation(), "守恒等式成立（total_granted − total_consumed == 全部实例）")

	# 派生值重建：盲盒占位由存档里的位置重建（不入档）
	eq(WarehouseService.box_used, 1, "盲盒占位按存档重建（仓库里只有 b1）")
	eq(WarehouseService.box_used_in(1), 1, "占位记在 1 号仓")

	# 13 / 14 / 15 的状态也回来了
	ok(MarketService.listings.size() > 0, "市场物品上架读回")
	ok(MarketService.box_listings.size() > 0, "市场上架盲盒读回")
	eq(CompanyService.level, 3, "公司等级读回 3")
	eq(OperatorService.level, 2, "干员等级读回 2")
	eq(OperatorService.active, false, "干员出战标志读回 false")


# ══════════════════════════════════════════════════════════════════════════════
#  S4 备份回退
# ══════════════════════════════════════════════════════════════════════════════

func _test_backup_fallback() -> void:
	print("— S4 备份回退（主档坏了 ⇒ 自动读备份）")
	SaveService.delete_save(TEST_PATH)
	var st := _fixture()
	eq(SaveService.save(st, TEST_PATH, FIXED_UNIX)["ok"], true, "第一次写档")
	ok(not FileAccess.file_exists(TEST_PATH + ".bak"), "首次写档没有备份（此前无主档）")
	eq(SaveService.save(st, TEST_PATH, FIXED_UNIX)["ok"], true, "第二次写档")
	ok(FileAccess.file_exists(TEST_PATH + ".bak"), "第二次写档留下备份")

	# 人为把主档写成坏 JSON
	var f := FileAccess.open(TEST_PATH, FileAccess.WRITE)
	f.store_string("{ 这不是 JSON")
	f.close()

	var read := SaveService.read_document(TEST_PATH)
	eq(read["ok"], true, "主档坏了仍能读出（回退备份）")
	eq(read["source"], "bak", "来源 = 备份档")
	ok((read["warnings"] as Array).size() > 0, "回退时给出告警（不静默降级）")

	var loaded := SaveService.load_state(TEST_PATH)
	eq(loaded["ok"], true, "从备份读档成功")
	ok(loaded["state"] != null, "拿到状态")
	ok(SaveService.has_save(TEST_PATH), "`has_save()` 也认备份")


# ══════════════════════════════════════════════════════════════════════════════
#  S5 版本闸门与迁移
# ══════════════════════════════════════════════════════════════════════════════

func _test_version_gate() -> void:
	print("— S5 版本闸门（16-save.md §5.4）")
	var doc := SaveService.to_dict(_fixture(), FIXED_UNIX)

	doc["schema_version"] = 99
	var r99 := SaveService.decode(doc)
	eq(r99["ok"], false, "未来版本 99 ⇒ 拒绝载入")
	eq(r99["reason"], SaveService.R_UNSUPPORTED_VERSION, "原因码 = `unsupported_version`")

	doc["schema_version"] = 4
	var r4 := SaveService.decode(doc)
	eq(r4["ok"], false, "v4 老档 ⇒ 拒绝载入")
	eq(r4["reason"], SaveService.R_UNSUPPORTED_VERSION, "原因码 = `unsupported_version`（不静默降级）")
	ok(String(r4["detail"]).contains("4"), "报错里带上实际版本号")


func _test_migrate_v5_to_v6() -> void:
	print("— S5b v5 → v6 迁移（devices 加 level + resources 回填）")
	var doc := SaveService.to_dict(_fixture(), FIXED_UNIX)
	doc["schema_version"] = 5
	var prog: Dictionary = doc["progression"]
	prog["devices"] = [String(DeviceConstants.STARTING_DEVICE_ID)]   # v5 形态：纯 id 字符串
	prog.erase("resources")                                          # v5 没有这个键

	var m := SaveService.migrate(doc)
	eq(SaveService.migrate_v5_to_v6(doc)["ok"], true,
		"`migrate_v5_to_v6()` 可直接调用（10 §7.4 的命名约定）")
	eq(m["ok"], true, "迁移成功")
	eq(int((m["doc"] as Dictionary)["schema_version"]), SaveService.SCHEMA_VERSION, "版本升到 6")
	var mp: Dictionary = (m["doc"] as Dictionary)["progression"]
	var devs: Array = mp["devices"]
	eq(devs.size(), 1, "设备数不变（不丢设备）")
	eq(String((devs[0] as Dictionary)["id"]), String(DeviceConstants.STARTING_DEVICE_ID),
		"设备 id 逐位不变")
	eq(int((devs[0] as Dictionary)["level"]), 1, "旧档设备回填 `level = 1`（不凭空升级）")
	eq(int((mp["resources"] as Dictionary)[String(ItemConstants.CURRENCY_GEM)]),
		ItemConstants.INIT_GEM, "原石按**开局初始值**回填（不是 0——0 会让老档开不了盒）")
	eq(int((mp["resources"] as Dictionary)[String(ItemConstants.CURRENCY_GOLD)]),
		ItemConstants.INIT_GOLD, "金币按开局初始值回填（0 会让老档装不了模块）")
	ok((m["warnings"] as Array).size() >= 2, "迁移给出两条告警（改形态 + 回填）")

	# 迁移结果必须能解码（否则"迁移成功"没有意义）
	eq(SaveService.decode(m["doc"])["ok"], true, "迁移结果可解码")

	# 幂等：对已是 v6 的档再迁移零变化
	var again := SaveService.migrate((m["doc"] as Dictionary).duplicate(true))
	eq(JSON.stringify(again["doc"], "", true), JSON.stringify(m["doc"], "", true),
		"对已是 v6 的档再迁移 ⇒ 零变化（幂等）")


# ══════════════════════════════════════════════════════════════════════════════
#  S6 设备规则
# ══════════════════════════════════════════════════════════════════════════════

func _test_devices_rules() -> void:
	print("— S6 设备规则（缺键补发 / 空数组拒绝 / 等级越界拒绝）")
	var doc := SaveService.to_dict(_fixture(), FIXED_UNIX)
	var prog: Dictionary = doc["progression"]

	# ① 缺键 ⇒ 补发开局那台（属迁移）
	prog.erase("devices")
	var missing := SaveService.decode(doc)
	eq(missing["ok"], true, "缺 `devices` 键 ⇒ 载入成功（补发开局那台）")
	eq((missing["state"] as GameState).devices.size(), 1, "补发后恰好一台")
	eq((missing["state"] as GameState).devices[0].device_id, DeviceConstants.STARTING_DEVICE_ID,
		"补发的就是开局那台")
	eq((missing["state"] as GameState).devices[0].level, 1, "补发的那台是 1 级")
	ok((missing["warnings"] as Array).size() > 0, "补发给出告警（属迁移，不静默）")

	# ② 空数组 ⇒ 拒绝（非法态：设备只增不减）
	var doc2 := SaveService.to_dict(_fixture(), FIXED_UNIX)
	(doc2["progression"] as Dictionary)["devices"] = []
	var empty := SaveService.decode(doc2)
	eq(empty["ok"], false, "`devices = []` ⇒ 拒绝载入（非法态，不静默补发）")
	eq(empty["reason"], SaveService.R_BAD_DEVICE, "原因码 = `bad_device`")

	# ③ 等级越界 ⇒ 拒绝（不静默截断、不当成 1 级）
	var doc3 := SaveService.to_dict(_fixture(), FIXED_UNIX)
	((doc3["progression"] as Dictionary)["devices"] as Array)[0] = {
		"id": String(DeviceConstants.STARTING_DEVICE_ID), "level": 99,
	}
	var bad_level := SaveService.decode(doc3)
	eq(bad_level["ok"], false, "`level = 99` ⇒ 拒绝载入")
	eq(bad_level["reason"], SaveService.R_BAD_DEVICE, "原因码 = `bad_device`")

	# ④ 未注册的设备 id ⇒ 拒绝
	var doc4 := SaveService.to_dict(_fixture(), FIXED_UNIX)
	((doc4["progression"] as Dictionary)["devices"] as Array)[0] = {"id": "no_such_device", "level": 1}
	eq(SaveService.decode(doc4)["reason"], SaveService.R_BAD_DEVICE, "未注册的设备 id ⇒ 拒绝")


# ══════════════════════════════════════════════════════════════════════════════
#  S7 开箱日志规则
# ══════════════════════════════════════════════════════════════════════════════

func _test_draw_log_rules() -> void:
	print("— S7 开箱日志规则（键集 / box_id 不变量 / 兑现才写）")
	var doc := SaveService.to_dict(_fixture(), FIXED_UNIX)
	var entry: Dictionary = (doc["draw_log"] as Array)[0]
	var keys: Array = entry.keys()
	keys.sort()
	eq(keys, ["box_id", "is_void", "item_id", "pool_snapshot", "quality", "seed"],
		"日志条目恰好 6 键（v0.61 起没有 `series_id`）")
	eq((entry["pool_snapshot"] as Dictionary).size(), 4, "快照恰好 4 键")

	# ① `box_id` 与快照里的不一致 ⇒ 拒绝
	var doc2 := SaveService.to_dict(_fixture(), FIXED_UNIX)
	((doc2["draw_log"] as Array)[0] as Dictionary)["box_id"] = "另一个盒子"
	var bad := SaveService.decode(doc2)
	eq(bad["ok"], false, "条目级 `box_id` ≠ `pool_snapshot.box_id` ⇒ 拒绝载入")
	eq(bad["reason"], SaveService.R_BAD_LOG, "原因码 = `bad_log`")

	# ② 多一个键 ⇒ 拒绝（键集必须逐字相同）
	var doc3 := SaveService.to_dict(_fixture(), FIXED_UNIX)
	((doc3["draw_log"] as Array)[0] as Dictionary)["seq"] = 1
	eq(SaveService.decode(doc3)["reason"], SaveService.R_BAD_LOG, "多一个 `seq` 键 ⇒ 拒绝")

	# ③ 快照缺 `void_mass_bp` ⇒ 拒绝（否则 `void` 抽不出来）
	var doc4 := SaveService.to_dict(_fixture(), FIXED_UNIX)
	(((doc4["draw_log"] as Array)[0] as Dictionary)["pool_snapshot"] as Dictionary).erase("void_mass_bp")
	eq(SaveService.decode(doc4)["reason"], SaveService.R_BAD_LOG, "快照缺 `void_mass_bp` ⇒ 拒绝")

	# ④ 没有 `draw_log` 键 ⇒ 视为空日志（老档 / 手写档可接受）
	var doc5 := SaveService.to_dict(_fixture(), FIXED_UNIX)
	doc5.erase("draw_log")
	eq(SaveService.decode(doc5)["ok"], true, "缺 `draw_log` 键 ⇒ 视为空日志")


func _test_redeem_writes_draw_log() -> void:
	print("— S7b 兑现才写日志（失败路径一条都不写）")
	var st := _fixture()
	var box: Box = st.pending_boxes[0]
	var before := st.draw_log.size()
	var r := GachaService.redeem(st, box, 0, 12345)
	eq(r.ok, true, "夹具兑现成功（gem_cost = 0）")
	eq(st.draw_log.size(), before + 1, "成功兑现 ⇒ 日志 +1")
	var e: Dictionary = st.draw_log[st.draw_log.size() - 1]
	eq(String(e["box_id"]), box.box_id, "日志条目带本次盒子的 `box_id`")
	eq(int(e["seed"]), 12345, "日志条目带本次 `seed`（可复现）")
	eq((e["pool_snapshot"] as Dictionary).size(), 4, "快照恰好 4 键")

	var before2 := st.draw_log.size()
	var bad := GachaService.redeem(st, Box.new(), 0)
	eq(bad.ok, false, "不存在的盒子 ⇒ 拒绝")
	eq(st.draw_log.size(), before2, "失败路径**不写日志**")


# ══════════════════════════════════════════════════════════════════════════════
#  S8 写档自检 / S9 失败不半应用 / S10 增删档
# ══════════════════════════════════════════════════════════════════════════════

func _test_save_refuses_invalid_state() -> void:
	print("— S8 写档自检（不写读不回来的档）")
	SaveService.delete_save(TEST_PATH)
	var bare := GameState.new()          # 没有设备 = 读回必被拒
	var res := SaveService.save(bare, TEST_PATH, FIXED_UNIX)
	eq(res["ok"], false, "没有设备的局 ⇒ 拒绝写档")
	eq(res["reason"], SaveService.R_BAD_DEVICE, "原因码 = `bad_device`")
	ok(not FileAccess.file_exists(TEST_PATH), "拒绝时**没有**留下主档")

	eq(SaveService.save(null, TEST_PATH, FIXED_UNIX)["reason"], SaveService.R_NO_SESSION,
		"没有进行中的一局 ⇒ `no_session`（不写空档冲掉玩家的旧档）")


func _test_failed_load_does_not_touch_state() -> void:
	print("— S9 坏档载入不半应用")
	SaveService.delete_save(TEST_PATH)
	var st := _fixture()
	GameSession.state = st
	var before := _fingerprint(st)

	var doc := SaveService.to_dict(st, FIXED_UNIX)
	(doc["progression"] as Dictionary)["devices"] = []      # 非法态
	var f := FileAccess.open(TEST_PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify(doc, "", true))
	f.close()

	var res := SaveService.load_state(TEST_PATH)
	eq(res["ok"], false, "坏档 ⇒ 载入失败")
	eq(res["reason"], SaveService.R_BAD_DEVICE, "原因码 = `bad_device`")
	eq(_fingerprint(st), before, "**失败载入不改任何状态**（不半应用）")
	eq(GameSession.state, st, "当前这一局没被替换")

	# 备份里没有好档 ⇒ `has_save()` 也不认它（不会让「继续」变可点、点下去才发现读不了）
	ok(not SaveService.has_save(TEST_PATH), "坏档不被 `has_save()` 认（结构自检不过）")


func _test_reject_bad_inventory() -> void:
	print("— S11 实例清单校验（身份 / 物品必须可解析）")
	# ① 空 instance_id ⇒ 拒绝（它是幂等键）
	var doc := SaveService.to_dict(_fixture(), FIXED_UNIX)
	(((doc["inventory"] as Dictionary)["instances"] as Array)[0] as Dictionary)["instance_id"] = ""
	eq(SaveService.decode(doc)["reason"], SaveService.R_BAD_STATE, "空 `instance_id` ⇒ 拒绝")

	# ② instance_id 重复 ⇒ 拒绝
	var doc2 := SaveService.to_dict(_fixture(), FIXED_UNIX)
	var insts: Array = (doc2["inventory"] as Dictionary)["instances"]
	(insts[1] as Dictionary)["instance_id"] = String((insts[0] as Dictionary)["instance_id"])
	eq(SaveService.decode(doc2)["reason"], SaveService.R_BAD_STATE, "`instance_id` 重复 ⇒ 拒绝")

	# ③ item_id 未注册 ⇒ 拒绝（不静默留一件"看不见、用不了"的东西）
	var doc3 := SaveService.to_dict(_fixture(), FIXED_UNIX)
	(((doc3["inventory"] as Dictionary)["instances"] as Array)[0] as Dictionary)["item_id"] = "no_such_item"
	eq(SaveService.decode(doc3)["reason"], SaveService.R_BAD_STATE, "`item_id` 未注册 ⇒ 拒绝")

	# ④ `draw_index` 为负 ⇒ 拒绝（是损坏，不静默归零）
	var doc4 := SaveService.to_dict(_fixture(), FIXED_UNIX)
	doc4["draw_index"] = -1
	eq(SaveService.decode(doc4)["reason"], SaveService.R_BAD_STATE, "`draw_index` 为负 ⇒ 拒绝")

	# ⑤ 容量 / 间数越界 ⇒ 拒绝（不静默截断）
	var doc5 := SaveService.to_dict(_fixture(), FIXED_UNIX)
	(doc5["inventory"] as Dictionary)["warehouse_capacity"] = 0
	eq(SaveService.decode(doc5)["reason"], SaveService.R_BAD_STATE, "`warehouse_capacity = 0` ⇒ 拒绝")
	var doc6 := SaveService.to_dict(_fixture(), FIXED_UNIX)
	(doc6["inventory"] as Dictionary)["warehouses_rented"] = WarehouseService.MAX_WAREHOUSES + 1
	eq(SaveService.decode(doc6)["reason"], SaveService.R_BAD_STATE, "仓库间数越界 ⇒ 拒绝")


func _test_has_save_and_delete() -> void:
	print("— S10 `has_save` / `delete_save`")
	SaveService.delete_save(TEST_PATH)
	ok(not SaveService.has_save(TEST_PATH), "无档 ⇒ `has_save()` = false")
	eq(SaveService.save(_fixture(), TEST_PATH, FIXED_UNIX)["ok"], true, "写档")
	ok(SaveService.has_save(TEST_PATH), "写档后 `has_save()` = true")
	SaveService.delete_save(TEST_PATH)
	ok(not SaveService.has_save(TEST_PATH), "删档后 `has_save()` = false")
	ok(not FileAccess.file_exists(TEST_PATH), "主档已删")
	ok(not FileAccess.file_exists(TEST_PATH + ".bak"), "备份也已删")
