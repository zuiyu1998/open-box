# 16 · 存档系统（★ v0.86 新增；**实现层**）

- 上游：`../core-design.md` ／ `README.md` ／ **`10-progression.md` §4 / §7.4（存档格式与版本迁移的权威）**
- 依赖系统：**02**（实例 / 位置段 / 容量 / 计数器 / 余额的 `to_save_dict()`）、**01**（`Box.to_dict()` / `draw_log_entry()`）、**04**（`Device.to_dict()`）、**12**（位置段、盲盒占位重建）、**13 / 14 / 15**（各自的 `to_save_dict()`）、**11**（`GameSession` 是调用入口）
- 被依赖：**11**（菜单「继续 / 存档」）、**08**（提示文案）
- 定位：**把"这一局"写成一份 JSON 文件，并能安全读回**。它**不拥有任何游戏数据**——只回答"放在哪、什么顺序、怎么写才不丢"。

> **本文与 `10-progression.md` 的分工（必须先读这一句）**
> **10 拥有存档的"格式设计"**（哪些字段、什么语义、为什么必须落盘、版本号与迁移步骤）。
> **本文记录"已实现成什么样"**（as-built）：实际键集、文件与原子写、载入顺序、失败语义、
> 与 10 的设计稿**已发生的偏离**（套系删除、资源落点、新增块）。
> **两者冲突时**：**格式语义以 10 为准、代码事实以本文为准**——发现偏离必须**先改 10、再改本文**，
> 不允许只改一处（`README.md` §2 的引用纪律）。

---

## 1. 这个系统负责什么

1. **信封（envelope）**：把 `GameState`（01 / 04 / 10）+ 02 + 13 / 14 / 15 的 `to_save_dict()` 组装成一份文档，含 `schema_version` 与 `saved_at_unix`。
2. **文件与原子写**：`user://save.json`（主档）+ `user://save.bak`（上一份）+ `user://save.json.tmp`（临时档）。写盘顺序 = 写临时档 → 备份旧主档 → 删旧主档 → 临时档改名为主档。
3. **读档与回退**：主档优先；**主档缺失 / 损坏 ⇒ 自动回退到备份**（并给出告警，不静默）。
4. **版本与迁移**：当前 `schema_version = 6`；**v5 → v6** 有实现；**v1–v4 拒绝载入**（理由见 §5.4）。
5. **载入的两段式**：`decode()`（**纯**：不碰全局，全部校验）→ `commit()`（**唯一**的全局写入）。
6. **失败语义**：一切失败返回 `{ok: false, reason, detail}`，原因码有唯一取值域（§4.3），UI 只翻译原因码。
7. **写档自检**：写盘前检查"这份档读得回来吗"（没有设备 / 盒子池子为空 / 日志块不是数组 ⇒ **拒绝写**）。
8. **会话入口**：`GameSession.save()` / `load()` / `has_save()` 三个薄方法（11 只认这三个）。

## 2. 不负责什么（边界）

| 不负责 | 归谁 |
|---|---|
| **存档格式的设计**（某字段为什么必须落盘、版本号数值、迁移步骤） | **`10-progression.md`** §4 / §7.4。本系统只是它的执行者 |
| 各系统**数据形状**（实例 / 位置 / 盒子 / 设备 / 上架清单 / 公司 / 干员） | 02 / 12 / 01 / 04 / 13 / 14 / 15 各自的 `to_save_dict()`。本系统**不解释**字段含义，只做**搬移与校验** |
| **池子的当前权重**（`weights_bp` / `void_mass_bp` / `probs`） | **不入档**：载入后由 `PoolService` 逐盒重建（10 §5 第 18 条） |
| `count_index` / `warehouse_used` / `box_used` 等**派生账** | 不入档：载入后由 02 / 12 重建（`ItemService.rebuild_all()` / `SaveService.commit()` 里的占位重建） |
| 菜单的**视觉规格**（按钮、状态行长什么样） | 08（`08-ui-panels.md`）；本系统只给"该显示什么字" |
| **流程节点**（什么时候进游戏场景） | 11（`FlowService`）；本系统不碰 `current` |
| **自动存档的时机** | **未接**（§11 Q1）——本轮只有"玩家按存档"这一条写入路径 |
| 压缩 / 加密 / 云存档 / 多档位 | §11 Q3（未做） |

