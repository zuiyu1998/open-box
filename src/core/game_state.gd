## 全局游戏状态（01-gacha.md §4.3 / §4.4）。
##
## 本类目前**只承载 01 拥有的两项**，与 02 的账本（`ItemService` 是 autoload 单例）分开：
##   · `pending_boxes` —— 已获得、未兑现的盲盒清单（**每个盒子各带自己的 `item_pool` 与 `modules`**）
##   · `draw_index`    —— **全局单调递增**的兑现序号
##
## ★ `draw_index` **必须全局递增**（跨批次 / 跨套系 / 跨存档载入均不重置）：若每批从 0 开始，
##   两批不同盒子的实例会拿到相同 `draw_index`，溯源与回放就会串。
##   **它与已删除的保底计数器毫无关系**——它不是概率状态，只是**兑现序号 / 幂等锚点**。
##
## [!] **存档格式归 10**（`10-progression.md`）：本类只提供 `snapshot()` / `restore()` 两个
##     最小心跳接口供测试与将来的存档层调用，**不定义 save.json 的封装**。
class_name GameState
extends RefCounted

var pending_boxes: Array[Box] = []
var draw_index: int = 0

## **开箱日志**（核心 §14.2.7）：每次成功兑现追加一条，**只增不减、顺序即下标**。
##
## 条目由 `GachaService.draw_log_entry()` 产出（恰好 6 键：
## `box_id` / `seed` / `pool_snapshot` / `item_id` / `quality` / `is_void`），
## 回答"历史上开过什么、当时的池子是什么样"——**实例列表回答"我现在有什么"**，
## 两者分工见 `10-progression.md` §4.2。
##
## ★ **它是审计账，不是派生值**：`pool_snapshot` 是兑现那一刻的冻结副本，
##   盒子被摧毁后这份结果再也算不出来 ⇒ **必须入档**（落盘归 10 / `SaveService`）。
## ★ v0.61 起套系已删除，日志里**没有 `series_id`**（`box_id` 已能定位那个盒子）。
var draw_log: Array[Dictionary] = []

## **v0.14 立、v0.18 改形态：玩家持有的设备**（设备是**开盒**与**装模块**的硬门槛）。
##
## ★★ **v0.18 / v0.19：每台 = `Device { device_id, level }`**（设备带**等级**）。
##   **存档条目形态随之变化** ⇒ v5 → v6 迁移（旧字符串条目回填 `level = 1`），
##   见 `10-progression.md` §7.4 第 11 条。**必须入档**：读档若把设备丢了，
##   玩家会被永久锁死（两条消耗入口会全部拒绝）。
## ★ **本类只持有事实**；**判定与计价都在 `DeviceService`**
##   （`has_device()` 镶嵌侧 / `can_open(state, box)` 开盒侧）——**不在这里做第二套判断**。
var devices: Array[Device] = []


func add_box(box: Box) -> void:
	if box != null:
		pending_boxes.append(box)


func find_box(box_id: String) -> Box:
	for b in pending_boxes:
		if b.box_id == box_id:
			return b
	return null


func has_box(box_id: String) -> bool:
	return find_box(box_id) != null


## ★ v0.26：**盲盒与物品一样有位置**——仓库里的盒子可配置 / 兑现，邮件里的不可用。
## 这两个查询是**只读派生**（不改任何状态、不建第二份清单）。
func boxes_in(loc: StringName) -> Array[Box]:
	var out: Array[Box] = []
	for b in pending_boxes:
		if b.location == loc:
			out.append(b)
	return out


## 邮件里的盒子，按 `(acquired_tick 升序, box_id 字典序)`——与物品领取同一顺序（§5.5 同序）。
func mail_boxes() -> Array[Box]:
	var out := boxes_in(ItemConstants.LOC_MAIL)
	out.sort_custom(func(a: Box, b: Box) -> bool:
		if a.acquired_tick != b.acquired_tick:
			return a.acquired_tick < b.acquired_tick
		return a.box_id < b.box_id)
	return out