## 3. 核心概念与术语

| 中文名 | 代码名 | 说明 |
|---|---|---|
| 存档文档 / 信封 | `doc` | 顶层恰好 10 键的 JSON 对象（§4.1） |
| 主档 | `SAVE_PATH` = `user://save.json` | 玩家读到的就是它 |
| 备份档 | `BACKUP_PATH` = `user://save.bak` | 写主档前的那一份；主档坏了靠它兜底 |
| 临时档 | `TMP_PATH` = `user://save.json.tmp` | 先写它，成功后才改名成主档（避免半写损坏） |
| 解码 | `decode(doc)` | **纯函数**：校验 + 迁移 + 组装一个**新的** `GameState`；不碰全局 |
| 提交 | `commit(decoded)` | **唯一**把解码结果写进 02 / 12 / 13 / 14 / 15 的地方 |
| 结构自检 | `_validate_for_save(doc)` | 写档前的"必坏三情形"检查（§5.9） |
| 原因码 | `R_*` | 失败的唯一取值域（§4.3）；`reason_text()` 翻成玩家可读文案 |
| 状态指纹 | `_fingerprint()`（测试内） | 把"这一局有什么"压成可逐字比较的 JSON，用于"往返逐项相等"的断言 |

## 4. 数据结构

### 4.1 as-built 存档示例（`user://save.json`）

键序 = **字母序**（`JSON.stringify(doc, "", true)`，canonical）。示例省略了大部分数组元素（`…`），
但**键集与嵌套形状是逐字的**：

```json
{
  "company": {
    "last_production_unix": 1730000000, "level": 3, "route_id": "standard",
    "stock": [ { "produced_at": 1730000000, "quality": 2 }, … ]
  },
  "draw_index": 7,
  "draw_log": [
    { "box_id": "…", "is_void": false, "item_id": "home_q1", "quality": 1, "seed": 918273645,
      "pool_snapshot": { "box_id": "…", "revision": 3, "void_mass_bp": 0,
                         "weights_bp": { "home_q1": 4000, "home_q2": 3000, "home_q3": 3000 } } }
  ],
  "inventory": {
    "instances": [
      { "acquired_at": 1730000000, "instance_id": "…", "item_id": "home_q1",
        "serial": 1, "source": { "box_seed": 42, "draw_index": 1, "kind": "gacha", "quality": 2 },
        "warehouse_id": 1 }
    ],
    "locations": { "…": "warehouse", "…": "mail" },
    "serial_counters": { "home_q1": 1 },
    "total_consumed": 0, "total_granted": 3,
    "warehouse_capacity": 1008, "warehouses_rented": 2
  },
  "market": {
    "box_listings": [ { …Box.to_dict()… } ],
    "listings": [ { "item_id": "home_q2", "price": 120, "qty": 1 }, … ],
    "module_listings": [ { "module_id": "mod_ban_home_q1", "price": 200, "qty": 1 }, … ],
    "refreshed_at_unix": 1730000000
  },
  "operator": { "active": false, "level": 2, "route_id": "precision" },
  "pending_boxes": [
    { "acquired_tick": 55430012, "box_id": "…", "gem_cost": 40,
      "item_pool": { "box_id": "…", "item_states": {}, "pool_item_ids": ["home_q1", "home_q2", "home_q3"],
                     "regular_count": 3, "revision": 3, "socket_count": 3 },
      "location": "warehouse",
      "modules": [ { "index": 0, "module_id": "mod_test", "quality": 2, "socketed_at": 1730000000 } ],
      "quality": 2, "size": 1, "source": "task_a", "uses_remaining": 10, "warehouse_id": 1 }
  ],
  "progression": {
    "devices": [ { "id": "dev_basic_q1", "level": 2 } ],
    "resources": { "gem": 1234, "gold": 567 }
  },
  "saved_at_unix": 1730000000,
  "schema_version": 6
}
```

### 4.2 三处必须记牢的形状

| 块 | 形状（逐字） | 谁产出 |
|---|---|---|
| `draw_log[]` | **恰好 6 键**：`box_id` / `seed` / `pool_snapshot` / `item_id` / `quality` / `is_void`；`pool_snapshot` **恰好 4 键**：`box_id` / `revision` / `void_mass_bp` / `weights_bp` | 01 的 `GachaService.draw_log_entry()` |
| `pending_boxes[]` | 盒子 11 键（`box_id` / `quality` / `gem_cost` / `source` / `acquired_tick` / `uses_remaining` / `location` / `size` / `warehouse_id` / `item_pool` / `modules`）；`item_pool` 6 键、`modules` 是**稀疏序列**（空位不写、`index` 必须落盘） | 01 的 `Box.to_dict()` |
| `progression` | `devices` = `[{ "id", "level" }]`；`resources` = `{ "<currency_id>": int }`（**0 余额不落键**） | 10 / 02（本系统只搬移） |

**不变量（读档时强制校验，不成立即拒绝整档）**：

- `draw_log[i].box_id == draw_log[i].pool_snapshot.box_id`（逐字相等）；
- 实例的 `instance_id` **非空且唯一**（它是幂等键）、`item_id` **必须已注册**（否则读进来是一件"看不见、用不了"的东西）；
- `devices` **非空**、每个 `level ∈ [1, 该 DeviceDef 的等级数]`、`device_id` 已注册；
- `draw_index ≥ 0`；
- 资源余额 **恒 ≥ 0**、币种**已注册**；
- `warehouses_rented ∈ [1, WarehouseService.MAX_WAREHOUSES]`、`warehouse_capacity ≥ 1`；
- 每个盒子都能被 `GameState.box_from_dict()` 还原（缺 `pool_item_ids` ⇒ 拒绝，不造空池）。

### 4.3 原因码（失败的唯一取值域）

| 码 | 含义 | 典型来源 |
|---|---|---|
| `no_session` | 没有进行中的一局 | `GameSession.save()` 在菜单直接按「存档」 |
| `no_file` | 主档与备份都不在 | 首次启动按「继续」 |
| `read_failed` | 打不开 / 读不出（权限、锁） | 文件被占用 |
| `bad_json` | 不是合法 JSON 对象 | 手改档 / 磁盘损坏 |
| `bad_envelope` | 顶层块缺失（`inventory` / `pending_boxes` / `progression`） | 旧档 / 手改档 |
| `unsupported_version` | 版本不在 `[5, 6]` | v4 老档、未来版本 |
| `bad_state` | 数值非法（容量 < 1、间数越界、负余额、未注册币种） | 手改档 |
| `bad_box` | 盒子无法还原 | 池内物品全部下线 / 缺 `pool_item_ids` |
| `bad_device` | 设备清单非法（空数组 / 未注册 id / 等级越界 / 缺键且补发失败） | 手改档 |
| `bad_log` | 日志键集不符 / `box_id` 不变量不成立 | 手改档 |
| `write_failed` | 写临时档 / 改名失败 | 磁盘满、权限 |

### 4.4 与 `10-progression.md` §4.1 的**已知偏离**（必须登记，不许悄悄改）