## **v0.14：归零即移除（含镶嵌导致）——盒子离开清单的唯一原因就是"使用次数归零"。**
## 本方法把盒子连同它的 `item_pool` 与 `modules` 一起移除、**不再存在**。
## 两条导致归零的路径**共用** `spend_use()`：**装模块**（`PoolBuff.apply_module()`）与**兑现**
## （`GachaService.redeem()`）。**不存在"用尽才消耗"的缓冲**：镶嵌把次数扣到 0 时立即移除，
## 哪怕这个盒子从未被兑现过（那是**合法路径**，不做防御性拦截）。
## ★ v0.26：盒子被摧毁 ⇒ **释放它占的仓库容量**（盲盒与物品共用同一份容量账）。
##   释放动作放在这里，是因为 `remove_box()` 是**盒子离开清单的唯一出口**——
##   在这里做，就不会出现"销毁了却没还空间"的第二条路径。
func remove_box(box_id: String) -> bool:
	for i in pending_boxes.size():
		if pending_boxes[i].box_id == box_id:
			var b := pending_boxes[i]
			pending_boxes.remove_at(i)
			if b.location == ItemConstants.LOC_WAREHOUSE:
				WarehouseService.release_box(b.size)
			return true
	return false


## **v0.14：消耗一次使用 + 归零即摧毁。**
##
## 两个消耗点**共用同一个计数器**：`PoolBuff.apply_module()`（装模块）与 `GachaService.redeem()`（兑现）。
## 返回**是否因此被摧毁**（`uses_remaining` 归零 ⇒ 从 `pending_boxes` 移除，连同该盒自己的
## `item_pool` 与 `modules`）。
##
## ★ **摧毁是合法路径**：哪怕一次都没兑现过，装模块把次数扣到 0 也照样摧毁——
##   这里**不做**任何防御性拦截（不要求"先兑现"、不在归零前拒绝镶嵌）。
## ★ 调用方必须保证：**只有在这一步之前的全部失败路径都已排除**之后才调用它
##   （"失败一律不扣次数"）。
func spend_use(box: Box) -> bool:
	if box == null:
		return false
	if not box.consume_one_use():
		return false
	if box.is_exhausted():
		remove_box(box.box_id)
		return true
	return false


## 下一枚兑现序号（**先自增、再使用**，从 1 开始）。
func next_draw_index() -> int:
	draw_index += 1
	return draw_index


func box_count() -> int:
	return pending_boxes.size()


## **v0.14：清单里还剩多少次使用**（Σ `uses_remaining`）。
## 它才是"还能开几次"的那个数——**盒子数不再等于可开次数**（一次兑现 = 一次使用）。
func total_remaining_uses() -> int:
	var t := 0
	for b in pending_boxes:
		t += maxi(b.uses_remaining, 0)
	return t


# ══════════════════════════════════════════════════════════════════════════════
#  设备（v0.14 硬门槛；v0.17 三个动作的入口归 04；v0.18 带等级与资源；v0.19 镶嵌花金币）
# ══════════════════════════════════════════════════════════════════════════════

## **新游戏初始化**：**开局送一台基础装置（等级 1）＋ 一笔原石 ＋ 一笔金币**。
##
## ★ 为什么三样都必须发（`04-device.md` §1.1 / §1.2；核心 §16.13 / §16.14）：
##   · **设备**：它是硬门槛，而**装置没有第二个来源**（制造已删除）⇒ 不发就**永远是 0 台**；
##   · **原石**：开盒要付它，而它的来源是任务（任务又要先开盒产出物品）⇒ 不发就**开不了第一个盒子**；
##   · **金币**：镶嵌要付它 ⇒ 不发就**装不了第一个模块**（中心机制的第一次体验被闸门挡住）。
##
## ★ **数额来自内容配置的同一处来源**（`ItemConstants.INIT_*`）——**迁移回填也必须读它**
##   （`10-progression.md` §7.4 第 11 条），**不得在两处各写一个数**。
static func new_game() -> GameState:
	var st := GameState.new()
	DeviceCatalog.ensure_default_content()
	st.grant_device(DeviceConstants.STARTING_DEVICE_ID)
	ItemService.grant_currency(
		ItemConstants.CURRENCY_GEM, ItemConstants.INIT_GEM, ItemConstants.CURRENCY_SOURCE_INIT
	)
	ItemService.grant_currency(
		ItemConstants.CURRENCY_GOLD, ItemConstants.INIT_GOLD, ItemConstants.CURRENCY_SOURCE_INIT
	)
	return st