| # | 10 的写法 | 已实现的写法 | 原因 |
|---|---|---|---|
| 1 | 盒子 `item_pool` 只存**基础池引用**（`series_id` 解 `SeriesDef`） | `item_pool.pool_item_ids` **整份落盘** | **v0.61 删除套系**：没有模板可解，池子只能随盒子存（10 §7.4 第 14 条已同步） |
| 2 | `progression.resources` | 02 的 `to_save_dict()` 里叫 `currencies` ⇒ 本系统**搬一次**（写档取出、读档注回），**只保留一处** | 资源余额的写入方是 02（`ItemService`），落点由 10 指定 |
| 3 | `draw_log` 7 键（含 `series_id`） | **6 键**（无 `series_id`） | 套系删除后 `series_id` 无值可填；`box_id` 已能定位盒子 |
| 4 | 顶层无 `market` / `company` / `operator` | **三个顶层块** | 13 / 14 / 15 是 v0.38–v0.40 新增，10 的示例早于它们 |
| 5 | `inventory` 四键 | **七键**（+ `locations` / `warehouse_capacity` / `warehouses_rented`） | 12 接管位置账（B4）、v0.85 仓库租用 |
| 6 | 顶层无 `draw_index` | **有** | 01 的全局兑现序号必须入档，否则读档后序号回退（01 §4.3） |
| 7 | v1–v4 迁移步骤 | **未实现 ⇒ 拒绝载入** | 见 §5.4 |

## 5. 规则

### 5.1 只落"输入"

**派生值一个都不入档**：`count_index` / `mail_count_index` / `warehouse_used` / `box_used` /
池子的 `weights_bp` / `void_mass_bp` / `probs` / `Box.item_pool.base_items` 的派生权重。
载入后重建：`ItemService.rebuild_all()`（索引与占用）、`SaveService.commit()` 里的
`WarehouseService.restore_box_occupancy()`（盲盒占位）、`PoolService.rebuild()`（逐盒池子状态）。

**判据**：如果一个值能由别的字段算出来，它就不该有第二个副本——否则写档路径与重建路径一旦分叉，
就没有依据判定哪个对（10 §5 第 18 条）。

### 5.2 原子写与崩溃窗口

```
写 user://save.json.tmp        ← 失败 ⇒ 直接返回 write_failed（主档一字未动）
备份旧主档 → user://save.bak   ← 失败只告警（旧主档仍在，最坏少一层保险）
删旧主档
临时档改名 → user://save.json  ← 失败 ⇒ 返回 write_failed（备份可读）
```

**唯一的坏窗口**是"删旧主档"与"改名"之间：此时主档不在、备份在 ⇒ `read_document()` 回退到备份。
**这不是原子 rename 的等价物**（Godot 的 `DirAccess.rename_absolute` 在目标存在时不可靠），
所以用"备份 + 回退"把最坏情况从"丢档"降级为"回到上一份"。**已知代价**：崩溃点若恰好落在窗口内，
玩家会丢**最后一次**存档、但不会丢整档。

### 5.3 载入两段式（**先校验、后提交**）

```gdscript
var read := SaveService.read_document(path)   # 主档 → 备份回退
var decoded := SaveService.decode(read.doc)   # 纯：迁移 + 校验 + 组装新 GameState
if decoded.ok:
    SaveService.commit(decoded)               # 唯一的全局写入
```

- **`decode()` 不碰全局**：`GameState.box_from_dict(d, false)` 明确**不重建盲盒占位**（占位留到提交）。
  因此**坏档不会污染当前这一局**——这是"不半应用"的实现方式。
- **`commit()` 的顺序是硬的**：02（实例 / 位置 / 容量 / 余额）→ 清空并重建盲盒占位 → 13 / 14 / 15。
  02 的 `from_save_dict()` 内部会 `reset_locations()` 再灌入位置段，所以 12 必须在 02 之后。
- **`GameSession.state` 不在 `commit()` 里赋值**：那是会话容器的职责（一局只能有一个 `GameState`）。

### 5.4 版本闸门与迁移

| 输入版本 | 处理 |
|---|---|
| `6` | 原样通过 |
| `5` | `migrate_v5_to_v6()`：`devices` 的字符串条目 → `{ id, level: 1 }`；缺 `resources` ⇒ 回填开局那两笔（`ItemConstants.INIT_GEM` / `INIT_GOLD`，与 `GameState.new_game()` **同一处来源**） |
| `1–4` | **拒绝**（`unsupported_version`） |
| `> 6` | **拒绝**（未来版本不猜） |

**为什么 v1–v4 不迁移**：v0.61 删除了套系，旧档的 `series_id` 再也解不出池子；v4 及更早的档还缺
`box_id` / `item_pool` / `modules`。**"看起来能读"的迁移只能靠编造池子**——那会把"档坏了"伪装成
"档正常"，违反全库"载入失败必须报错、不得静默降级"的铁律。**代价**：v4 及更早的档不可继续。
**若将来要接**，必须先有"旧套系内容快照"（内容侧决策），并补 `migrate_v4_to_v5()` 等函数（§11 Q2）。

### 5.5 设备规则（三条，判据不同）

| 情形 | 处置 | 理由 |
|---|---|---|
| **缺 `progression.devices` 键** | **补发开局那台**（`level = 1`），带告警 | 缺键只可能来自"写入该字段之前的档"；补发是唯一能让老档继续玩的动作（属迁移） |
| **键存在但为空数组** | **拒绝载入**（`bad_device`） | 设备只增不减 ⇒ 空清单在当前规则下**不可达**，只可能是损坏 / 手改的档；补发会把坏档伪装成好档 |
| **键存在且非空** | **一律用档里的值**；`level` 越界或 id 未注册 ⇒ **拒绝** | 等级是玩家进度，不静默截断、不当成 1 级 |

### 5.6 开箱日志规则

- **写**：`GachaService.redeem()` 成功之后（事务已成功、寿命已扣）追加一条；**失败路径一条都不写**；
  `void` 同样入账（`is_void = true` + 空 `item_id`），否则"抽到空洞"不可复现、不可对账。
- **读**：键集**恰好 6 键**、快照**恰好 4 键**、`box_id` 逐字相等；任一不成立 ⇒ **拒绝整档**。
- **缺 `draw_log` 键** ⇒ 视为空日志（老档 / 手写档可接受）。

### 5.7 资源规则

- 余额**恒 ≥ 0**、币种**必须已注册**（`ItemCatalog.has_currency()`），否则拒绝；
- **0 余额不落键**（canonical：余额归零即删键，与 02 的 `_apply_currency_delta()` 同口径）；
- 读档**不补发、不重算**——补发只发生在 v5 → v6 迁移里。

### 5.8 容量与间数

`warehouse_capacity ≥ 1`、`warehouses_rented ∈ [1, MAX_WAREHOUSES]`；越界 ⇒ 拒绝（不静默截断）。
**容量是进度解锁物**，读档**只读回原值**、不得按持有量重算（10 §5 第 14 条）。

### 5.9 写档自检（"不写读不回来的档"）

写盘前 `_validate_for_save()` 只查**必坏三情形**（便宜，不重建池子）：

1. `progression.devices` 为空 / 条目缺 `id`、`level` ⇒ 读回必被拒；
2. 盒子缺 `box_id`、缺 `item_pool`、`pool_item_ids` 为空 ⇒ 读回必被拒；
3. `draw_log` 不是数组。

**判据**：写一份读不回来的档，比不写更糟——它会把「继续」点亮，然后把玩家挡在门外。

### 5.10 市场库存的失败例外（**唯一**允许"跳过"的地方）

`market.box_listings` / `module_listings` 还原失败 ⇒ **跳过该条并告警**，不拒绝整档。
**理由**：它们是**市场库存**，不是玩家的持有物（买下才进仓库）。为一条坏的上架记录把整份存档判死，
等于拿玩家的进度去赔市场的库存。**玩家资产**（实例 / 盒子 / 设备 / 余额）的失败路径仍然是"整档拒绝"。

## 6. 参数表