## 发放一台设备（**只有"初始化 / 缺键补发"这一个调用方**——不是"设备库存"的意思）。
## 设备**不会被消耗、也不会损耗**（D21 已裁决）⇒ 这个列表**只增不减**。
func grant_device(device_id: StringName, level: int = 1) -> void:
	if device_id != &"":
		devices.append(Device.make(device_id, level))


func device_count() -> int:
	return devices.size()


## **"是否有设备"的判定**（v0.14 裁决：**没有设备 ⇒ 既不能开盒也不能装模块**）。
##
## **② 已裁决：设备不会被消耗、也不会损耗。**（用户原话"设备不会被消耗"）
##   ⇒ 本函数是**纯只读**判定；"扣设备"这件事**不存在**，因此它也不需要进 `spend_use()` 的事务。
##   ★ **为什么这条要紧**：如果设备会被消耗，**开局送的那一台用完就会回到"永远 0 台"**
##     （无设备 ⇒ 两条入口全拒）——所以"**设备耐用**"是"**开局送一台**"这个解法的
##     **前提条件**，不是附加细节。
##
## **① 最简默认（★ 可回滚）**：**一台设备是通用耐用工具——不绑定盒子、不限制次数**。
##   ⇒ 本函数**无参**。
##   ★ **v0.18：开盒侧还需要"等级够不够"** ⇒ 那一份判定是 **`DeviceService.can_open(state, box)`**
##     （**带盒子**——D21 预写的回滚点被"等级门控"触发）。**两份判定同一份数据、同一处实现**
##     （`DeviceService`），本函数只是它下面的**同一份事实**（"持有集合非空"），
##     `01` 的两条入口调它做兜底。
func has_device() -> bool:
	return not devices.is_empty()


# ══════════════════════════════════════════════════════════════════════════════
#  载入路径（v0.14「缺键补齐」的唯一落点）
# ══════════════════════════════════════════════════════════════════════════════

## 从落盘字典载入一个盒子 —— **v0.14「缺 `uses_remaining` 键 ⇒ 按品质补齐」的唯一落点**。
##
## ★ **为什么补齐放在这一层**：补齐需要"这个盒子的品质"，
##   而 `Box.from_dict()` 只接受一个值、不做策略（v0.61：品质已在档里，直接读即可）——
##   那是**载入层**的能力。**`Box` 不该依赖注册表**，所以策略在这里、`Box.from_dict()`
##   只接受一个"缺键时用几"的值。
##
## ★ **只有缺键才补**：字典里**没有** `uses_remaining` ⇒ 取
##   按盒子自带品质取默认值（`ItemConstants.box_uses()`：品质 1–4 → 10/15/20/25）。
##   **不是取 0**：`0` 在新语义下等于"归零 ⇒ 摧毁"，取 0 会让一份 v0.14 之前的存档
##   **把所有盒子一次性摧毁**。
## ★ **键存在时一律用档里的值**（哪怕它是 `0`——那是"这个盒子已经用尽"，是合法状态）。
## ★ `schema_version` **不动**（仍是 v5）：这是"新增字段 + 载入补齐"，不是格式变更。
##
## ★ v0.86：`restore_occupancy = false` 时**不碰** `WarehouseService` 的盲盒占位账——
##   供 `SaveService.decode()` 用：解码阶段必须**纯**（坏档不能污染当前这一局的占位），
##   占位由 `SaveService.commit()` 统一重建。默认 `true` ⇒ 旧调用方行为不变。
static func box_from_dict(d: Dictionary, restore_occupancy: bool = true) -> Box:
	var backfill := 0
	if not d.has("uses_remaining"):
		# ★ v0.61：品质就在盒子档里 ⇒ 不再问注册表（套系已删除）
		backfill = ItemConstants.box_uses(int(d.get("quality", 1)))
	var b := Box.from_dict(d, backfill)
	if b != null and restore_occupancy and b.location == ItemConstants.LOC_WAREHOUSE:
		# ★ v0.26：读档时**按存档里的位置重建仓库占位**（不重新判定落位——位置是既成事实；
		#   重新判定会把"仓库里的盒子"按当前容量重新分配，等于篡改存档）。
		# ★ v0.85：还到它**原来那间**仓库
		WarehouseService.restore_box_occupancy(b.size, b.warehouse_id)
	return b