| 参数 | 值 | 🔧 | 说明 |
|---|---|---|---|
| 存档版本 `SCHEMA_VERSION` | **6** | ❌ | 改字段形态 ⇒ +1 并补迁移（10 §7.4） |
| 可迁移最低版本 | **5** | ❌ | 更老的档拒绝（§5.4） |
| 主档 / 备份 / 临时档 | `user://save.json` / `user://save.bak` / `user://save.json.tmp` | ❌ | 10 §6.3 |
| 序列化 | `JSON.stringify(doc, "", true)` | ❌ | `sort_keys = true` ⇒ 键序稳定 ⇒ 往返字节级可比 |
| 写盘时机 | **仅玩家动作**（菜单「存档」） | 🔧 | 自动存档未接（§11 Q1） |
| 存档体积（量级） | 每实例约 100–120 B、每盒约 150–500 B、日志每条 0.5–1 KB | — | 10 §6.3 的估算；**尚未实测**（§11 Q6） |

## 7. 流程

### 7.1 写档

```
玩家按「存档」（menu_screen）
  └─▶ GameSession.save()
        └─▶ SaveService.save(state, path)
              ├─ to_dict(state)            # 组装信封（纯）
              ├─ _validate_for_save(doc)   # 必坏三情形 ⇒ 拒绝写
              ├─ JSON.stringify(doc, sort_keys)
              ├─ 写 tmp → 备份 → 删旧 → 改名
              └─ 返回 {ok, reason, bytes, saved_at_unix}
```

### 7.2 读档

```
玩家按「继续」（menu_screen）
  └─▶ GameSession.load()
        └─▶ SaveService.load_state(path)
              ├─ read_document(path)       # 主档 → 备份回退（告警）
              ├─ decode(doc)               # 迁移 + 校验 + 新 GameState（纯）
              ├─ commit(decoded)           # 02 → 12 占位 → 13/14/15（唯一全局写入）
              └─ 返回 {ok, state, source, warnings, from_version}
  └─▶ 成功才 `GameSession.state = res.state`，再 FlowService.transition(game)
```

### 7.3 版本状态机

```
v1 ──✗── v2 ──✗── v3 ──✗── v4 ──✗── v5 ──(migrate_v5_to_v6)──▶ v6 ◀── 当前
（✗ = 拒绝载入：套系删除后无法忠实还原）
```

## 8. 接口

### 8.1 `SaveService`（`class_name`，静态；不注册 autoload）

| 方法 | 返回 | 说明 |
|---|---|---|
| `to_dict(state, now_unix := -1)` | `Dictionary` | 组装信封（纯，不写盘） |
| `save(state, path := SAVE_PATH, now_unix := -1)` | `{ok, reason, detail, path, bytes, saved_at_unix}` | 写档（含自检与原子写） |
| `load_state(path := SAVE_PATH)` | `{ok, reason, detail, state, source, warnings, from_version}` | 读档 + 迁移 + 提交 |
| `read_document(path := SAVE_PATH)` | `{ok, reason, detail, doc, source, warnings}` | 只读原始文档（主档 → 备份） |
| `decode(doc)` | `{ok, ..., state, inventory, market, company, operator, warnings}` | **纯**解码（测试可直接用） |
| `commit(decoded)` | `void` | 唯一的全局写入 |
| `migrate(doc)` / `migrate_v5_to_v6(doc)` | `{ok, ..., doc, from_version, warnings}` | 版本迁移（后者按 10 §7.4 的命名约定单独可调） |
| `has_save(path := SAVE_PATH)` | `bool` | 读得出 + 版本可迁移 + 结构自检通过 |
| `delete_save(path := SAVE_PATH)` | `void` | 删主档 / 备份 / 临时档（测试与"删档重来"） |
| `canonical_log_entry(entry)` | `Dictionary` | 日志条目的规范投影（恰好 6 键 + 整数化） |
| `reason_text(reason)` | `String` | 原因码 → 玩家可读文案 |

### 8.2 `GameSession`（autoload；11 只认这三个）

| 方法 | 返回 | 说明 |
|---|---|---|
| `has_save()` | `bool` | 转发 `SaveService.has_save(save_path)` |
| `save()` | `bool` | 转发 `SaveService.save()`；结果放 `last_save_result` |
| `load()` | `bool` | 转发 `SaveService.load_state()`；**成功才**替换 `state` |
| `save_path` | `String` | **测试可改**（指向临时文件，不污染玩家的真实档） |
| `last_save_result` | `Dictionary` | 最近一次结果（UI 只读它取原因码） |

### 8.3 调用方

| 调用方 | 调用 | 说明 |
|---|---|---|
| 菜单「存档」 | `GameSession.save()` | 成功 ⇒ 状态行"已存档"；失败 ⇒ "存档失败：<原因>" |
| 菜单「继续」 | `GameSession.load()` | 失败 ⇒ 发 `continue_unavailable` 并保持置灰 |
| 菜单 `_ready()` | `GameSession.has_save()` | **按真实档位**初始化「继续」的可用性 |
| **游戏内 Esc 浮层「存档」** | `GameSession.save()` | 状态行"已存档 / 存档失败：<原因>"（`11-flow.md` §1 第 8 条） |
| **游戏内 Esc 浮层「返回菜单」** | `FlowService.transition(menu)` | **不自动存档**（浮层有固定提示；见 §11 Q8） |
| 新游戏 | `GameSession.start_new_game()` | **先清 02 / 13 / 14 / 15 的运行时状态**，再建档（否则上一局的账会串味） |

## 9. UI 需求

| 位置 | 必须呈现 | 判据 |
|---|---|---|
| 菜单「继续」 | **无档 / 坏档 ⇒ 置灰** | 置灰依据只能是 `GameSession.has_save()`，不得默认可用（v0.86 之前默认可用，点下去才发现读不了） |
| **游戏内浮层（Esc，「存档」）** | 状态行 `已存档` / `存档失败：<原因>` | 浮层**只在 Esc 时出现**（`11-flow.md` §1 第 8 条）；失败**不得静默** |
| 菜单状态行 | `没有可继续的存档` / `有存档可继续` / `已存档` / `存档失败：<原因>` | 文案由 `SaveService.reason_text()` 给出；**UI 不自己解释原因码** |
| 读档成功但来自备份 | 一次性提示"已从备份档载入" | `load_state().warnings` 非空（不静默） |
| 存档失败 | **不得**静默吞掉 | 至少状态行可见；`push_warning` 只是给开发者的第二道 |

**本系统不新增面板**：存档只有一个按钮 + 一行字（08 负责排版与配色）。

## 10. 测试点与验收标准

测试：`src/save/tests/test_save_service.gd`（**132 条断言，全绿**）。
无头运行：

```
Godot_v4.5.1-stable_win64_console.exe --headless --path . res://src/save/tests/test_save_service.tscn
```

| # | 测试 | 判据 |
|---|---|---|
| **S1** | 信封形状 | 顶层**恰好 10 键**；`schema_version = 6`；`inventory` **不含** `currencies`；`progression` 有 `devices` + `resources`；盒子条目**不含** `weights_bp` / `void_mass_bp` / `probs` / `socketed` / `base_items` / `base_weights` / `series_quality` |
| **S2** | 往返字节级稳定 | 存 → 读 → 存 **连续 10 轮**，`JSON.stringify(..., sort_keys)` **逐字节相同** |
| **S3** | 真实文件写 / 读 | 写档后**清空全部运行时状态**，读回后**状态指纹逐项相等**；`uses_remaining` / `revision` / `modules[index]` / `location` / 设备等级 / 余额 / 实例数 / 仓库间数逐项点名；`count()` 只数仓库侧；守恒等式成立；盲盒占位按存档重建；13 / 14 / 15 状态读回 |
| **S4** | 备份回退 | 首次写档无备份；第二次有；主档写成坏 JSON ⇒ `read_document()` **回退备份**且 `warnings` 非空；`load_state()` 成功；`has_save()` 也认备份 |
| **S5** | 版本闸门 | v99 / v4 ⇒ `unsupported_version`（报错带实际版本号） |
| **S5b** | v5 → v6 迁移 | 字符串 `devices` ⇒ `{id, level: 1}`（**id 逐位不变、不凭空升级**）；`resources` 按 `INIT_GEM` / `INIT_GOLD` 回填（**不是 0**）；迁移结果可解码；对 v6 再迁移**零变化** |
| **S6** | 设备规则 | 缺键 ⇒ 补发一台（1 级、带告警）；空数组 ⇒ 拒绝；`level = 99` ⇒ 拒绝；未注册 id ⇒ 拒绝 |
| **S7** | 开箱日志 | 条目恰好 6 键、快照恰好 4 键；`box_id` 不一致 ⇒ 拒绝；多一个 `seq` ⇒ 拒绝；快照缺 `void_mass_bp` ⇒ 拒绝；缺 `draw_log` 键 ⇒ 空日志 |
| **S7b** | 兑现才写日志 | `redeem()` 成功 ⇒ 日志 +1（带 `box_id` / `seed` / 4 键快照）；失败路径 **0 条** |
| **S8** | 写档自检 | 没有设备的局 ⇒ **拒绝写档**且**不留主档**；`null` 局 ⇒ `no_session` |
| **S9** | 坏档不半应用 | 设备为空数组的档 ⇒ 载入失败；**当前这一局的指纹逐项不变**；`GameSession.state` 没被替换；`has_save()` 不认它 |
| **S10** | `has_save` / `delete_save` | 无档 false / 写档 true / 删档 false（主档与备份都删） |
| **S11** | 实例清单与数值校验 | 空 `instance_id` / 重复 `instance_id` / 未注册 `item_id` / `draw_index < 0` / `warehouse_capacity = 0` / 间数越界 ⇒ 全部 `bad_state` 拒绝（不静默截断、不静默归零） |

**回归**：`src/flow/tests/test_flow_service.gd` 追加了"存档真的写盘 / 有档 ⇒ 继续可用 / 读档还原盒子数"三条链路断言（并改用临时存档路径，避免读到玩家的真实档）。

## 11. 待定项

| # | 待定项 | 影响 |
|---|---|---|
| **Q1** | **自动存档的时机**（10 §6.3 推荐：每次兑现后、每次解锁发放后） | **未接**：本轮只有手动存档。接的时候需要一条"状态已变"的信号（01 在 `redeem()` 成功后发），或在离开 `game` 节点时触发；**不得**在测试里隐式写盘（`save_path` 可改是为此准备的） |
| **Q2** | **v1–v4 的迁移** | 需要"旧套系内容快照"才能忠实还原池子；否则只能永久拒绝。**不得**用"编造一个池子"的方式接 |
| **Q3** | 压缩 / 加密 / 云存档 / 多档位 | 核心 §13.2 已排除付费与联网；多档位要改 `SaveService` 的路径参数与菜单 UI（08） |
| **Q4** | `draw_log` 的裁剪 | 首发不裁剪（10 Q3）；**禁止静默裁剪**。裁剪会削弱 P1 的审计能力 |
| **Q5** | `Box.acquired_tick` 用的是 `Time.get_ticks_msec()`（进程启动毫秒） | **跨会话不可比**：读档后的旧盒 tick 远大于新盒 ⇒ 按 `acquired_tick` 排序（如邮件盒子的领取顺序）会颠倒。本系统**原样落盘**，问题在 01 的字段口径（应改用 Unix 秒）；**登记，不在存档层"顺手修正"**（那会篡改历史） |
| **Q6** | 存档体积与载入耗时的实测 | 10 Q8 / Q12 的实测未做；本系统的"逐盒重建"与写档自检都随盒数线性增长 |
| **Q7** | 存档失败时是否要重试 / 提示玩家"另存" | 当前只返回原因码 + 状态行；没有重试路径 |
| **Q8** | **Esc 浮层「返回菜单」是否改成"存档并退出"** | 当前**不自动存档**（浮层固定提示"返回菜单前请先存档"）——隐式写盘会让"我到底存没存"说不清。要改的话只需在 `GameScreen._on_overlay_return()` 里先 `GameSession.save()`，并决定"存档失败时还让不让走"（`11-flow.md` §1 第 8 条） |
