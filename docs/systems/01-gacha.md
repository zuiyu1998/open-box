# 01 · 盲盒与概率系统 ★（含模块与池子编辑）

- 上游：`../core-design.md` **v0.18（设备负责开盒 / 镶嵌 / 升级三件事；**开盒消耗原石**、并受设备等级门控；§4.4 / §4.8 / §15 D23 / D24 / §16.13——v0.16 的硬门槛与 v0.15 的重定位照旧有效）**；**更早沿革见核心 §16** ／ `README.md`（系统索引与所有权边界）
- 依赖系统：`02-item.md`（物品定义 / 实例 / 模块素材）、`07-economy-rho.md`（**唯一求值路径**）、`10-progression.md`（收藏口径 `collected`、模块品质梯度）
- 被依赖：`03-task.md`（发盒奖励）、`04-device.md`（**设备 = 这两个动作的入口发起方**：开启盲盒 + 镶嵌模块；**本系统是执行者与唯一写入方**——它只做"门槛校验 + 转发"，见 §5.10）、`08-ui-panels.md`（面板）、`09-presentation.md`（演出）、`10-progression.md`（存档 / 全收集）
- 定位：**本系统是全作风险最高的系统**——它同时承担玩家能动性的主载体、"盲盒期望可被施工"的实现、以及最大的平衡风险（R2）与最大的技术风险（R4）。**改动前请通读 §5 与 §10.1。**
- **结构**：**模块与池子编辑是本系统下的子模块**（代码在 `src/gacha/pool/`）。下文只写**本文件内的两个角色**：`GachaService`（抽取）与 `PoolService`（池子两份数据的**唯一写入方**）。**`[补充]`** = 核心设计书未规定、为落地必须钉死的实现细节（一句话说明理由）。

> **★ v0.80（切盒不改版面）**：位子按钮与盲盒按钮都开 `clip_text`，**不让文字参与"最小宽度"**——否则切到位数更多的盒子（3→5）时，位子行会撑宽中栏、`HBox` 重分三栏宽度，整页跳动。空位标签同时缩短为 `位 N：空`（"点击镶嵌"的提示放在上方 `slot_detail` 一行），5 位时也排得下。
>
> **★ v0.83（修"有物品但概率 0"）**：v0.77 把**模块做成了仓库物品**（`rarity = 0`），而生成路径从 `ItemCatalog.all_item_ids()` **全量**抽 ⇒ 模块被抽进池子，权重 0、概率 0。修法：新增唯一判据 **`ItemCatalog.is_rollable(id)`（`rarity > 0`）**，**所有随机池候选集**都过它（`generate_box` 的材料与候选、`grant_random_box`、市场造盒材料）；**手工加池**也拒绝不可入池的实物（`PoolBuff.add_item` → `not_rollable`）。
>
> **★ v0.79（盲盒选择改图标按钮 + 浮层）**：`BoxPicker`（下拉）删除，换成 **`BoxButton`**——按钮左侧是**代码绘制的盲盒图标**（`BoxIcon`，按品质着色：白/绿/蓝/紫；无需贴图资源），右侧是 `品质 N · 剩余 M 次`。**点击按钮 ⇒ `BoxOverlay`**（`layer = 13`）列出**仓库里的全部盲盒**（每行一个小图标 + `品质 N · 剩余 M 次`，当前项标注「（当前）」），点一项即切换，按钮文字与图标随之更新。
>
> **★ v0.77/v0.78（模块实物化 + 逐位镶嵌）**：**模块是仓库里的实物**（`GachaCatalog.materialize_module_items()` 为每个 `ModuleDef` 镜像一个 `ItemDef`，`category = module`、`value = 0`、`rarity = 0`）；**镶嵌要消耗一件**（`DeviceService.socket()` 先预检位子、再 `OP_CONSUME`+`TAG_SOCKET` 扣实物、最后写入；写入失败会退还）。**市场刷新上架 3 个模块**（`MODULE_SLOTS`，买价 = `gold_cost × 2`）。**UI 逐位暴露**：每位一个按钮（空位可点、占用位置灰），点空位弹浮层列出**仓库里真有货**且目标在池内的模块，点一项直接镶上。`SeriesDef` 之前的"模块只花金币"口径作废。
>
> **★ v0.73（版面定稿）**：**三栏**——`Left` = 干员；`Middle` = 盲盒操作（选择器 → 模块镶嵌[镶嵌|池子数据] → 三个开启按钮 → 状态行）；`Right` = 盲盒信息（剩余次数 / 单次毛期望 / 净期望）。三栏等权（`size_flags_horizontal = 3`）。
>
> **★ v0.72（版面定稿）**：**左栏 = 干员**；**右区 = 盲盒信息 ∥ 盲盒操作**（`Columns/Right` 是 HBox，`InfoSection` 在左、`Ops` 在右，**并列而非上下**）。`Ops` 内含：盲盒选择 → 模块镶嵌[镶嵌|池子数据] → 三个开启按钮 → 状态行。
>
> **★ v0.71（更正 v0.70）**：**盲盒信息留在左栏**——左栏 = **干员 + ② 盲盒信息（剩余次数 / 单次毛期望 / 净期望）**；中栏只放**操作**（盲盒选择 / 模块镶嵌 / 开启按钮）。v0.70 把信息并进中栏是误读"盲盒相关的操作"，信息是**只读读数**，与干员同类。
>
> **★ v0.70（用户裁决：**许愿机改两栏**）**：**左栏 = 干员**，**中栏 = 盲盒全家桶**（盲盒选择 / 信息 / 模块镶嵌[镶嵌|池子数据] / 三个开启按钮）。**没有第三栏**，**没有「生成物品」段**——开盒结果改由**浮层**（`ResultOverlayLayer`，`layer=11`）自动弹出：标题 + `共开 N 次 · 得到 M 件 · void K 次` + 逐条 `名称/品质/×N（邮件）` + `合计价值 ≈ V 金币` + 关闭。页面底部只留一行 `StatusLine`，开盒后写"开盒完成：共 N 次"（**清单不再回到版面**）。
>
> **★ v0.68（用户裁决：**许愿机页去掉池子编辑**）**：左栏「③ 池子（显示/隐藏/禁用）」整段删除（`PoolPicker` / `PoolSummary` / `PoolState` / `RevealButton` / `DisableButton` / `AddRow`），**只留「池子数据」按钮，并挪到「镶嵌」的右边**（`ModuleSection/ModuleButtons`）。`WishMachineModel` 的 `pool_options` / `pool_state_text` / `add_options` / `*_disabled` 与 `reveal_pool_item()` / `disable_pool_item()` / `add_pool_item()` 一并删除；浮层与排序保留。**后果**：UI 上不再有"揭示/禁用/添加"入口（`PoolBuff` 仍是程序侧唯一写入口）。
>
> **★ v0.67**：**开局不再默认送盲盒**（`WarehouseService.initialize()` 现在只重置位置与占位账，不造盒）。盒子只从"市场买 / 公司产 / 任务发"来。
>
> **★ v0.65/v0.66（用户裁决：**隐藏项只是不显示信息**）**：隐藏项**照常算在池子里**（计数 / 权重 / 零和都不变），**浮层表格里也各占一行**，但那一行**信息全打码**：名称 `？？？`、权重/概率/价值显示 `—`；下拉里同样写 `？？？（隐藏）· 第 N 位`（**不给名字**）。注脚写"其中 K 件隐藏（行在，信息不展示）"。**禁用项保留名字**（禁用前必须先"显示"，身份已知）。排序时打码行一律沉底。
>
> **★ v0.64（用户裁决：**生成的盒子只显示传入的那一件**）**：`generate_box()` 造盒后，**第一件（传入物品）= 显示**，**其余全部写入 `item_states` 为 `HIDDEN`**。隐藏 ≠ 禁用：它们**照常参与抽取**（`weights_bp` 长度与零和不变），只是不在池子里展示；玩家可用「显示」把某件揭开（`HIDDEN → SHOWN`，单向，与 v0.45 的三态链一致）。适用于**所有生成盒**，包括市场每次刷新造的那 8 个。
>
> **★ v0.61（用户裁决：**去除套系**）：`SeriesDef` 与 `series_id` 已**整体删除**。盒子自带 `quality` / `gem_cost` / 位子 / 寿命；池子 = `ItemPool.base_items`（逐盒落盘，不再是模板副本）。造盒唯一入口 `Box.make()`；发盒 `GachaService.grant_box(state, box)` / `grant_random_box(quality, …)`。品质曲线搬到 `ItemConstants.box_*`，**只做默认值**。**本文所有"套系"表述自 v0.61 起作废**。
>
> **★ v0.60**：`generate_box(..., grant=false)` = **只造不交付**（市场库存用）；`GachaCatalog.ensure_quality_templates()` 给品质 1–4 兜底 `series_auto_q<N>`（确定性 id，读档可复原）；`SOCKET_RATIO_MAX` 0.40 → **0.42**（核心表品质 4 = 5/12 = 41.7%，旧上限把权威表判成非法）。
>
> **★ v0.59/v0.60（已被 v0.63 撤销 UI 入口）**：卖价 = 品质固定表 20/50/120/300 金币；`sell_box()` 按它发金币并销毁盒子；牌库盒也给保底价。市场每次刷新造 8 个待售盒（`generate_box(grant=false)`，件数自适应 3–8）。市场页的「卖盲盒」入口已在 v0.63 移除，服务层保留。
> **★ v0.55/v0.56（已被 v0.61 重构：套系删除、`open_gem_cost`→`Box.gem_cost`）**：生成盒 = 传入物品 + 若干更低品质物品（不够同品质补），件数≥3；品质映射 1–2→1、3–4→2、5→3、6→4；开盒原石价 = `⌈M̄_gold × 倍率 ÷ 10⌉`（倍率 1.10/1.25/1.45/1.70，10 金币 = 1 原石），**生成那刻定死**。细节与后续修正见 `core-design.md` §16.35–§16.45。

> **★ v0.49 说明（用户裁决：**干员的额外排除也经物品池 buff**）。**
> 用户原话："**模块对物品池的操作使用物品池buff的接口**"（追问确认：**还包括干员的额外排除**）。三条：
> 1. **模块这条链路本来就已经只走 buff**（v0.46）：`DeviceService.socket()`（校验设备/金币）→ `PoolBuff.apply_module()` → 闸门内的 `PoolService._write_module()`；生产代码里改 `Box.modules` 的地方只有 `_write_module` 一处。
> 2. **干员那条旁路已收编**：原来 `OperatorService._ready()` 直接把一个 `Callable` 塞进 `PoolService.extra_ban_provider`，`_compute` 再 `call()` 它——**这是绕开 buff 的第二条能改分布的入口**。现在改为
>    `OperatorService → PoolBuff.set_operator_ban_provider() → PoolBuff.operator_bans() → _compute`；
>    **`PoolService.extra_ban_provider` 整条删除**（原位置留墓碑，写明"不得加回来"）。
> 3. **不变**：干员仍是"无代价被动"（不占槽位、不改 `modules`、不扣寿命）；它的排除与模块 BAN 走**同一条** 40% 蒸发 / 60% 摊回路径（`freed` 累加复用），`Σ == 10000` 仍成立。
>    **`PoolService` 从此不持有任何"外部塞进来的回调"**——池子数据的来源只有 buff。

> **★ v0.48 说明（用户裁决：三态是一条**单向链**，buff 只暴露"添加 / 揭示 / 禁用"三件事）。**
> 用户原话："**物品池有一个基础的物品列表，每个列表都有一个状态，显示，隐藏，禁用。物品池buff可以添加新的物品，可以揭示物品的状态为显示，可以设置物品的状态禁用，但要注意只有显示状态的物品才会被禁用**"（追问确认：**新添加的物品初始 = 显示**；**单向链、禁用终局**）。五条：
> 1. **允许的迁移只有三条**：
> ```
>   添加（buff.add_item）──────────→ 显示
>   隐藏 ──揭示（buff.reveal）────→ 显示
>   显示 ──禁用（buff.disable）───→ 禁用      ← 只有显示能被禁用；禁用是终局
> ```
> 2. **明确不允许的三条**（各有一枚码）：**显示 → 隐藏** ⇒ `no_downgrade`（隐藏是物品**进入时的基础状态**，由内容 / 读档决定，玩家没有把它压下去的动作）；**隐藏 → 禁用** ⇒ `not_revealed`（必须先揭示）；**禁用 → 任何** ⇒ `state_terminal`（终局不可逆）。
> 3. **buff 的公开接口收成三件事**：`add_item`（→显示）、`reveal`（隐藏→显示）、`disable`（显示→禁用），外加 `apply(op)` 分发器与 `apply_module`。**v0.46 里那个万能的 `set_state` 已删除**——它让三条非法迁移都能被表达，正是这次要堵的洞。
> 4. **隐藏仍参与抽取**（v0.45 裁决不变）：隐藏不改变任何权重，只是不进玩家可见的陈列；**但隐藏的物品不能被禁用**，所以"先揭示再禁用"是唯一路径。
> 5. **落盘与 UI**：`item_states` 的语义不变（缺键 = 显示）；许愿机页的「切换状态」**改成一个「揭示为显示」+ 一个「禁用（不可逆）」**，可用性跟着**选中项当前状态**走，失败时把原因说人话（`not_revealed` → "它还是隐藏状态，必须先揭示才能禁用"）。

> **★ v0.46 说明（用户裁决：`PoolBuff` 是**唯一**对物品池数据做写入的接口）——池子写入收拢到一个门面。**
> 用户原话："**添加一个物品池buff，这个是唯一对物品池数据操作的接口**"（追问确认：**buff 就是统一写入门面**，不引入寿命/叠加；**覆盖全部池子数据写入（含模块效果）**；**免费且可逆**）。四条：
> 1. **唯一入口 = `PoolBuff`**（`src/gacha/pool/pool_buff.gd`，静态类）：
>    `apply(state, box_id, op)` 是**分发器**（★ v0.48：kind 收成 `add_item` / `reveal` / `disable` / `apply_module`），
>    另有同名便捷方法。三者回执形状统一为
>    `{ok, reason, state, errors, destroyed}`，上层不必按动作分支。
> 2. **`PoolService` 的三个写函数降级为内部实现**：`socket` / `add_pool_item` / `set_item_state`
>    → **`_write_module` / `_write_add_item` / `_write_set_state`**（下划线 = 内部）。
>    **并加运行时闸门**（`_write_gate`）：闸门只由 `PoolBuff` 在写入期间打开，**任何绕过 buff 的直接调用
>    一律 `write_denied`** —— "唯一接口"因此**跑起来就成立**，不是一条只能靠自觉的注释约定。
> 3. **模块效果也算池子数据写入**：`DeviceService.socket()` 仍然负责**门槛与计价**（有设备 / 金币够 / 位子空），
>    但"把这次镶嵌落到池子数据上"这一步走后 `PoolBuff.apply_module()`。
> 4. **不属于池子数据的写操作（因此不走 buff）**：`PoolService.init_pool()`（建池，归发盒流程）与
>    `Box.from_dict()`（读档重建）——它们是"创建 / 复原"，不是"改"。`preview_socket()` 是**只读试算**，也不走。
> **代价属性**：buff **不花金币、不占盒子位子、不扣寿命**，且三个动作都**可逆**（加的物品可禁用、三态可改回、
> 唯有**模块本身**镶上即永久锁定——那是 v0.44 模块的规则，不是 buff 的）。

> **★ v0.45 说明（用户裁决：物品池可加物品，且每件可设「显示 / 隐藏 / 禁用」）——**池子是**可编辑字段**，不走模块。**
> 用户原话："**物品池中可以添加生成的物品，可以设置物品池中的物品的显示、隐藏、禁用**"（追问确认：**做成池子上的可编辑字段**、**禁用＝出候选集并重新归一**、**隐藏＝仍参与抽取只是不陈列**、**添加＝从已注册物品里挑**）。六条：
> 1. **添加**：`PoolService.add_pool_item()` —— 从 `ItemCatalog` 已注册物品里挑一件加进该盒池子（权重用它自己的 `rarity`）；`regular_count` **同步 +1**（C6 / V5 的口径跟着池子走）；拒绝：未注册 / 已在池中 / 盒子在邮件。
> 2. **三态**：`ItemPool.ItemState { SHOWN(默认) / HIDDEN / DISABLED }`，存在 `ItemPool.item_states`（**稀疏：缺键 = 显示**）。写入走 `PoolService.set_item_state()`，**幂等**（设成当前态 ⇒ 成功但不推进 `revision`）。
> 3. **禁用 = 退出候选集 + 重新归一**：被禁用项的**基础权重直接不参与分配**，其余物品在 10000 bp 里重新归一，**不产生任何 void**。⚠️ **与模块 BAN 是两套语义，不得混用**：BAN 要镶嵌、花金币、扣寿命、永久，且**40% 蒸发到 void**；禁用是免费、可逆的字段编辑。两者都能让某件抽不到，但概率后果不同。
> 4. **隐藏 = 仍参与抽取，只是不陈列**：**分布逐项不变**（`weight_bp` 一点不改），只是不进玩家可见的池子呈现。**已知取舍（用户明确选择）**：它与 P1「一切可查可算」有张力——被隐藏的物品玩家看不到概率。**代价已登记**：编辑面板必须列出全部物品（否则隐藏后不可逆），所以「不显示」的边界是**玩家可见的陈列 / 概率表**，不是编辑器。
> 5. **C6 下限由本层守**：禁用会让"可产出数"下降 ⇒ `set_item_state()` 在结果 < 3 时拒绝（`below_c6_floor`）；`ItemPool.validate()` 判的是**参与抽取**的那部分（全禁用 = 非法）。
> 6. **落盘**：`item_pool` 子集新增 `extra_item_ids` / `item_states` 两键（追加物品的定义**不序列化**，读档时仍由 `ItemCatalog` 解析）；`PoolState` 增加 `hidden_ids` / `disabled_ids` 两个**派生视图**（不入档）。见 `10-progression.md` §7.4 第 12 条。

> **★ v0.44 说明（用户裁决：去掉「拆卸」与「替换」，模块镶上即永久锁定）——本文件与 04 同批改。**
> 用户原话："**去除模块系统中的拆卸功能**"；追问确认：**「替换」也一并去掉**（它的旧定义就是"拆卸 + 重新镶嵌"）。四条：
> 1. **写入路径只剩 `PoolService.socket()`**：**空位 ⇒ 成功**；**占用位 ⇒ 终局拒绝 `slot_occupied`**（不再是"请先拆"）。
> 2. **`PoolService.unsocket()` 与 `DeviceService.replace()` 整条删除**（不是留着不用）——留一条"能取下来"的路径等于给新规则开后门，而没有任何断言会拦下它。原位置改为**墓碑注释**，写明"不得加回来"。
> 3. **代价结构变化**：镶嵌仍付**一次金币 + 扣 1 次寿命**，但因为**取不下来**，两笔都是**沉没成本**；"换掉谁"这个决策**不存在了**，只剩"把这个位子交给哪个模块"。
> 4. **唯一的"卸载"路径是盒子被摧毁**（寿命归零 ⇒ `modules` 随盒消失）——那**不是玩家动作**。
>   **连带墓碑**：`R_SLOT_EMPTY`（不再有"拆空位"）、`source.kind = &"refund"`（v0.19 起已无调用方）。
>   **不变**：模块仍是 `Box.modules` 上的实例、仍只改池子派生状态、仍受 V1–V9 与 C1 零和约束。

> **★ v0.26 说明（用户裁决：盲盒同样是物品，可存仓库与邮件）——本版最重的一条结构变化。**
> 盲盒从"仓库之外的一份独立清单"变成**与物品同一类的持有物**：
> 1. **`Box` 加两个字段**：`location ∈ {warehouse, mail}`（与 `ItemInstance.location` **同一取值域**）与 `size`（**每盒固定 1 单位**，用户裁决）。
> 2. **容量账统一**：仓库已用 = **物品 `size` 之和 ＋ 仓库内盒子数 × 1**。判定点仍然只有一个（`ItemService.warehouse_usage()` / `_fits()`）；01 **只报告事实**（新建 / 移动 / 销毁），**不自己判容量**。
> 3. **落位**：`grant_box()` 建盒时问 02 的 `place_box()` —— **放得下进仓库，放不下进邮件**（盲盒是被动产出 ⇒ **永不丢失**，与物品同一口径）。
> 4. **邮件里的盒子不可用**：`redeem` / `redeem_batch` / `socket` / `unsocket` 一律在**任何消耗之前**拒绝，原因码 **`box_in_mail`**；先 `claim_boxes()` 领回仓库才能配置 / 兑现。
> 5. **开盒不还空间**：`uses_remaining -= 1` 后盒子还在；**只有"次数归零被摧毁"才释放那 1 单位**（`GameState.remove_box()` 是唯一出口，释放就放在那里）。
> 6. **后果（必须正视）**：**囤盒子本身会占地方** ⇒ R14（仓库压力）从"物品太多"扩展到"连盒子都放不下"，"先攒着不开"变成有成本的决策。

> **v0.16 现状要点——`uses_remaining` 是盒子的"总寿命预算"：镶嵌与兑现都从它里面扣。**
> ① **新字段 `Box.uses_remaining : int`**（**每盒可变**，不是套系常量）：**发放时按该盒所属套系品质初始化**——**品质 1→10、2→15、3→20、4→25**（**数值已于 v0.16 改为 10/15/20/25**；**★ 它的来源是一条公式：该盒初始寿命预算 = `USES_PER_SOCKET` × 镶嵌位数（`USES_PER_SOCKET` = 5）**——**`USES_PER_SOCKET` 是平衡旋钮（改它就等于改 D17 的标定基线）**，**不得写成 `5 × (quality + 1)`**，权威见核心 §4.1.1；**D20② 已裁决：拆卸不退还次数**；**镶嵌位仍是 2/3/4/5，两者不再是同一个数**）。② **两个消耗点共用同一个计数器、各 −1**：**镶嵌一个模块**（把模块装进该盒 `modules`）与**兑现一次**（开一次盒）——**没有第三个消耗点**；**`void` 也照常 −1**（它就是"兑现一次"）。
> ③ **归零 → 盒子立即被摧毁**（连同它的 `item_pool` 与 `modules` 一起消失）——**不存在"用尽才消耗"这种缓冲语义，归零就是消失**。④ **归零判定只看计数器 = 0，不看"是否兑现过"**——**"装满位子 ≠ 归零"；而"未开即毁"仍然可达**（**三段权威口径见 §5.9**）。
> ⑤ 仍然成立：**两次使用之间可以继续编辑池子**（"根据上一次的结果决定下一次怎么调"）；**`pool_snapshot` 每次抽取各一份**（两次之间池子可能被改过）；**批量口径 `k_batch` = 本次结算的兑现次数**（**不再是盒子数，也不是任何单盒的寿命预算 `k`**）；**模块在该盒被摧毁前一直挂在该盒上**；**`draw_index` 每次抽取 +1**（不变）。
> ⑥ **经济连带（只登记，不展开）**：**两个消耗点共用同一份预算 ⇒ 定义式 `m + d == k`**（`k` = 该盒初始寿命 **10–25**；`m` = 花在**镶嵌模块**上的次数；`d` = **该盒实际开出的次数**）——**每装一个模块，就少开一次盒**，这是本机制的**真正代价**；**替换也是镶嵌**（**替换 = 拆卸 + 重新镶嵌**，拆卸**本身不再扣寿命、也不退还那一次** ⇒ **每替换一个位子额外扣 1 次寿命**，该位子历史累计 **2 次**；`m` = **含替换在内的镶嵌次数**，不新增符号）；`N̄(box) = M̄(box) − C(box)/d`（**`d = k − m`**（`m` = **含替换在内的镶嵌次数**、**历史累计、不受位数封顶**）：**不替换时** `d` 的每档最小值 = `k − 位数` = **8 / 12 / 16 / 20**，**未配置时 `d = k` = 10 / 15 / 20 / 25** ⇒ **不替换时 `d` ∈ 8–25**；**替换越多 `d` 越小、直到 `d = 0`（盒子未开即毁）**）⇒ **D17 标定基线位移比旧数值时更严重**：**`k_new = 5 × k_old` 逐档成立** ⇒ **预算恰为旧基线的 5 倍**，**同一 `m` 下 `d` 也随之放大到接近 5 倍**（**不是精确 5 倍**——`− m` 项没变）⇒ **沿用 v0.10 旧标定 ⇒ P7 唯一的跨池经济锚点实质归零**（**旧式 `C/k` 已作废**）。**R2 的"镶嵌花寿命 ⇒ 得到缓冲"说法已撤回**——**寿命代价小（不替换时最多只扣 2–5 点、`d` 仍有 8–25），不构成有效缓冲**；**R15 的缓解幅度按 `d = k − m` 修正**（**不替换时 8–25；替换越多 `d` 越小**）（核心 §7 / §15 D17·D20）。**不变**：C1 / C2 / C4 / C5 / C6、P1–P7、40% 损耗与零和、`void`、无保底、无隐藏款、池子逐盒一份、`roll()` 的签名与抽样口径。
> ⑦ **装置 = 盲盒的入口工具（开启盲盒 + 给盲盒添加模块）**——`PoolService.socket()` 仍是池子数据的**唯一写入方**，**每次成功镶嵌消耗该盒 1 点寿命**；**★★ 硬门槛（v0.16 裁决）：没有设备既不能开盒也不能装模块**（`redeem` / `socket` 一律报 **`no_device`**、**不消耗任何寿命**），**开局由新游戏初始化路径写入一台「基础款」装置**（**基础款一件；★ v0.17：设备没有品质档位**）（否则**玩家永远是 0 台**：开盒需设备 → **装置没有第二个来源**（**v0.17 起不再由物品制造**）⇒ 循环的第一步走不动；**发放与落盘归 `10`，`03` 不涉及**），规则见 §5.10；**★ v0.17：`04` 是这两个动作的入口发起方**（薄入口：**校验 + 计价 + 转发**）——**执行者与唯一写入方仍是本系统**（§5.10）。**★ v0.18：开盒不再免费**——**每次兑现 = 该盒 1 次寿命 + 一笔原石**（`gem_cost`，由 `04` 计价、本系统在**同一次 `02` 事务**里扣除，见 §5.6 / §5.10）；**且多两道拒绝**：**设备等级不够开这个套系（`device_level_low`）** 与 **资源不够（`currency_insufficient`）**——**两者都不消耗任何东西**。**★★ v0.19：镶嵌也不再免费**——**镶嵌（含替换）= 该盒 1 次寿命 ＋ 该模块的 `gold_cost`（金币）**，**拆卸什么都不返还**（旧口径"返还 50% 材料"整条作废，核心 §15 **D8**）⇒ **模块不再消耗任何物品**（核心 §3 / §16.14）。

> **更早沿革（v0.1–v0.15）与全部变更理由见核心 §16.1–§16.10；本节只陈述现状。**

## 1. 这个系统负责什么

1. **基础池模板与盒子**：`SeriesDef`（套系：产出哪些物品、位数）；每个 `Box` 从它复制一份 **`item_pool`**，并持有**定长**的 **`modules`**。**这两份数据的唯一写入方是 `PoolService`**。
2. **盒子的获得（`grant_box`）**：生成 `box_id`、复制基础池为 `item_pool`、把 `modules` 填成 `socket_count` 个空位、**按该盒所属套系品质初始化 `uses_remaining`（品质 1–4 → 10/15/20/25；镶嵌位另按 2/3/4/5）**——它是**总寿命预算**：**镶嵌一个模块扣 1、兑现一次也扣 1**（**两个消耗点共用一个计数器**，§4.3）。
3. **抽取判定 `GachaService.roll(evaluation, seed)`**：**【纯函数那一层】**——**只抽样**（**不碰状态、不生成实例、不发 UUID、不写 `serial`**，这也是 `test_gacha_service.gd` 静态断言的依据），消费"该盒池子当前状态"经 07 求值出的 `PoolEvaluation`，输出 `GachaResult`；**抽样必须覆盖空洞 `void`**。**★ 玩家动作入口是另一层（有状态入口）**：**`redeem(state, box, seed_override)`** 与 **`redeem_batch(state, boxes, k, seed_overrides)`**，**依赖方向 `redeem` / `redeem_batch` → `roll`**；**两者不是同一个东西、也不是候选名**（职责链见 §5.6，流程见 §7）。
4. **编辑操作**（全部作用于**某一个盒子**）：**排除 `ban`**（概率归零）、**提升 `boost`**（×N，增量从其他物品按比例扣除）、**损耗 `loss`**（被排除物品释放质量的 40% 落为 `void`）、**零和**（物品质量总量恒定）、**回收 `recover`**（挽回部分 `void`，第二切片、本版仅定义接口）。
5. **镶嵌位管理**：数量由**该盒所属套系品质**决定（品质 1–4 → 2/3/4/5），**在同一池（即同一盒子）内恒定、运行时不可变**（C4）。
6. **模块的镶嵌 / 替换 / 拆卸**：**镶嵌** = 写进该盒 `modules` 的第 `slot` 位并**锁定进该盒**（该盒施工台清空，**配置下一个盒子需要新模块**），**扣除该盒 `uses_remaining` 1 点** ★ **v0.19：并按该模块的 `gold_cost` 扣金币**；**拆卸** = **把该位置空**（**定长长度不变**）★ **v0.19：什么都不返还**（不再返还 50% 材料 / 不产出实例 / 不退金币），且**只能从盒子上拆**（**盒子被摧毁前都可拆**——两次使用之间也能改；**摧毁后**没有拆卸路径）；**替换** = 位满时的唯一路径（**显式换下某一位，不做隐式覆盖**）＝ **拆卸 + 重新镶嵌**（**装卸各 1 次 ⇒ 每替换一个位子额外扣 1 次寿命 ＋ 再付一次新模块的金币**；**拆卸不退还那一次**，D20②）。**★ 分账（裁定⑬）**：**不变式 `镶嵌总次数（含替换） + 兑现次数 + uses_remaining == k`**；**装满位子后剩下的 `d = k − 位数`（8 / 12 / 16 / 20）由"替换"与"开盒"分账** ⇒ **每替换一次就少开一次盒**（**上界 = `k − 位数`（8/12/16/20）或 `k − 1`（9/14/19/24，**推论 + 前提"其余位子一个都不开"、非设计数值、不得进断言**），见 §5.8；禁写成"每盒可替换次数"常量**）。**★ 设备（04）= 这三个动作的入口发起方**（v0.17 立、v0.18 扩为三件）——镶嵌路径经 `PoolService.socket()`，**每次成功镶嵌消耗该盒 1 点寿命**（**不花原石**）；**★★ 硬门槛（裁决）：没有设备既不能装模块（`socket`）也不能开盒（`redeem`）**——两者**一律先校验"已有一台设备"**，否则**响亮拒绝（`no_device`）且不消耗任何东西**。**★ v0.18：开盒还要过两关**——**设备等级 ≥ 该盒套系的门槛**（`device_level_low`）与**原石余额 ≥ 本次成本**（`currency_insufficient`）；**成本由 `04` 算、由本系统在一次 `02` 事务里连同实例产出一起扣**（§5.6）。**开局由新游戏初始化路径写入一台「基础款」装置（等级 1）＋ 一笔原石**（**v0.17：设备没有品质档位**；**v0.18：等级是设备的成长刻度**）——**否则要么永远是 0 台、要么第一个盒子开不了**；定位与入口归 `04-device.md`、**归属与规则见 §5.10**。
7. **池子当前状态的推导（`PoolService._rebuild`）**：由「该盒 `item_pool` + 该盒 `modules`」算出**整数万分比**权重（`weights_bp`）与 `void_mass_bp`（**`Σ weights_bp + void_mass_bp == 10000`**）；这份状态**不入档**。
8. **盲盒囤积清单与兑现时机**（核心 §4.6：决策是"**给哪些盒子配置好了，就先开哪些**"、**"开完之后怎么调"**——两次使用之间可继续编辑）、**种子记录与可复现**、**开箱日志**、**开盒前预告的数据侧**（§5.7）。

## 2. 不负责什么（边界）

| 不负责 | 归属 |
|---|---|
| **概率求值**（把当前状态变成概率 / EV / ρ / `headline`） | `07-economy-rho.md`（**唯一求值方**） |
| `ItemDef`（含 `rarity`）/ `ItemInstance` / 仓库与邮件 / 落点判定 / 派生 `count`；模块制造与拆卸所用物品的**销毁与返还实现** | `02-item.md`（`ItemService` 是实例列表唯一写入方；本系统只发起请求） |
| 池子面板的渲染、**"哪个盒子被选中"（`selected_box`）** | `08-ui-panels.md` |
| 演出中被排除物品过滤的**呈现** | `09-presentation.md` |
| 任务需求匹配与奖励结算 ／ **设备（只负责两件事：开启盲盒 + 镶嵌模块；硬门槛见 §5.10）** ／ 图鉴·套系进度·全收集判定·存档布局 | `03` ／ `04` ／ `10` |

> **关键边界：本系统只写数据、不算数字。** 任何"当前概率是多少"的需求一律调 `EvalService`。
> **三条不得越界**：① **模块不折进池子**——模块只存在于 `Box.modules`，**不得**在 `PoolState` 或 `item_pool` 里再放一份模块字段；② **派生状态不入档**——由 `item_pool` + `modules` **逐盒重建**，存档里**不存在"编辑后的权重"这第二个事实来源**；③ **不得持有全局单例**——**没有"当前套系的池子"**，**每次写入都必须显式指定 `box_id`**，也不得缓存"某个套系的一份池子"（两条都会让同套系的两个盒子被误合并成一份）。

## 3. 核心概念与术语

| 中文名 | 代码名 | 说明 |
|---|---|---|
| 盲盒 / 盒子身份 | `Box` / `box_id` | 可囤积、未兑现的抽取机会。★ **v0.26：盲盒同样是"持有物"的一类**——它有**位置** `location`（`warehouse` / `mail`）与**体积** `size`（**每盒固定 1 单位**），**占仓库容量、放不下进邮件**（与物品同一份容量账，判定点仍是 02 的 `warehouse_usage()`）。**字段集固定**：`box_id : String` / `series_id : StringName` / `item_pool : ItemPool` / `modules : Array[Module]` / **`uses_remaining : int`** / **`location : StringName`** / **`size : int`**（核心 §4.1.2 / §4.6）——`uses_remaining` 是**每盒可变**的**总寿命预算**：发放时按该盒所属套系品质初始化为 **10/15/20/25**（**镶嵌位另按 2/3/4/5，两者不是同一个数**），**镶嵌一个模块 −1、兑现一次 −1**，`0` = **归零即摧毁**。`box_id` 由 `IUuid.v4()` 生成（与 `instance_id` 同源同类型，**无转换**；**不用** `ResourceUID.create_id()`）；**是身份、不是输入**——不参与权重与抽样 |
| 物品池 | `Box.item_pool` | **该盒的池子这份数据本身**（产出哪些物品、基础 `rarity`）——**生成数据的凭证**，`roll()` 消费它。**每个 `Box` 各一份** |
| 模块列表 | `Box.modules` | **定长** `Array[Module]`（长度恒 == `item_pool.socket_count`，**空位为空项**）；与 `item_pool` **并列**（**不是折进池子里的**）；**模块的唯一作用方式就是更改 `item_pool` 的状态**；**模块留到盒子被摧毁**——盒子**被摧毁前**一直挂在该盒上、**可编辑可拆卸**。**槽位号 = 数组下标**（**不另设 `slot` 字段**）；落盘 = 由下标生成的**稀疏序列** `{index, module_id, quality, socketed_at}`（归 10） |
| 池子状态 / 修订号 | `PoolState` / `revision` | **派生状态**：由「`item_pool` + `modules`」求值出的当前权重（`weights_bp` 与 `void_mass_bp`，**`Σ weights_bp + void_mass_bp == 10000`**）。**不是存储数据、不入档**（逐盒重建）；**不含模块列表**。`revision` 每次写入 +1，是缓存与失效的**唯一依据**（每盒一份；07 的缓存键 = `(box_id, revision)`） |
| 基础池 / 套系 | `SeriesDef` / `Series` | **全部由常规物品构成**（`regular_count` 个）的**模板**；`series_quality`（品质 1–4）决定物品数 / 镶嵌位数 / 物品品质区间 |
| 物品 / 物品定义 / 稀有度 | `Item` / `ItemDef` / `rarity` | **既是池中的一个可产出物，也是玩家积累的资源**；`ItemDef` 字段定义**归 02**，本文只引用。**`rarity` 是权重、越大越常见（≥1）**：**全部物品**按它归一化 `p_i = rarity_i / Σ rarity`（**全部物品共分 100%**） |
| 物品实例 / 实例 id / 收藏编号 / 溯源 | `ItemInstance` / `instance_id` / `serial` / `source` | 玩家实际持有的**一个**物品；`instance_id` 是 **UUID、全局唯一、兼作幂等键**；`serial` = 该玩家开出的第 N 个此物品（**判据（带作用域，见 `02` §5.6）：分配编号的只有开盒（`gacha`）；恢复编号的是迁移（`migrate`，一次性、且与 `serial_counters` 对齐）；除这两者外，任何来源的实例 `serial == 0`**，**不是 `grant` 的参数**）；`source = { kind, series_id, box_seed, draw_index }`（`kind` 取值域归 02） |
| 仓库 / 邮件 / 落点 | `warehouse` / `mail` / `location` | 实例的位置属性；**被动产出（开盒）放不下 → 进邮件**；**主动操作（转化 / 拆卸返还）放不下 → 拒绝整个操作**（裁决 17） |
| 未拥有物品 | `unowned_item` | **不在收藏 `collected` 中**（收藏口径，只增不减）——×1.5 与 `is_new` 的**唯一判定源** |
| 模块（实例）/ 模块定义 / 模块成本 | `Module` / `ModuleDef` / `ModuleCost` | `Module` = **一个已镶嵌模块的实例**（`module_id` / `quality` / `socketed_at`），挂在 `Box.modules` 上、**不在 `ItemPool` 里**、**不含 `slot`**、**是消耗品**（§5.8；**留到盒子被摧毁——只有归零摧毁才随盒消失**）；`ModuleDef` = 一条作用在**开盒端**的**编辑规则蓝图**；`ModuleCost`/`item_cost` = **需求向量**条目 `(category, quality, amount)`（**需求向量：类别 + 品质 + 数量**；**v0.17：04 的 `DeviceCost` 已删除，故不再有"与它同结构"这半句**） |
| 镶嵌 / 镶嵌位 | `socket` / `socket_slot` | 把模块放进**某个盒子**的镶嵌位（= 进入该盒 `modules`）；位数落在该盒 `item_pool.socket_count` 上，**同一池（盒）内恒定**（C4） |
| 排除 / 提升 | `ban` / `boost` | 概率归零 ／ 概率 ×N（增量从其他物品按比例扣除） |
| 释放质量 / 回收率 / 空洞 | `freed_mass` / `recover_rate` / `void` | 排除某物品释放的质量 ／ 其中可重新分配的比例 **0.60** ／ 不可回收的那 **40%**，落为零价值结果（§5.2.2） |
| 重分配模式 / 替换 | `redistribute_mode` / `replace` | `AUTO`（按基础 `rarity`）／ `TARGETED`（全给指定目标） ／ **镶嵌位满时的唯一操作——没有"再装一个"**（**且每次替换都要从该盒寿命里再扣 1 次、拆卸不退还**）——**替换的代价 = 一次开盒机会**：**装满位子后剩下的 `d = k − 位数`（8 / 12 / 16 / 20）要在"替换"与"开盒"之间分账**（**不变式 `镶嵌总次数（含替换） + 兑现次数 + uses_remaining == k`**；**上界 `k − 位数` / `k − 1`（后者是**推论 + 前提，见 §5.8**）见 §5.8**） |
| 品质（两个含义） | `quality` / `series_quality` | **物品品质** `quality`（★ v0.22：**六档 1–6 = 白 / 绿 / 蓝 / 紫 / 金 / 红**，物品的等级维度）／**套系品质** `series_quality`（该套系的规模等级 1–4）。**凡文中出现"品质"必须能分辨是哪一种**；`ModuleDef.quality` 是**第三条独立轴**（模块品质梯度 D13），三者不得混用 |
| 兑现 / 囤积 / 期望 | `redeem` / `pending_boxes` / `ev`·`headline` | **消费"一次使用"**结算一次抽取（`uses_remaining -= 1`；**归零即摧毁盒子**）／ 已获得未兑现清单（**归零即从清单消失——镶嵌也扣同一个预算**）／ **选中那个盒子**的池子的数学期望（算归 07；**本系统不产出 `headline`**）。**★ 硬门槛（裁决，§5.10）**：**`redeem` / `redeem_batch` 链首校验"已有一台设备"**（**v0.17：玩家侧那层入口由 `04` 提供；本系统这一层是同一枚码的兜底校验**）——**无设备 ⇒ `no_device`、不消耗任何寿命、状态逐项不变**。**★ 入口分层（㉕）**：**有状态入口 `redeem(state, box, seed_override: int = -1) -> GachaResult` / `redeem_batch(state, boxes, k, seed_overrides) -> Array[GachaResult]`** → 调 **纯函数 `roll(evaluation, seed)`**（**只抽样**；§5.6） |

## 4. 数据结构（GDScript Resource 字段定义）

### 4.1 `SeriesDef`（基础池模板，`src/gacha/defs/series_def.gd`）

> **★ v0.26：套系也是内容（`res://src/gacha/content/*.tres`）。** `GachaCatalog._ready()` 自动载入该目录下的全部 `SeriesDef`（`load_series_content()`），**加一个套系 = 加一个 `.tres`，不改代码**。`regular_items` 是**对 02 的 `ItemDef` 资源（`src/items/content/items/*.tres`）的引用**——所以**物品内容必须先就位**（否则校验报 `null_item`）。
> **切片内容**：`series_01`（品质 2「精良」= **8 件常规物品 / 3 个镶嵌位 / 15 次寿命 / `gem_cost = 30`**），8 件全部取自现有 42 个物品资源：`home_q1, home_q2, tool_material_q1, tool_material_q2, energy_q1, medical_q1, information_q1, electronic_q1`（六类，白/绿两档）；由 `tools/gen_series_content.gd` 生成（**改选材就改脚本里的 `PICKS` 再重跑**，不要手改 `.tres`）。

```gdscript
class_name SeriesDef extends Resource
@export var series_id: StringName = &""
@export var series_quality: int = 2              # 套系品质 1..4（核心 §4.1.1）；**不是**物品品质
@export var regular_count: int = 8               # 物品数（**全部为常规物品**）：品质 1–2 → 8；品质 3–4 → 12
@export var regular_items: Array[ItemDef] = []   # 引用 02 的 `ItemDef`（含 `rarity`）；长度必须 == regular_count
@export var socket_count: int = 3                # **该套系的常量**：品质 1–4 → 2/3/4/5
# ★ 本类型**不再有给装置预留的那一组位子**——**已随 D4 作废而删除**（核心 §16.10）：**装置既不带修正、也不绑定盒子、不限制次数 ⇒ 那组位子没有对象**
@export var unowned_weight_mult: float = 1.5     # 🔧 未拥有物品权重倍率（判定源 = 收藏口径 `collected`）
```

`[补充]` **配置校验（加载时）**：①`regular_items.size() == regular_count`；②每件物品 `rarity ≥ 1`（`0` = 永不产出 ⇒ `bad_rarity`）；③`socket_count` / `regular_count` 与核心 §4.1.1 的套系品质表一致，且 `socket_count / regular_count` 落在 **25%–40%**。理由：**二者**由同一品质共同决定，单独配置会产生"位子多于池子所能承受"的非法组合，C6 的 ≥3 断言将无从保证（P7 明确否决"只加位子、不同时扩大池子"）。**★ 权威归属（裁决）：`rarity ≥ 1` 这条规则的权威在 `02-item.md`（§3 / §5.2 V5）**——本处只是**执行点**（加载时校验），报同一枚原因码 `bad_rarity`；规则本身不在本文档定义。

### 4.2 `ItemDef`（**字段定义归 02**；本文只引用）

本文依赖的字段（**引用性说明，不是定义**）：`item_id`（`roll()` 产出的就是这个）／`display_name`／`category`（不参与抽取）／`quality`（★ v0.22 六档 1–6，演出分级）／`value`（`v`，EV / ρ 的输入，01 只传递）／**`rarity`（权重，≥1；★ v0.23：**与品质挂钩**——同类别内品质越高权重必须越低，V9 归 `02-item.md`）**／`size`（仓库占用，本文不读）。`ItemDef` 是**静态定义、不含玩家状态**（`instance_id` / `acquired_at` / `source` / `serial` 全在 `ItemInstance`，`count` 是派生值）；**"开出一个物品" = 产生一个新实例**。`[补充]` `category` 用 `StringName` 引用 `ItemCategoryDef`、不用 `enum`（R11：新类别必须可纯配置产出）。

### 4.3 `Box` / `ItemPool` / `Module` / `ModuleDef` / `ModuleCost` / `PoolState`

```gdscript
# ── Box：盒子（含两个并列数据 + 身份）；GameState 另持 pending_boxes 与全局兑现计数器 draw_index
class_name Box extends Resource
@export var box_id: String = ""                  # IUuid.v4()；与 instance_id 同类型、无转换
@export var series_id: StringName = &""
@export var item_pool: ItemPool                  # 【生成数据的凭证】——roll() 消费它
@export var modules: Array[Module] = []          # **定长**，长度恒 == item_pool.socket_count，空位为空项
@export var uses_remaining: int = 0              # ★ **每盒可变**（不是套系常量）：**总寿命预算**——发放时按该盒所属套系品质初始化 **10/15/20/25**（品质 1→10、2→15、3→20、4→25）；**镶嵌一个模块 −1、兑现一次 −1**（**两个消耗点共用同一个计数器**）；`0` = **归零即摧毁**
# ★ 消耗口径：**只有两个消耗点**（镶嵌一个模块 / 兑现一次），**各 −1**（`void` 也照常 −1，它就是"兑现一次"）；**归零 → 盒子立即被摧毁**（连同 item_pool / modules 一起消失）；**归零判定只看计数器 = 0**——**"装满位子 ≠ 归零"；"未开即毁"仍可达**：**权威三段见 §5.9**（本处不复述）。
@export var source: StringName = &""             # 来源任务 id（归因，见 03）
@export var location: StringName = &"warehouse"  # ★ v0.26：warehouse / mail（与 ItemInstance 同一取值域）
@export var size: int = 1                        # ★ v0.26：每盒固定 1 单位（记进同一份容量账）
@export var acquired_tick: int = 0
# 【关键】模块**不折进池子**：两者并列，池子的当前状态 = f(item_pool, modules)（核心 §4.1.2）

# ── ItemPool：该盒的物品池（事实来源之一，src/gacha/pool/defs/item_pool.gd）
class_name ItemPool extends Resource
@export var box_id: String = ""                  # 属于哪个盒子（与 Box.box_id 同一个值）
@export var series_id: StringName = &""          # 基础池的来源：引用 SeriesDef
@export var regular_count: int = 8               # ★ 冻结元数据：C6 的 ban_limit 由它派生
@export var socket_count: int = 3                # ★ 冻结元数据：该盒的位数，运行时不可变（C4）
@export var revision: int = 0                    # ★ 每次写入 +1
@export var base_items: Array[StringName] = []   # [补充] 内存中的解析结果（series_id → SeriesDef；**不逐盒落盘**）
@export var base_weights: Dictionary = {}        # [补充] 同上：由 `rarity` 归一化派生的基础权重（整数万分比）——**不逐盒落盘**
# ★ 落盘子集 = box_id / series_id / regular_count / socket_count / revision；**不含 modules、不含"编辑后的权重"**
# ★ 本类型提供 validate()（报 `bad_rarity`——`rarity == 0` = 永不产出 = **配置错误**）与 zero_bp_items()（查"取整成 0 bp"的物品）；**`rarity ≥ 1` 的规则权威在 02，本类型只执行、只引用**

# ── Module：一个已镶嵌模块的实例（挂在 Box.modules 上，defs/module.gd）★ 不含 `slot`（槽位 = 数组下标）；
#    模块是**消耗品**：**★ v0.19：拆卸什么都不返还**（旧口径"只返还 50% 材料"已作废，核心 §15 D8）；**留到盒子被摧毁**——摧毁前一直挂在该盒上、可编辑可拆卸，**摧毁时**才随盒消失；**不存在"模块库存"**。
class_name Module extends Resource
@export var module_id: StringName = &""   # 指向 ModuleDef（编辑规则蓝图）
@export var quality: int = 1              # 模块品质梯度（D13；制造时从 ModuleDef 复制）
@export var socketed_at: int = 0          # [补充] 镶嵌时刻（tick），供排序与回放；**不参与求值**

# ── ModuleCost（需求向量条目：类别 + 品质 + 数量；v0.17：04 的 DeviceCost 已删除）／ModuleDef（蓝图）
class_name ModuleCost extends Resource
@export var category: StringName = &""
@export var quality: int = 1
@export_range(1, 99, 1) var amount: int = 1

class_name ModuleDef extends Resource
enum OpType { BAN, BOOST, RECOVER }
@export var id: StringName
@export var display_name: String
@export var quality: int                       # 模块品质梯度（核心 D13）
@export var op_type: OpType
@export var targets: Array[StringName]         # 多目标；**必须指向池内物品**
@export var magnitude: float = 1.0             # BOOST 的倍数；BAN / RECOVER 忽略
@export var redistribute_mode: int = 0         # 0 = AUTO, 1 = TARGETED
@export var redistribute_target: StringName    # TARGETED 时的目标物品
@export var gold_cost: int = 0                  # ★ v0.19：**镶嵌该模块要消耗的金币数**（旧字段 `item_cost`（`Array[ModuleCost]` 物品需求向量）与 `ModuleCost` 类型**已删除**——模块不再消耗物品，核心 §16.14）
@export var exclusive_tags: Array[StringName]  # 互斥标记

# ── 派生状态（**不是第三个数据**）：由上面两者求值出的"池子的当前状态"。字段集**仅此**（+ box_id / 规模副本）；
#    **不含 `socketed`**（"模块在池子里"的形状已被核心否决）。
class PoolState:
    var box_id: String              # 本状态属于哪一个盒子
    var revision: int = 0           # 镜像 ItemPool.revision（07 的缓存键 = (box_id, revision)）
    var socket_count: int = 3       # 从该盒 item_pool 冻结（C4）
    var regular_count: int = 8      # 从该盒 item_pool 冻结（C6 的依据）
    var weights_bp: Dictionary = {} # item_id -> **当前**权重（**整数万分比**；**`Σ weights_bp + void_mass_bp == 10000`**）
    var void_mass_bp: int = 0       # 当前不可回收质量（同单位同精度；**每个池子各自累积**）
```

> **★ 裁决：`base_items` / `base_weights` 不逐盒落盘**：基础池是**套系模板**的东西，盒子只持**引用**；逐盒落盘会把同一份模板复制 N 份，并与 `SeriesDef` 形成**第二份副本**。载入时从 `series_id` 解析。**代价（明确写出，不是免费的）**：内容配置调整 `rarity` / 基础权重时，**所有存量盒子的基础池会一起变**——这是同一笔交易的必然结果，**不是 bug**（T17）。
> **★ 裁决 `box_id` 是正式字段**（字段集见上）：生成方式 = `IUuid.v4()`（**`String`**，与 `instance_id` 同源同类型，**不得存在任何 `StringName(...)` 转换点**）。
> **`item_cost` 的实例语义**：**制造（消耗）侧不需要反查**——需求是向量级，交 02 按 `(category, quality)` 挑实例并**原子销毁**；**拆卸（返还）侧需要反查**——一律调 `ItemService.resolve_item_id(category, quality)`，本系统**不得**自己构造 id 字符串（该映射的"唯一"由**配置校验器**强制）。理由：盲盒产出随机，`item_id` 级要求会让玩家卡在"我需要星尘但只开出晶核"。

### 4.4 `GachaResult`（本系统拥有）

```gdscript
class_name GachaResult extends Resource   # [补充] Resource 承载，便于按核心 §14.2.7 写入开箱日志
@export var ok: bool = true
@export var error: StringName = &""       # [补充] 纯函数不崩溃，用错误码返回
@export var series_id: StringName = &""
@export var box_id: String = ""           # 本次兑现的盒子身份（= Box.box_id，同类型、无转换）
@export var item_id: StringName = &""     # 抽中 void 时为空串哨兵（不产出任何物品）
@export var quality: int = 1              # 物品品质 1..6（白/绿/蓝/紫/金/红，v0.22）；void 时为 0
@export var is_void: bool = false         # 本次抽中空洞：仍**消耗一次使用**（`uses_remaining -= 1`——它就是"兑现一次"；**若因此归零，盒子随即被摧毁**）
@export var is_new: bool = false          # 是否新物品（**收藏口径 `collected`**）；void 时恒 false；**不驱动任何计数器**
## ★ v0.38：本次产出的**落位**（是否因仓库放不下而进邮件）——由 `redeem` 在提交后读 `transact` 的 `mailed`
## 回执写回。它是**布尔落位标志、不是 `location` 枚举**（`location` 归 02，本系统仍不认识它）；
## 只用于让 UI/演出能说出"这件进邮件了"（P5 产出不丢失 + 玩家要知道东西去哪）。void 时恒 false。
@export var mailed: bool = false
@export var probability: float = 0.0      # 本次所用分布中该结果的概率（void 时为 void_prob）
@export var seed: int = 0                 # 本次兑现的种子；即 source.box_seed
@export var draw_index: int = 0           # **全局单调递增**的兑现序号（不是"批次内序号"）
func to_source() -> Dictionary:           # [补充] 交付 02 的溯源三元组（核心 §4.2.1）：只提供，不创建实例
	return {"series_id": series_id, "box_seed": seed, "draw_index": draw_index}
```

> **`draw_index` 的来源**：取自本系统的**全局兑现计数器**（`GameState`，与 `pending_boxes` 同类），**每结算一次兑现 +1，跨批次 / 跨套系 / 跨存档载入均不重置**，随存档持久化（格式归 10）。**必须全局递增**：若每批从 0 开始，两批不同盒子的实例会拿到相同 `draw_index`，溯源与回放就会串。它不是概率状态，只是**兑现序号 / 幂等锚点**。**开箱日志**记 `{box_id, seed, series_id, pool_snapshot, item_id, quality, is_void}`（核心 §14.2.7）——**`pool_snapshot` 每次抽取各一份**（一个盒子可用 k 次、**两次使用之间池子可能被改过**，故快照必须**逐次抽取**留档，**不得**复用该盒上一次的那一份）；实例级溯源与日志通过 `(series_id, seed)` 对账，`box_id` 额外回答"这条日志来自哪个盒子"。**`ItemInstance.source` 不含 `box_id`**（归 02）——**两者不得互为主键**；**触发条件：若将来要做"逐盒归因 ρ"，才需要给 `source` 补 `box_id`**（已登记为 `02-item.md` §11 M10）。

### 4.5 接口：`PoolService`（唯一写入）与 `EvalService`（唯一求值）

```gdscript
# res://src/gacha/pool/pool_service.gd —— 本文件内唯一的池子写入方（**所有入口必须带 box_id**）
class_name PoolService

## 初始化：为新盒子产出 Box.item_pool（基础池副本），并把该盒 modules 填成**定长的空位数组**（发盒时由本系统调用；只取一份、**不构造内容**）。
static func init_pool(state: GameState, box_id: String, series_id: StringName) -> ItemPool

## 镶嵌：把 Module 写进该盒 modules 的**第 slot 位**（该位必须是空项）。玩家可指定**任意空位**；往**占用位**放必须**显式替换**，**不做隐式覆盖**。**★ v0.19：成本 = 一次 ItemService.transact([{ op=&"currency", kind=&"gold", delta=-gold_cost }])**（**金额 = 该模块的 `gold_cost`**）——**不再消耗任何物品**；**余额不足 ⇒ `currency_insufficient`、什么都不改**。
## ★ **前置（放在最前面）：已有一台设备**——**无设备 ⇒ 返回 `no_device`**，**不消耗任何东西、状态逐项不变**（§5.10）；**设备只是前置条件**（不是写入方、不参与抽样）。★ **v0.18：开盒还要过两关**——**等级门控 `device_level_low`** 与 **原石 `currency_insufficient`**（都在 `04` 的入口做，都在**事务之前**）。
static func socket(state: GameState, box_id: String, module_id: StringName, slot: int) -> Result

## 拆卸：把该盒 modules 的第 slot 位**置空**（定长长度不变）。**★ v0.19：什么都不返还**（旧口径"返还 floor(cost × 0.5) 材料的新实例"**已作废**，核心 §15 D8）⇒ **不产出任何实例、不需要空间预检、也不必进事务**。
## ⚠️ **serial 不是 grant 的参数**（第三位是幂等键）——把恒为 0 的 serial 写进去，会让所有返还共享同一个幂等键、第二次起被吞掉，**直接吃掉玩家资产**。
## ★ **只能拆"被摧毁前"的盒子**——**盒子被摧毁前都可拆**（含**两次使用之间**继续编辑）；**归零摧毁后**才不存在拆卸路径。**★ 拆卸不退还次数（D20② 已裁决）**：`unsocket` **不退还不补偿**那一次寿命（`uses_remaining` **不变**）、**只返还 50% 材料**（物品侧）——**"退还"与"返还"是两件事，不得混写**。
static func unsocket(state: GameState, box_id: String, slot: int) -> Result

## 试算：算出"若把 module_id 放进该盒第 slot 位"的**候选派生状态**；**不写入任何状态、不推进 revision**，走与 _rebuild 相同的计算路径（P6 实时预览 / 沙盒）。09 的演出层不得调用它。
static func preview_socket(state: GameState, box_id: String, slot: int, module_id: StringName) -> PoolState

## 只读三入口（核心 §4.1.2：**模块列表可以独立于池子被查看 / 替换 / 拆卸**，故 get_modules 是独立入口，而非"池子里的字段"）：
static func get_item_pool(state: GameState, box_id: String) -> ItemPool      # 取 Box.item_pool（凭证）
static func get_modules(state: GameState, box_id: String) -> Array[Module]  # 取 Box.modules（定长，空位为空项）
static func get_pool_state(state: GameState, box_id: String) -> PoolState   # 取当前状态（= f(item_pool, modules)，**不入档；不返回概率、不做算术**）
## 内部：**逐盒**重建派生状态（不对外暴露）。**绝不复用**"按 series_id 缓存的某一份池子"。
static func _rebuild(state: GameState, box_id: String) -> void

# 07 拥有的求值入口（本文只调用，签名以 07 §4.1 为准）
static func EvalService.evaluate_pool(pool_state: PoolState, series: SeriesDef) -> PoolEvaluation
static func EvalService.compute(state, box_id) -> {rho, m_bar, d_bar, b, sigma, pool_distribution, headline, attribution}

# 变更信号：**必须携带 box_id** —— 订阅方按 box_id 失效与重取，**不得**做"套系级"失效（否则同套系另一个盒子的缓存会被误清或串味）。
signal pool_changed(box_id: String, revision: int)
```

> **`preview_socket()` 是只读的**：走与 `_rebuild()` **完全相同**的计算路径（避免两套实现），但不落盘、不推进 `revision`、不触发缓存失效。
> **派生状态没有任何公开 setter**：只能由 `_rebuild()` 写入，而它的**唯一输入**是 `Box.item_pool` + `Box.modules`——这是 R4（头号 bug 源）的唯一防线。
> **命名纪律**：07 有**两个入口、形参名不同**——`evaluate_pool(pool_state, series)`（**签名不变**，本系统用）与 `compute(state, box_id)`（08 / 09 用，**本系统不调用**）。两者第一个形参**指同一份东西**（该盒池子的当前状态），但**不得**说"`compute` 的第一个形参叫 `pool_state`"，也**不得**把 `pool_state` 当成 `Box` 的字段名（`Box` 侧一律写 `item_pool` / `modules`）。

### 4.6 依赖方向铁律

```
本系统（写：PoolService）──▶ 07（算：EvalService）──▶ 抽取（roll）/ 展示（08）
```

**任何反向依赖都是缺陷。** 本系统**持有** `Box.item_pool` / `Box.modules`（数据归属），但**不得自行解读它们、更不得自行计算权重**——求值一律经 07。**写入方与求值方分离、二者不得混写**：`PoolService` 是**唯一写入方**（由两份数据推导当前权重），`EvalService` 是**唯一求值方**（权重 → 概率 / EV / ρ / `headline`）；`get_pool_state()` 只交出状态、不做任何算术。

## 5. 规则与公式

### 5.1 基础权重表与编辑规则（`rarity` 派生 + 零和）

| 物品 | 数量 | 权重 | 依据 |
|---|---|---|---|
| **全部物品**（每一件都是常规物品） | `regular_count`（品质 1–2 = 8，品质 3–4 = 12） | **`p_i = rarity_i / Σ rarity`**（**分母是全部物品的 `rarity` 之和**）；全部 `rarity` 相等时**退化为均等**（各 `1 / regular_count`） | C1，核心 §4.1 / §4.1.1 |
| 合计 | `regular_count`（8 或 12） | `1.00` | **未编辑池：全部物品共分 100%（`void_prob == 0`）**；编辑后：**物品概率之和 + `void_prob` 恒为 100%**（C1 / 核心 §5.6） |

**编辑操作（全部作用于某一个盒子的池子）**：**排除 `ban`** → 该物品概率归零（其基础权重成为 `freed_mass`）；**提升 `boost`** → `w[target] *= magnitude`，**增量必须从其他物品按比例扣除**（不存在"凭空增加概率"的模块）；**损耗 `loss`** → `freed_mass` 的 **40%** 落为 `void`（`recover_rate = 0.60` 可回收）；**零和** → 物品概率质量总量恒定；**回收 `recover`** → 挽回部分 `void`（第二切片，本版仅定义接口）。

| # | 硬约束 | 理由 / 落地 |
|---|---|---|
| **C1** | **零和**：**物品概率之和 + `void_prob` 恒为 100%**；整数口径 **`Σ weights_bp + void_mass_bp == 10000`** | 提升必须从别处抢，取舍才真实 |
| ~~**C3**~~ | ~~隐藏物品免疫~~ | **【已作废，见核心 §16.8】**（**行号保留、不重编号**，以免牵动全库对 C4 / C6 的引用） |
| **C4** ★ | **镶嵌位数由该盒所属套系品质决定（2/3/4/5）；在同一池（即同一盒子）内恒定、运行时不可变** | 功率门控（P7）：**同一个池子内没有任何扩容路径**；跨池复制只能靠**新模块的新成本**（核心 §7） |
| **C6** ★ | **排除物品数上限 = 常规物品数 − 3**（`ban_limit = regular_count − 3`；品质 2 即 5）；**任何池子至少保留 3 个可产出物品** | **防收敛下限**：位子再多（最高品质也只有 5 个），也**永远收敛不到单个物品** |

### 5.2 权重路径与重建流程（与 `EvalService` **共用同一份代码**）

```
① 基础权重    w_i = rarity_i / Σ rarity（**全部物品**；由 `rarity` 派生、**不是独立配置**）
② 未拥有 ×1.5  w_i *= 1.5（仅当 item_i ∉ collected，收藏口径，见 §5.2.1），随后把物品按比例归一化回原总质量
③ 模块编辑    ban → 0 ／ boost → ×N（增量从其他物品按比例扣除，零和）      ← 本文件的 PoolService
④ 空洞 void   被排除物品释放质量的 40% 落为 void_mass_bp（**物品质量总和 + void_mass_bp 恒定**）
──────────────  全部以**整数万分比**运算：**`Σ weights_bp + void_mass_bp == 10000`**（最大余数法保证精确）
→ PoolEvaluation（07 求值：**物品概率之和 + `void_prob` 恒为 100%**）
```

`PoolService._rebuild(state, box_id)` 与上面**严格对应**（**逐盒**重建，只算这一个盒子）：

```
0. 取两个**并列**输入：Box.item_pool（基础数据）+ Box.modules（定长数组，空位为空项）
1. revision += 1
2. 校验 modules 非空项（已镶嵌模块）的合法性（§5.2.3）
3. freed_mass = Σ 被排除物品的基础权重（取自 base_weights）
4. void_mass_bp = freed_mass × (1 - recover_rate)                 # 40%
5. 可回收部分按 redistribute_mode 分配：AUTO → 按基础权重给其余未排除物品；TARGETED → 全给 redistribute_target
6. 提升：w[target] *= magnitude
7. 断言（C4：**两件事都要断言到**）：a. 定长长度 modules.size() == item_pool.socket_count == SeriesDef(series_id).socket_count
   b. **已占用位数（非空项数）<= modules.size()** ← **这才是真正的守护**（只断言长度恒真）
8. 断言：可产出物品数 ≥ 3                                           # C6
9. 产出派生状态 PoolState（**`Σ weights_bp + void_mass_bp == 10000`**）——**不落盘**
```

> `[补充]` **步骤顺序被固定**（①→②→③→④，与 07 §5.1 一致）：顺序影响结果，固定顺序是求值可复现与归因可对账的前提；选此顺序是为了让"编辑 + 损耗"成为分布的最后一道工序，归因面板才能干净地说出"这 +0.42 来自模块、−0.08 来自损耗"（P2 / P6）。`void` 是这条路径的**产物**，不是抽样时的临时扣减。
> **★ 逐盒铁律**：`box_id`（**`String`**）必须是入参，**不得**由 `series_id` 推导；重建只作用在这一个盒子上，**绝不影响同套系的其他盒子**；**逐盒重建、绝不共用缓存**。
> `[补充]` **规范表示是整数**：`weights_bp` / `void_mass_bp` 一律**整数万分比**（**只有整数才能让 C1 的零和等式被精确断言**，也让存档往返字节级稳定）；浮点 `probs` 只在 07 归一化时出现**一次**——不得在别处另算一份浮点权重。
> **`M̄`（期望）随 `rarity` 配置变化**——**同一份物品清单、不同稀有度就是不同的经济**；极端差距会把最小的一件取整成 **0 bp**（用 `ItemPool.zero_bp_items()` 可查）。见 §11 **M10**。

### 5.2.1 裁决 11："未拥有"取收藏口径（×1.5 的判定源）

**判定源固定为 `10-progression.md` 的 `collected`（图鉴 / 收藏：开出来过就算拥有）。** 它与 **`is_new` 必须是同一个口径**——否则系统会自相矛盾：

| 若改用"当前持有"（或"当前仓库里有没有"） | 后果 |
|---|---|
| 玩家把某个**已经开出过**的缺口物品交付掉（`consume`）、转化掉，或产出溢出让同种实例落进**邮件** | 它从"持有 / 仓库"里消失 → ×1.5 重新把它加权；而**收藏口径在它首次被开出时就已经认为它出过了** |
| 结果 | 同一个物品**同时**被当作"已出"（`collected` 里有它）与"未拥有"（加权偏向它）→ **"图鉴认为已出、加权认为还没拥有"** 的自相矛盾；默认层分布与图鉴进度**互相打脸**（P1 当场失效） |
| 更糟的一层 | 分布会**随玩家每次交付 / 转化 / 领取而变化**——等于"**按玩家操作暗改概率**"（P1 / 铁律 7 明文否决） |

> ⚠️ **02 有一个名字相近但含义不同的接口：`find_unstocked_items()`**（含义是"**当前仓库里没有持有**"）。**它不是收藏口径，本系统不得用它（或任何持有 / 仓库口径）做 ×1.5**，理由就是上表。
> **第三条理由（最硬的一条）：堵住"把实例压在邮件里吃 ×1.5"**——若按仓库口径判"未拥有"，玩家只要**不领取邮件**，该物品就**长期吃 ×1.5 加成**，而它根本拿不出来用（邮件实例不可交付 / 装配 / 镶嵌 / 转化）。收藏口径下这条滥用根本不存在：`collected` 一旦记上就永久算拥有，**没有任何"把东西藏起来换加权"的操作空间**。**两个额外好处**：①`collected` **只增不减**，×1.5 只依赖"开出过哪些"，与持有多少、放在哪里完全无关；②它与"恒定 1.5"相容——按持有量调权会随玩家操作波动，那正是"按进度调权"的口子。

### 5.2.2 空洞 `void`：40% 损耗的落地与自限机制（C2）

```
freed_mass = Σ base_weight[banned]        void_mass = freed_mass × 0.4
```

**C2 的落地**：**蒸发的概率不消失，而是落为一个显式的零价值结果 `void`**——**物品概率之和 + `void_prob` 恒为 100%**。好处：损耗**可见**（直方图多一根柱子，"我把池子凿出了一个洞"）、**可计价**（`void` 的 `v = 0`，直接压低 `m_bar`，符合 P2）、**不失效**（归一化会把 40% 摊回其他物品，让 D6 这个主旋钮形同虚设）。**`void` 的工程表示 = `void_mass_bp`（整数万分比）。**

**抑制 R2（池子编辑过强）由 C2 的 40% 损耗承担**：

| 玩家若…… | 会发生什么 |
|---|---|
| 排除 1 个物品 | 该物品释放质量的 **40% 永久变成 `void`** |
| 排除到只剩 3 个物品 | `void_mass` 已累积到可观比例，**`m_bar` 显著塌陷**，ρ 下降 |
| 想把池子收敛到必出某个物品 | 做不到（C6 保证**至少保留 3 个可产出物品**），且代价是循环效率大幅下滑 |

**排除越多 → `void_mass` 累积越多 → `m_bar` 塌得越狠 → ρ 越低。过度排除是自我惩罚的。** 三条性质：**自限不是封顶**（`void` 不阻止排除，只让"排得越狠、循环越差"成为机制事实）；**随品质自动扩展**（位子多 ≠ 收敛容易，不需要为每档品质另设上限）；**不新增参数**（靠 C2 这条既有机制抑制 R2）。

> **`void_mass` 是每个池子各自累积的**：在盒子 A 里凿出的洞**不会**带到盒子 B——**每个池子各自漏各自的**。因此 `void` **不构成跨池约束**（跨池由**模块的金币成本**约束——★ v0.19：旧口径"D17 的模块物品成本"已作废，改为核心 **D25**），它约束的始终是"**这一个池子被排得有多狠**"。
> **⚠️ `void` 与 P5 的关系（写清，否则会被误"修"）**：P5 说"重复与过剩永远不是空手"，而抽中 `void` **确实不产出任何物品**。**P5 满足的路径不是"产出物品"，而是"演出层的补偿呈现"**（`09-presentation.md` §5.8 V5 的**两项**：池子损耗来源提示 + 盒已消耗确认）；`void` 是一次**纯粹的、无补偿的**空手——**这是最需要正视的代价**（核心 R15）。**因此「`void` 不产出物品」不是 P5 的违反**：P5 管的是"**重复与过剩**不得空手"，而 `void` **既不是重复、也不是过剩，它是代价**（自限机制的度量）。后来者若看到"空手"就去"补一个产出"，会同时破坏自限机制与 C2——**正确反应是先测 R15（尾部是否出现死墙）**。

### 5.2.3 合法性与冲突规则

> **编号不重排**：本表**保持 V1–V7 的编号**；作废条目**不删号、不重排**——**V 号被下游引用**（本文 §10.2 T7），重编号会让下游**指错对象**。

| # | 规则 | 违反时 |
|---|---|---|
| ~~**V1**~~ | ~~`targets` 不得包含隐藏物品~~ | **【已作废，见核心 §16.8】**（**编号保留、不重排**——下游 T7 按原号引用；**不得**改写成别的断言占用 V1） |
| V2 | 同一物品不得同时被排除与提升 | 拒绝镶嵌，UI 明确提示冲突源 |
| V3 | **已占用位数（= `modules` 非空项数）≤ `item_pool.socket_count`**（定长长度恒等，故要守的是"已镶嵌数 ≤ 位子数"）；`socket(box, module, slot)` 要求第 `slot` 位**为空项**，且玩家可指定**任意空位** | 拒绝：占用位需**显式替换**（先 `unsocket(box, slot)`），**不做隐式覆盖**；**替换 = 拆卸 + 重新镶嵌**，**拆卸不退次数** ⇒ 一次替换额外扣 1 次寿命（D20②） |
| V4 | `boost` 倍数不得超过 `boost_cap`（×3） | 配置期钳制并警告 |
| V5 | 物品被排除总数 ≤ `ban_limit`（**派生自 C6**：`regular_count − 3`） | 拒绝，保证至少 3 个可产出物品 |
| V6 | 互斥标记（`exclusive_tags`）冲突的模块不得共存 | 拒绝镶嵌 |
| V7 | **数组形状**：`modules.size() == item_pool.socket_count`、空位为空项、**非空项良构**（是合法 `Module`，其 `module_id` 能在 `ModuleDef` 注册表查到）。**"同一盒内唯一"无需检查**——定长数组"一个下标一项"，唯一性**结构上自动成立** | 拒绝，保证"位子"与"定位"自洽 |

> **所有非法操作必须"响亮地拒绝"，不做静默钳制。** 静默处理会让玩家以为自己成功了，从而对所有数字失去信任（P1）。

### 5.3 无保底（抽取无状态）

**一次抽取的概率就是公布的那个分布**——`roll(evaluation, seed)` **无状态**：不存在任何"必出"覆盖、不推进任何计数器，抽样**只有一条路径**（在 `PoolEvaluation.probs` + `void_prob` 上**全量抽样**）。**为什么**：保底是唯一一处"公布的概率 ≠ 实际每抽概率"的地方；删掉它，**P1 在每一次抽取上都严格成立**，**池子编辑成为概率的唯一决定者**（历史与理由见核心 §16.6）。

**代价（必须正视，不粉饰）**：①**全收集尾部无界**（唯一残存的偏向是 §5.2 的 ×1.5——**那是权重，不是保证**）；②**`void` 成了纯粹的空手**（补偿只剩演出层两项，§5.2.2）。**处置纪律（红线）**：**不得以"隐式必出"的形式把保底加回来**（例如"很久没出新物品就偷偷抬权"）——那会重新破坏 P1 的严格性；**先按"无保底"实测**，若确有死墙，替代机制必须**可公布、可查**（P1 / P6），可动旋钮见 §11 **G12**。

### 5.4 隐藏物品免疫（C3）：已作废

**隐藏款设定已整体删除**——池中**全部物品都是常规物品**，C3 的**保护对象不存在**（见核心 §16.8；**行号保留、不重编号**）。**留下的后果**：① **R2 的对策少了一条**——只剩 **C2 的 40% 损耗**与 **C6 的 ≥3 下限**；② **R15（尾部风险）缓解**——不再有"最难的、无法被编辑影响"的那一款，**残留风险 = "抬缺口很贵"**（核心 §12 R2 / R15）。

### 5.5 池子随盒子走（两个并列数据 · 派生状态 · 分池独立）

**"盲盒存在一个生成的物品的池子"——池子是盒子的属性，不是套系的共享状态**（核心 §4.1.2）。

| 层 | 归属 | 数量 / 形态 |
|---|---|---|
| **基础池模板**（产出哪些物品 / `rarity`） | `SeriesDef` | 每套系一份 |
| **`Box.item_pool`（物品池）** | **每个 `Box` 各一份** | **生成数据的凭证**；获得时是基础池模板的一份副本 |
| **`Box.modules`（模块列表）** | **每个 `Box` 各一份** | **定长数组**（长度 = `item_pool.socket_count`）；与 `item_pool` **并列**；**唯一作用方式是更改 `item_pool` 的状态** |
| **`Box.uses_remaining`** | **每个 `Box` 各一份** | **总寿命预算**：发放时按该盒所属套系品质取 **10–25**（**远大于镶嵌位 2–5**），**镶嵌一个模块 −1、兑现一次 −1**（**两个消耗点共用一个计数器**），`0` = **归零即摧毁**（盒子连同 `item_pool` / `modules` 立即消失）；**是寿命账本、不是概率状态**——不进 `PoolEvaluation`、不改分布，`roll()` 仍**无状态**（§5.6） |
| **池子的当前状态**（`probs` / `void_prob` / EV / ρ 的输入） | **派生值**：由 `PoolService` 求出、`EvalService` 求值 | **不入档**；载入时按盒子**逐盒重建** |

- **模块不是池子的一部分**：它是与 `item_pool` 并列的另一份数据——"换掉一个模块" = 换掉一项**作用于该池的编辑**，而**不是**"在池子里挖掉一块再补上"。**因此拆卸不会留下坑**：移除一项编辑，状态就是"少了那一项"的函数值；**全部移除时必然等于基础池**（`void_mass_bp == 0`）。
- **盒子在获得时拿到"基础池 `item_pool` 的副本 + 一个所有位皆空的定长 `modules`"**；**"未配置" = 所有位皆空**。**编辑（镶嵌）是之后的独立动作**，且**模块镶嵌即锁定在该盒**。
- **同套系的两个盒子可以有完全不同的池子**——这正是"分批"的来源：A 盒 `modules` 有非空项、B 盒所有位皆空 → **两者的当前状态、`probs` / `void_prob` / EV 各自独立、互不影响**（测试见 §10.2 T12 / T13）。
- **兑现只读取"被兑现那个盒子"的池子当前状态**；**`redeem`（经纯函数 `roll()`）**与 07 的默认层求值必须用**同一个盒子**的那一份。**不存在"该套系的池子"这种读法。** 切片期只有 1 个套系，但结构、存档与 UI 一律按 **N 套系 × M 盒**设计。

### 5.6 随机与可复现

```gdscript
# [补充] 与核心 §9 铁律 1 完全一致——入参里**没有**任何计数器：
#   给定同一 evaluation 与 seed，输出永远相同，**不存在任何跨次累计的状态**。
# 输入是"该盒自己的池子"——evaluation 由**被兑现那个盒子**的当前状态求值而来（本系统求状态 → 07 出概率）。
static func roll(evaluation: PoolEvaluation, seed: int) -> GachaResult
# ★ 上面是【纯函数那一层】；玩家动作入口是【有状态那一层】，两者不是候选名、不是一个东西：
#   ★ v0.18：多一个"本次原石成本"入参（**由 04 计价、本系统只负责扣**；**不给默认值**）：
static func redeem(state: GameState, box: Box, gem_cost: int, seed_override: int = -1) -> GachaResult
static func redeem_batch(state, boxes: Array, gem_costs: Array, k: int, seed_overrides: Array = []) -> Array[GachaResult]
# ★ 依赖方向 **`redeem` / `redeem_batch` → `roll`**；`redeem` 的职责链（写死，顺序不得调换）：
#   ① 校验（无设备 ⇒ `no_device`、**不消耗任何东西**，§5.10；v0.18：等级不足 / 原石不足在上层已被 `04` 拒）
#   → ② 求该盒当前分布（`_rebuild` → 07 求值）
#   → ③ 调 `roll(evaluation, seed)`（纯函数、无副作用）
#   → ④ **一次 `ItemService.transact([…])`**（v0.18）：`{ op=&"currency", kind=&"gem", delta=-gem_cost }`
#        ＋（非 void 时）`{ op=&"grant", … }`——**付费动作的两半必须同生共死**（void 时只有第一项）
#   → ⑤ **扣 1 次 `uses_remaining`，归零即摧毁盒子**（§5.9；**排在事务成功之后**）
```

- **`series_id` / `box_id` 都不是 `roll()` 的入参**（与核心 §9 铁律 1 一致）——它们只用于**日志与溯源**（`GachaResult.series_id` / `.box_id`，取自盒子本身），**不得**用来定位"该读哪份池子"。**`box_id` 是 `redeem(state, box, seed_override)` 的入参**（**有状态入口才有它**：它要定位"扣哪一个盒子的寿命 / 改哪一份派生状态"）——**两层职责不同，不得混写**。
- 内部步骤只有 `校验 → 全量抽样（probs + void_prob）→ 返回 Result`，**无任何副作用**（演出只播报，不得重抽）。`[补充]` **抽样算法与顺序固定**：累计概率 + 线性/二分查找，**物品序 = 全部物品的固定数组顺序**（`SeriesDef.regular_items`）→ 再接 `void`；禁用字典遍历顺序；`RandomNumberGenerator` 必须显式赋 `seed`，禁用 `randi()` / `randf()`。
- **`void` 的抽样规格**：抽样空间 = `evaluation.probs`（**全部物品**）**加上 `void_prob`**，总和恒为 1.0；`void` 段区间位置固定（置于物品序末尾）。抽中 `void` → `is_void = true`、`item_id = &""`、`quality = 0`、`is_new = false`、**不产生任何物品与实例**（不调用 02 的 `grant`），但**仍消耗一次使用**（`uses_remaining -= 1`——它就是"兑现一次"；**若因此归零，盒子随即被摧毁**），**也不推进任何计数器**。**因此 `void` 也没有落点**——它不会入库，也不会出现在邮件里。
- `[补充]` **`seed` 在兑现时刻生成并记录**（不预生成于盒子获得时）：否则"盒子先拿到手、池子之后才配置"在数值上不成立——**未兑现盒子的 `modules` 仍可增删**，`seed` 必须与**兑现那一刻的池子快照**成对生成、成对入日志。**两次使用之间 `modules` 仍可增删** ⇒ `seed` 与 `pool_snapshot` 必须**逐次抽取**重新生成（**每次抽取各一份快照**），**不得**沿用上一次那一份。兑现日志 `{box_id, seed, series_id, pool_snapshot, item_id, quality, is_void}`（**字段集以核心 §14.2.7 为唯一权威——逐字对齐、不得各自增删**）：**`void` 以 `is_void = true` + 空 `item_id` 落盘**，使"抽到空洞"可复现、可对账（持久化格式归 10）。**★ 为什么字段集只有这些**：**重放所需的确定性由 `pool_snapshot` + `seed` + 当时的 `collected`（收藏口径）三者提供**（分布 / 随机流 / 未拥有 ×1.5 的加权）——**一个没人能说清用途的字段不该留在契约里**（否则实现者会以为"重放还需要它"而多存一份没人读的数据）；**将来若确实缺什么，必须带着"定义 + 归属 + 用途"一起加回来**。

### 5.7 开盒前预告（R14 对策③）

**核心要求**：**只给保守下界，绝不给件数预测**——`N = floor(可用空间 ÷ 池内最大 size)`，文案"剩余空间**至少**还能放下 N 件"；**`k_batch` > N** 时追加"**超出部分会进邮件，不会丢失**"（**`k_batch` 的语义见 §5.7 / §7**）。**核心已明文禁止"本次将有 N 件进邮件"式表述**（件数预测会暴露"这次没抽到 `void`"、甚至反推大件，**违反 P4**）。

| 时点 | 能给什么 | 谁产出 |
|---|---|---|
| **开盒前** | ① **"本次将结算 `k_batch` 次使用"**（**`k_batch` = 本次结算的兑现次数，不等于盒子数**；已知，不是估计）；② **"仓库剩余空间至少还能放下 N 件本批盒子的产出"**，`N = floor(可用空间 ÷ 池内最大 ItemDef.size)`——**池内最大 `size` 取"本次要结算的那些盒子的池子当前状态"里最大的一个**（**每个盒子的池子可以不同**，且**同一盒可能被用掉多次**，故必须取**本次涉及的各盒最大 `size` 的最大值**，否则下界保证不成立）；③ `k_batch > N` 时追加"**超出部分会进邮件，不会丢失**" | 容量只读查询归 02；渲染与文案归 08。**本系统只提供 `k_batch` 与 `SeriesDef` 引用，不参与计算** |
| **开盒后** | **精确件数** `M` = 本次 `location == mail` 的实例数 → "**其中 M 件进了邮件**" | 由 02 依 `grant()` 的落点汇总；08 / 09 播报。**本系统不认识 `location`** |

**为什么 `N` 是可兑现的保证**：以池内**最大** `size` 为基准，**`k_batch` ≤ N** 时**任何**产出组合的总 `size` 都 ≤ 可用空间（`void` 只让件数更少）→ **必然全部入库，0 件进邮件**。**边界退化**：可用空间不足一个最大件时 `N = 0`，退化为"**仓库已满，本次产出会进邮件（不会丢失）**"。
**口径**：`可用空间 = warehouse_capacity − Σ(仓库内实例的 size)`（归 02）；`N` 只随**容量**与该盒池子的**可产出集合**变化——编辑改的是"开出什么"、**不改单件的 `size`**；但**把最大件排除掉会让 `N` 变大**。**单盒按"该盒自己的池子"算 `N`；批量结算 `k_batch` 次兑现（**`k_batch` = 本次结算的兑现次数**，涉及若干盒子、**同一盒可被用掉多次**；**与单盒预算 `k` 是两个不同的量，不得混用**）时按各盒分别算、取最保守的那个 —— `N = floor(可用空间 ÷ max(各盒池子的最大 size))`。** 绝不能沿用"套系池子"的那一个数。**本条是跨文档的上游口径**：`02-item.md` §9 / `08-ui-panels.md` R-20 / `07-economy-rho.md` §5.2 的 `size_max` / `n_cap` 均以本节为准。

**为什么不能在开盒前给出精确件数（三条，缺一即不可实现）**：①**产出件数本身是随机的**（每盒 1 件还是 0 件取决于是否抽中 `void`，`void_prob` 可算而单次结果不可知，P4）；②**每件的 `size` 与落点顺序是随机的**（进不进邮件取决于这一件的 `size` 与**当时**的剩余空间，逐件判定只能边抽边定）；③**精确件数会泄露单次悬念**——"3 件进邮件"直接暴露"这次没抽到 `void`"，与 P4 直接冲突。因此预告**只允许**停留在"**容量**"这一个维度上。

### 5.8 替换：本作最锋利的一层决策（位次稀缺 + 模块是消耗品）

**在同一个盒子的池子里**，镶嵌位恒定、不可扩容，所以**不存在"再装一个模块"这个选项**。玩家每一次镶嵌都在回答：**我要把这个盒子里的谁换下来？** —— 确切含义是"**换掉该盒 `modules` 里的一项编辑**"，而**不是**"在池子里挖掉一块再补上"。**★ 因此"换掉谁"不再是能随意试错的动作（D20② 已裁决：拆卸不退还次数）**：**替换 = 拆卸 + 重新镶嵌**，**拆卸本身不再扣寿命、也不退还那一次** ⇒ **每次替换都要从该盒的寿命预算里再扣 1 次**（该位子历史累计 **2 次**：原装 1 + 新装 1）；**★ 分账（裁定⑬，唯一权威写法）**：**不变式**：**`镶嵌总次数（含替换） + 兑现次数 + uses_remaining == k`**。**装满位子后剩下的 `d = k − 位数`（8 / 12 / 16 / 20）由"替换"与"开盒"分账**——**每替换一次就少开一次盒**（**不替换时 `d` ∈ 8–25**：**满配时每档最小 = `k − 位数` = 8 / 12 / 16 / 20**、**未配置时 `d = k` = 10 / 15 / 20 / 25**；**替换越多 `d` 越小、直到 `d = 0`**）。由此：**装满后再替换的上界 = `k − 位数`**（**8 / 12 / 16 / 20**，此时该盒**一次都没开过就被摧毁**——**可达性口径见 §5.9**）；**只反复替换同一个位子的上界 = `k − 1`**（**9 / 14 / 19 / 24**）——**这是"推论 + 前提"，不是设计数值**：**前提 = "其余位子一个都不开"**（只装 1 个、然后反复替换那一个位子）；**它不得进任何 T 断言**。**⚠️ 禁把 8 / 12 / 16 / 20 抄成"每盒可替换次数"常量**（它只是**装满前提下的推论**）；**替换次数一律按不变式与上述两个上界算**——**不得写成任何区间式的"每盒约能换 N 次"口径**（**四档上会失真**）。

> **在此之前还有一层前置决策：这个盒子值不值得配置？** 因为**模块镶嵌即锁定进这个盒子**（进入该盒 `modules`），而**拆卸只能从盒子上拆、且什么都不返还**（★ v0.19：核心 §15 D8）：

| 玩家的判断 | 后果 |
|---|---|
| **值得配置** | 花掉 N 个模块的**物品成本**，换**这个盒子**（且只是这个盒子）的高质量产出（**同一笔投入覆盖该盒 `d` 次抽取**——**`d = k − m`**（`k` = 该盒**初始寿命** 10–25、`m` = 该盒**含替换在内**的镶嵌次数、**历史累计、不受位数封顶**）：**不替换时**每档最小值 = `k − 位数` = **8 / 12 / 16 / 20**（**逐档区间 8–10 / 12–15 / 16–20 / 20–25**，见 §6），**未配置时 `d = k` = 10 / 15 / 20 / 25** ⇒ **不替换时 `d` ∈ 8–25**；**替换越多 `d` 越小、直到 `d = 0`（未开即毁）**），**每镶嵌一次就少开一次盒**；§5.9） |
| **不值得配置** | 让它以**基础池**被兑现即可——**没有任何配置被浪费** |
| **配置了却先去开别的盒子** | 模块**留在原盒**（已锁定），不会消失，但**也不会跟着别的盒子走**：那个盒子的池子**依然必须是它自己配置的** |

> 这三行是"燃料还是引擎"那层替换决策在**盒子尺度**上的延伸，也是"分批"的真正来源：**配置好的盒子先开，没配置的盒子按基础池开**。这层取舍的代价由 **`ModuleDef.gold_cost`（★ v0.19：旧口径"D17 单个模块的物品成本"已作废）** 标定——**它是 P7 的实际执行者**（§11 M9）。

**配套硬要求**：

- **镶嵌界面必须显示将被换下的模块**及其效果损失（R10）；**必须显示"正在配置的是哪个盒子"**，并写明"**模块将锁定进这个盒子、配置下一个盒子需要新的模块**"。
- **拆卸**：把该盒 `modules` 的第 `slot` **置空**（**定长长度不变**）。**★ v0.19：拆卸什么都不返还**（不返还金币、也不返还物品 ⇒ **不产出任何实例**）——旧口径"返还 50% 材料"与随之而来的"返还实例 UUID / `serial == 0` / 空间预检"**整条作废**（核心 §15 **D8** / §16.14）；`source.kind = &"refund"` 因此**失去调用方**（保留为保留值，墓碑见 `02-item.md`）。**盒子被摧毁前都可拆**（**两次使用之间也能改**——模块留到盒子被摧毁）；**归零即摧毁**：盒子连同它的 `modules` 一同消失，**此后**没有拆卸路径、也没有返还（T14）。**★ 拆卸不退还次数（D20② 已裁决）**：`unsocket` **不退还、也不补偿**那一次寿命（`uses_remaining` **逐项不变**）——**★ v0.19：也不再返还任何物品 / 金币**（核心 §15 D8）；因此**替换净扣 1 次寿命 ＋ 再付一次新模块的金币**。
- **★ 模块是消耗品——不存在"模块库存"。** **★ v0.19：镶嵌付出的是金币（`gold_cost`），拆卸什么都不返还** ⇒ **模块本体不回到库存、也不可能被搬到别的盒子**（本系统**不提供**任何"模块仓库 / 回收再用"接口）。**为什么必须写死**：若本体可回收再用，同一个模块就能在多个盒子上**轮流使用**——"配置 N 个盒子需要 N × 位数个模块"当场失效，**P7 唯一的跨池锚点随之消失**（v0.19 起那个锚点是**金币成本**，见核心 §15 **D25**）。
- **★ v0.19：镶嵌的成本 = 一次 `transact([{ op=&"currency", kind=&"gold", delta=-gold_cost }])`**（**金额来自模块字段**；余额不足 ⇒ `currency_insufficient`、整体失败）；**不再有任何物品侧条目**（旧口径"任一 `item_cost` 条目实例不足即整体失败"作废）。**替换 = 一次 `socket`（扣金币）+ 一次 `unsocket`（纯池子变更）**——**"拆旧"不再产生任何物品侧变更**，因此**不再需要那种"物品侧整体回滚"的复杂回滚面**；**★ 不承诺跨系统原子性**（裁决 13）：`transact()` 只覆盖物品侧（含资源），本系统侧状态不在其中。
- **★ v0.19：拆卸不再有"放不下"这件事**（旧口径"返还装不下 ⇒ 拒绝整个拆卸 + 空间预检"**整条作废**，裁决 17 在拆卸这一半**失去对象**）。**镶嵌侧也不做空间预检**——它只消耗（金币）不产出，不因仓库满而失败；**开盒的产出仍按"被动产出"分流**（放不下 ⇒ 进邮件）。
- **可消耗的只有仓库内实例**：制造只挑 `location == warehouse` 的实例，**邮件实例不可用于镶嵌**；`count()` 只统计仓库实例，本系统**不自行读 `location`、不自行统计**（否则会造出第二个事实来源）。**守恒口径以全部实例（含邮件）为准**——`count()` 只是带 `location` 过滤的查询，**不得**写进任何守恒等式。
- **禁止提供任何增加镶嵌位的接口**，也**禁止任何"把已镶嵌模块移到别的盒子 / 复制到别的盒子"的接口**（P7 的代码层体现，见 T4 / T13）。

### 5.9 位次语义与"一个盒子"的池子生命周期

```
[盒子创建：item_pool = 基础池副本；modules = 定长全空位；uses_remaining = 按该套系品质 init（10/15/20/25）＝ 总寿命预算]
    ├── 镶嵌一个模块（uses_remaining −1）──▶ [已配置] ──继续镶嵌（每次再 −1）──▶ [已配置]
    │                              └─── 拆卸（把该位置空；**不退次数**，D20②）───▶ [未配置：所有位皆空]
    └──────────────────────────────────────────────────────▶ [未配置：状态 = 基础池（void_mass_bp = 0）]
[已配置 / 未配置] ──兑现（uses_remaining −1）──▶ [盒子仍留在清单：modules 仍挂在该盒上、可继续编辑]　★ 任一消耗点（镶嵌 或 兑现）使 uses_remaining 归零 ⇒ 立即进入终态 ──▶ [盒子连同 item_pool 与 modules 被摧毁]（终态：池子随盒消失，无返还；归零判定只看计数器 = 0，"是否兑现过"不参与判定）
```

**状态不是"存在池子里的东西"，而是 `item_pool` + `modules` 的函数**：全部拆卸后 `modules` **所有位皆空（已占用位数 = 0）**，状态**必然**回到基础池（`void_mass_bp = 0`）——**注意：定长数组的"空"不是 `[]`**（长度永远 == `socket_count`，"空" = **每个下标都是空项**）；因此不需要任何"补回来"的动作，也不会出现"不可逆的污染"（§5.8 的可逆承诺是**结构性**的）。**这个状态机是"每个盒子一份"的**——状态迁移只发生在**一个盒子内部**，不跨盒、不共享；`item_pool.socket_count` 按该盒所属套系品质取值，`modules` 的**定长就是它**（C4）；**两个同套系的盒子位子数相同，池子内容却可以完全不同**。**这个状态机在盒子被摧毁前持续**——两次使用之间仍可镶嵌 / 拆卸（模块留到盒子被摧毁），**任一消耗点（镶嵌 / 兑现）使 `uses_remaining` 归零就立即进入终态**（**判定只看计数器 = 0，与"是否兑现过"无关**）。**★ 可达性的权威口径（本文件只在此处写一次；别处一律指针到本节）**：**① 作废的只是那条具体路径**——**"把镶嵌位装满 ⇒ 预算归零 / 烧光"已不成立**（**位数 2–5 < 预算 10–25** ⇒ 装满最多扣 2–5 点，**不替换时 `d` ∈ 8–25**（**满配时每档最小值 = `k − 位数`** = **8 / 12 / 16 / 20**；**未配置时 `d = k`** = **10 / 15 / 20 / 25**））；**② "归零判定只看计数器"这条规则仍然成立**，**与"是否兑现过"无关**；**③ "从未兑现就被摧毁"仍然可达**——**替换不占新位子、但计入 `m`**（**替换 = 拆卸 + 重新镶嵌，拆卸不退还那一次**）⇒ **反复替换可把 `m` 推到 `k` ⇒ `d = 0`**（**合法路径**，**代价 = 该盒一次都没开过就没了**）。

### 5.10 设备是硬门槛、也是这两个动作的入口：没有设备既不能开盒也不能装模块（裁决）

**设备（04）= 这两个动作的入口发起方**（**★ v0.17**）：**① 开盒 `redeem()` / `redeem_batch()`（链首，§5.6）与 ② 装模块 `socket()` 都必须先有一台设备**——**玩家侧先经 `04` 的薄入口**（`DeviceService`：**链首校验门槛 ⇒ 转发本系统的入口**；**它只做校验 + 转发，不新增参数、不改返回类型、不改任何语义**）；**没有设备 ⇒ 两者一律被拒绝**——**原因码 `no_device`**（与 `bad_rarity` 同级登记、并列交付 08 渲染；§4.4 `GachaResult.error` / §8 表"错误码"是同一枚码）。**本系统保留同一枚码的兜底校验**（防止绕过 `04` 直呼本系统；**判定只有一份实现**：`DeviceService.has_device()`）。**开局由新游戏初始化路径写入"持有一台基础款装置"这个事实**（**基础款一件；★ v0.17：设备没有品质档位**——**本文件不得发明任何数值**）——**否则玩家永远是 0 台**：**开盒需设备 → 装置没有第二个来源**（**v0.17 起不再由物品制造**）⇒ 循环的第一步走不动。**★ 归属（裁定㉜，只写到"层"）**：**`10`** = **在新游戏初始化路径写入该事实、并由存档层负责落盘 / 读回**（`devices` 入档；**缺键补发、空数组报错拒绝**）；**`04`** = **定义 `DeviceDef`（只剩身份 + 展示）与"基础款"的 id 常量、并提供两个动作的入口**，**不发放、不写档、不写任何池子 / 寿命数据**；**`01`（本系统）** = **执行这两个动作 + 兜底校验 `no_device`**，**不发放、不持装置、不落盘装置**；**`03` = 完全不涉及**。

**失败语义（写死，与"校验失败不消耗寿命"同一条纪律）**：**★ v0.18 三种拒绝**——**无设备 ⇒ `no_device`；等级不足 ⇒ `device_level_low`；原石不足 ⇒ `currency_insufficient`**（后两者由 `04` 的入口判定，`01` 侧对 `no_device` 做兜底）；**绝不消耗任何东西**（**原石余额 / `uses_remaining` 逐项不变**）；**原子**——`item_pool` / `modules` / `uses_remaining` / **实例列表**逐项不变、**不产生任何副作用**；**禁止"先扣后补"**（不得先扣 1 点寿命或 1 点原石再回滚——存档断点上会留下不一致）。★ **v0.18：`gem_cost` 的扣除与实例产出在同一次 `ItemService.transact()` 里**（§5.6 的职责链 ④）——**任一半失败 ⇒ 整批不生效**（原石一分未扣、无实例）。

**能力边界不变**：**`PoolService` 仍是池子数据的唯一写入方**、**`ItemService`（02）仍是原石余额与实例列表的唯一写入方**、**`GachaService.redeem()` / `redeem_batch()`（有状态入口）与纯函数 `roll()`** 及 `EvalService` 的分工不动——**设备是前置条件 + 这两个动作的入口（v0.17 起）；★ v0.18 起它还是"计价者"**（`open_cost()`）：**它不是写入方、不进 `PoolState`、不参与 `roll()` 的抽样**（`roll(evaluation, seed)` 的签名与入参**不变**）。★ **v0.18：开盒的成本入参由 `04` 显式传入**（`gem_cost`）——`01` **不读设备、不算折扣**；**唯一的变化是这条职责链多了一个入参、以及 ④ 变成一次事务**。

**设备的持有与准入口径（★ 可回滚的默认 + v0.18 的回滚点）**：**`has_device()` 判定无参——"持有至少一台设备"即可**（**不得**写成"为这个盒子找一台设备"式带绑定的措辞）；**一台设备是通用耐用工具**：**不绑定盒子、不限制服务次数、不会被消耗、不会损耗、不可离开玩家**——**这是"开局写入一台"这个解法的前提**。**★ 本条标为"可回滚的默认"**：**若将来改为"设备绑定盒子 / 有服务上限"，只需把判定入口改成带 `box_id` 的形式**——**★ v0.18：这个回滚点已经被"等级门控"触发**：**开盒侧的判定必须知道"是哪个盒子"**（比较该盒套系品质 vs 设备等级上限）⇒ **现在是两个函数、同一份数据**：`has_device(state)`（**镶嵌侧**，无参，语义不变）与 **`can_open(state, box)`（开盒侧，带盒子）**。**两者的实现仍只有一处**（`DeviceService`），**不是两份规则**。**现在不实现"绑定到盒子上"、不实现任何"离开玩家"的路径、不引入耐久 / 损耗参数。**

## 6. 参数表（推荐值 + 调参旋钮标记）

🔧 = 调参旋钮；🔧🔧 = 主旋钮；标"红线"者不可调，改动即破坏 C1 / C2 / C4 / C6。**（C3 已作废，见 §5.4。）**

| 参数 | 字段 / 位置 | 推荐值 | 性质 | 说明 |
|---|---|---|---|---|
| 套系品质 | `SeriesDef.series_quality` | **1..4**（切片取 **2**） | 内容驱动（里程碑解锁） | 决定 `regular_count` / `socket_count` / 物品品质区间；**不得靠消耗物品或重复开盒提升** |
| 物品数量 | `SeriesDef.regular_count` | **8**（品质 1–2）、**12**（品质 3–4） | 随套系品质固定 | 同一套系内恒定、运行时不可变 |
| **稀有度** | **`ItemDef.rarity`** | **需切片实测标定**（核心 **D19**） | 🔧🔧 | **权重、越大越常见、必须 ≥ 1**；`p_i = rarity_i / Σ rarity`（**全部物品共分 100%**）。同一份清单、不同稀有度就是不同的经济（§11 M10） |
| 物品概率总和 | 派生（由 `rarity` 归一化） | **物品概率总和 + `void_prob` 恒为 100%** | **红线 C1** | **全部物品共分 100%**；整数口径 **`Σ weights_bp + void_mass_bp == 10000`** |
| 未拥有物品权重倍率 | `SeriesDef.unowned_weight_mult` | **1.5** | 🔧 | 只改物品内部相对比例；判定源 = **收藏口径 `collected`** |
| **镶嵌位数量** | `item_pool.socket_count` | 随该盒所属套系品质：**2 / 3 / 4 / 5**（切片品质 2 = **3**） | **该池（盒）的常量** | **C4**：同一池内恒定、运行时不可变；位子与池子必须同步长——`socket_count / regular_count` 落在 **25%–40%**，否则高品质套系会被收敛（R2 从后门回来） |
| 排除损耗率 / 回收率 | `recover_rate` | **0.60**（即损耗 40%） | 🔧🔧（核心 D6） | `void_mass = freed_mass × 0.4`；ρ 与 R2 的主旋钮；`recover` 覆盖它 |
| 提升倍数上限 / 排除数上限 | `boost_cap` / `ban_limit` | **×3**（D7） / **`regular_count − 3`**（品质 2 → 5） | 🔧 / **派生自 C6，不是旋钮** | 单物品提升上限 ／ 保证至少 3 个可产出物品 |
| ~~拆卸返还率~~ | `unsocket` | **0（什么都不返还）** | **★ v0.19（核心 D8 改判）**：旧值 **50%** 已作废——**金币不退、物品也无从退**；**拆卸不再产出任何实例** ⇒ **无需空间预检、无需事务**。**⚠️ 仍不退还寿命次数**（D20② 不变）。★ **连带**：`source.kind = &"refund"` **失去调用方**（保留为保留值；`02-item.md` 记墓碑） |
| 重分配默认模式 / 切片模块数 | `redistribute_mode` / `ModuleDef` 内容量 | `AUTO` / **6–8 个** | 固定 / 内容 | 按基础权重分配 ／ 覆盖 BAN 与 BOOST，含 1 组多目标排除 |
| **单个模块的成本（★ v0.19 改口径）** | **`ModuleDef.gold_cost`（金币数）** | **需切片实测标定**（核心 **D25**；**D17"物品成本"已作废**） | 🔧🔧 | ★ **最关键的数字、P7 的实际执行者**（**但锚点比旧版弱**——金币可由任务重复赚取，实测要盯"复制是否仍有阻力"）。⚠️ **本行以下残余的 `d` / `C/d` / `N̄` / `USES_PER_SOCKET` 论述整体作废**（它们服务的是"模块的物品成本"，而**模块不再消耗物品**——核心 §15 **D17 作废** / §16.14 / 07 §11 **E10**）：标定过低 ⇒ 配置被复制到大量盒子、**P7 实质回归**；过高 ⇒ 只配得起少数盒子、per-box 池子退化。见 §11 M9。**⚠️ `uses_remaining` 是「总寿命预算」（镶嵌 −1 / 兑现 −1，初始 10–25）⇒ **定义式 `m + d == k`**（`m` = **含替换在内的镶嵌次数**、`d` = 实际开出次数）——**每装一个模块就少开一次盒**，故摊薄用 **`d = k − m`** 而非 k：`N̄(box) = M̄(box) − C(box)/d`——**⑯ `d` 的写法（全局约定）**：**一般情形只写符号式 `d = k − m`**（`m` = **历史累计镶嵌次数、含替换、不受位数封顶**）⇒ **`d ≥ 0`**；**凡写具体数值的 `d`，必须同时点明"不替换"前提**——**不替换时逐档区间**：**品 1（`k`=10、位 2）8–10 · 品 2（15、3）12–15 · 品 3（20、4）16–20 · 品 4（25、5）20–25** ⇒ **全体（不替换）`d` ∈ 8–25**、**每档最小值 8 / 12 / 16 / 20**；**替换推高 `m` ⇒ `d` 可低于 8、直到 `0`（未开即毁）**。**⑰ `d = 0` 的 `N̄`：不给回退值**——**不取 `d = 1`、不取 `0`、不取 `−∞` / 空值**；**`N̄` 的定义域 = `d ≥ 1`**，**`d = 0` 的盒子整盒排除**（**该盒的 `M̄` 与 `C` 都不进任何分子 / 分母**）；**但要明写成代价**：**`C` 是纯沉没成本——白烧模块材料 + 白烧一次开盒机会**，**这正是 D20② 想要的惩罚**，**不是需要兜底的边界情况**。**⚠️ 标定基线位移比旧数值时更严重**：**`k_new = 5 × k_old` 逐档成立** ⇒ **预算恰为旧基线的 5 倍**（**来源公式：该盒初始寿命预算 = `USES_PER_SOCKET` × 镶嵌位数**，`USES_PER_SOCKET` = 5——**平衡旋钮：改它即改 D17 的标定基线**；**不得写成 `5 × (quality + 1)`**；核心 §4.1.1），**同一 `m` 下 `d` 也随之放大到接近 5 倍**（**不是精确 5 倍**——`− m` 项没变）；**沿用 v0.10 旧标定 ⇒ P7 唯一的跨池经济锚点实质归零**（核心 §15 D17）。**R2 的"镶嵌花寿命 ⇒ 得到缓冲"已撤回**（代价小、**不构成有效缓冲**）、**R15 的缓解幅度按 `d = k − m`（**不替换时 8–25；替换越多 `d` 越小**）修正**。**替换也是镶嵌且不退还**（替换 = 拆卸 + 重新镶嵌，**拆卸本身不再扣寿命、不退那一次** ⇒ **每替换 1 个位子再扣 1 次寿命**；`m` 已含替换，**不新增符号**）。**★ D20 ①②③ 全部已裁决（整条关闭）**：**① 摊薄口径 = `C/d`（`d = k − m`）**——`C/k` 是**已作废的旧写法**（只在 `m = 0` 时二者相等）；**② 拆卸不退还那一次**（`uses_remaining` 不变）；**③ 存档缺键按品质补齐**（品质 1–4 → 10/15/20/25；**仅缺键才补，键存在时一律用存档值——哪怕它是 `0`**，`0` 是"已用尽"的合法状态；`schema_version` **仍 v5**）** |
| RNG / 抽样顺序 | `RandomNumberGenerator` / 固定序 | 显式 `seed` / **物品序 → `void`** | 固定 | `[补充]` 跨平台可复现。**物品序 = 全部物品的固定数组顺序** |

**`item_pool.socket_count`、`recover_rate`、`ItemDef.rarity`、模块成本（★ v0.19：= `ModuleDef.gold_cost`，核心 **D25**；**D17 作废**）是四个最重要的数字**：它们共同决定 ρ 的上限、R2 的强度与 §5.8 替换决策的锋利度；**前两个管"单个池子"的强度上限（结构性、不可绕过），后两个管"池子长什么样、有多少个池子被配置过"（经济性）**——**四者都必须在切片阶段用真实手感测出来，不得拍脑袋写进配置。**

## 7. 流程 / 状态机

**A. 镶嵌 / 替换 / 拆卸（本文件内的池子编辑）**

**前置校验（链首）：已有一台设备**（无设备 ⇒ **`no_device`**、**不消耗任何东西**、`item_pool` / `modules` / `uses_remaining` 逐项不变；§5.10；**★ v0.18：镶嵌不花原石、也不看设备等级**——等级门控只作用于"开盒"）→ 选择**目标盒子** + 模块 + 槽位 → 合法性校验（§5.2.3，非法即**响亮拒绝**并指明冲突源）→ 该位已占用？则先显示"将被换下"并要求**显式确认**（**不做隐式覆盖**）→ `PoolService.socket(state, box_id, module_id, slot)`（**★ v0.19：成本 = 一次 `transact([{ op=&"currency", kind=&"gold", delta=-该模块的 gold_cost }])`——不再消耗任何物品**；**同时从该盒 `uses_remaining` 扣 1 点——归零即摧毁该盒**）→ `_rebuild(state, box_id)`（`revision += 1`）→ **`pool_changed(box_id, revision)`** → 07 缓存失效（键 `(box_id, revision)`）→ 08 六面板刷新（**默认层两数字立即变化，仅针对这个盒子**）→ ★ 模块**进入该盒 `modules`**、锁定在这个盒子（该盒施工台清空；配置**下一个盒子**需要**新的模块**）。

**拆卸**：`unsocket(state, box_id, slot)` —— **★ v0.19：只把该位置空**（不返还任何物品 / 金币、不产出实例）⇒ **不再有空间预检、也不必进事务**（旧口径"先预检、再事务里置空 + 返还 50% 材料"**整条作废**，核心 §15 D8）→ `_rebuild` → 信号。**只对"被摧毁前"的盒子可用**；**拆卸不退还次数**（`uses_remaining` 不变，＝核心 §15 D20②）⇒ **替换净扣 1 次寿命**；★ **v0.19：替换还要再付一次新模块的金币**（旧模块的金币**沉没**）。

**B. 兑现（抽取侧）**

```
[盲盒获得（03 的任务奖励 / 10 的解锁发放）]
      │ grant_box(series_id, count, source)  ← 每个新盒子：生成 box_id（IUuid.v4()）+ init_pool() 复制基础池 + 定长空 modules + 按套系品质 init 的 uses_remaining（10/15/20/25，＝总寿命预算：镶嵌 −1 / 兑现 −1）
      ▼
[囤积清单 pending_boxes；**每个盒子各带一份池子、自己那份模块列表与 `uses_remaining`**]
      │ redeem(state, box, gem_cost, seed_override)  ← **有状态入口**（批量版 `redeem_batch(state, boxes, gem_costs, k, seed_overrides)` = 同一链条做 `k_batch` 次）；**前置校验（链首）：已有一台设备**（无设备 ⇒ **`no_device`**、**不消耗任何东西**、状态逐项不变；**★ v0.18：等级门控与原石预检由 `04` 的入口先做**——`device_level_low` / `currency_insufficient`，同样不消耗；§5.10）；兑现**哪个盒子**是玩家决策（决策内容 = "给哪些盒子配置好了"）；**一次兑现的两笔成本：总寿命预算 −1 点**（`uses_remaining -= 1`，**归零即摧毁盒子**）**＋ 原石 −`gem_cost`**（★ v0.18：**与实例产出同一次 `02` 事务**）；**`void` 也照常 −1 寿命、照常付原石**
      ▼
[本系统求该盒当前状态（_rebuild）→ 07 求值成 PoolEvaluation → **纯函数层 `roll(evaluation, seed)`** + 覆盖 void 的抽样]
      │ ──校验失败（含**无设备 `no_device`** / **等级不足 `device_level_low`** / **原石不足 `currency_insufficient`**）──▶ [拒绝：**不消耗寿命点、不扣原石**（`uses_remaining` 与原石余额不变）、不发物品、`item_pool` / `modules` 逐项不变（原子）]
      ▼
[GachaResult（**先结算后演出**）] → [演出（09，可跳过；只播报、不得重抽；**只反映这一个盒子的池子**）]
      │ 提交（唯一副作用段）
      ▼
物品入库：ItemService.grant(item_id, source)（**由 02 创建实例并判定落点**；本系统不创建、不持副本、**不感知 location**）
｜void 例外：不入库、不产生实例 ／ 图鉴标记(10) ／ 开箱日志(01 + 10)　← **无计数器可推进**（§5.3）；**归零判定**：本次结算后 `uses_remaining == 0` ⇒ **盒子立即被摧毁**（连同 item_pool / modules 从清单移除），**未归零则盒子留在清单里、可继续编辑**（**镶嵌归零同样立即摧毁**，见 §5.9）；**`pool_snapshot` 每次抽取各一份**
```

**提交段只覆盖物品侧的产出交付**：落点判定与**盲盒的发放（`grant_box`）、每盒 `uses_remaining` 的扣除（镶嵌与兑现两处）**不在同一个跨系统事务里**——**不承诺跨系统原子性**，一致性靠**各自幂等键 + 重放**（本系统侧的锚点是全局 `draw_index` 与 `instance_id`）。**本系统不实现、也不假设任何跨系统回滚。**
**落点分支（裁决 17）**：`grant()` 自己决定"入库还是进邮件"——**被动产出（开盒）放不下 → 进邮件，绝不丢弃**（P5）；**主动操作（转化 / 拆卸返还）放不下 → 拒绝整个操作**，因为主动操作会销毁源实例腾空间、产物若进邮件就是**净损失可用持有**。**不要把"任何产出放不下都进邮件"当成统一规则。**
**两层入口（㉕；★ v0.17 追加"第三层"在最外圈）**：**玩家动作的入口是 `04` 的薄入口**（`DeviceService.redeem()` / `redeem_batch()`——**门槛校验 + 转发**），**它之下**才是**有状态入口 `redeem(state, box, seed_override)` / `redeem_batch(state, boxes, k, seed_overrides)`**——**它内部依次做：① 硬门槛校验（无设备 ⇒ `no_device`、不消耗寿命；**对经 `04` 进来的调用是一次兜底**）→ ② 求该盒当前分布 → ③ 调纯函数 `roll()` → ④ `grant` 产出实例（`void` 时跳过）→ ⑤ 扣 1 次 `uses_remaining`（归零即摧毁盒子）**；**`roll()` 只负责抽样，它不是玩家动作入口**（签名与职责链见 §5.6）。**提交段次序（本系统 × 02）**：`roll(evaluation, seed)`（纯函数，无副作用）→ `GachaResult{ box_id, series_id, item_id, is_void, source{...} }` → 演出播报（09）→ 提交：`is_void` ⇒ **不调用 02**（只落日志）；否则 `ItemService.grant(item_id, result.to_source())` → 02 创建实例（UUID + `serial`）**并判定落点** → 图鉴标记(10) ／ 开箱日志。**本系统对返回的 `ItemInstance` 只读 `instance_id` 转交日志与演出**，不缓存、不建副本。
**★ v0.18 追加（开盒付费）**：**`gem_cost` 的扣除与实例产出在同一次 `ItemService.transact()` 里**（§5.6 职责链 ④）——①**正常产出** ⇒ 余额 −`gem_cost`、实例 +1；②**抽中 `void`** ⇒ 余额 −`gem_cost`、**不产生实例**（事务里只有 `currency` 一项），且**仍扣 1 次寿命**；③**事务任一半失败** ⇒ **整批不生效**（**原石一分未扣、无实例**），**寿命也不扣**；④**原石不足**（余额 < `gem_cost`）⇒ **在事务之前就被拒**（`currency_insufficient`，**不消耗寿命、不扣原石**）。**三个拒绝码**（`no_device` / `device_level_low` / `currency_insufficient`）**并列交付 08 渲染**。

`[补充]` **★ 批量兑现**：一次结算 **`k_batch` 次兑现**（**`k_batch` = 本次结算的兑现次数**，**不再等于盒子数**、**也不等于任何单盒的寿命预算 `k`**——同一盒可被用掉多次，**每次兑现各扣 1 点寿命**）= 按清单顺序 **`k_batch` 次独立结算**，`draw_index` **全局递增**（跨批次不重置）；**每次抽取各用"被兑现那个盒子"当时的池子当前状态、各留一份 `pool_snapshot`**（两次使用之间池子可能被改过）；同套系的两个盒子在同一批里可以有完全不同的分布，**不得**在批内共用一份求值结果或快照。**注意：镶嵌也是消耗点**——批内某盒若在兑现之间被镶嵌归零，随即被摧毁。

## 8. 与其它系统的接口

| 对端 | 方向 | 内容 |
|---|---|---|
| **07 数值与期望** | 调用 → | `EvalService.evaluate_pool(pool_state, series) -> PoolEvaluation`（`probs` + `void_prob`）：**唯一权重路径**；**入参一律是"被兑现（或被选中）那个盒子"的池子当前状态**——同一套系的不同盒子会得到不同分布。`headline` / EV / ρ 由 07 产出（口径 = **选中那个盒子的池子**），本系统不产出、08 不另算。**07 的另一个入口是 `compute(state, box_id)`**（供 08 / 09 用，**本系统不调用**；其第一个形参叫 `state`、不叫 `pool_state`） |
| **池子 / 模块子模块（本文件内）** | 内部 | **`PoolService` 是本系统内唯一的池子写入方**：池子 / 模块的变更一律经其接口（**全部带 `box_id`**），**变更后广播 `pool_changed(box_id, revision)`**；抽取侧（`GachaService`）**只读**经 07 求值的结果，**不写池子、不读 `modules` 内容、不应用模块** |
| **02 物品** | 调用 → | **`ItemService.grant(item_id, source) -> ItemInstance`**：只传"抽到了哪一件"与溯源三元组，**由 02 创建实例并返回 `instance_id`**；模块**制造**用 `consume(instance_ids)`（**只挑仓库实例**、原子销毁）、**拆卸返还**用 `grant(item_id, { kind = &"refund" })`（新建实例；**`serial` 按判据（带作用域，见 `02` §5.6）：只有开盒分配编号、迁移恢复编号，除这两者外一律 `serial == 0`**）、**替换 = 一次 `transact()`**；返还的 `item_id` 经 `resolve_item_id(category, quality)` 反查。**实例列表的唯一写入方是 02**，本系统只发起请求。**`void` 不产生实例，故不调用 `grant`** |
| **02 物品（仓库 / 邮件）** | 不调用 · **不感知** | "入库还是进邮件"的判定**只在 02 的 `grant()` 内**发生；本系统**不读 `location` / `warehouse_capacity` / `ItemDef.size` 做溢出判断**（§5.7 的预告只提供 k 与数据引用）；`GachaResult` **不含 `location` 枚举**——**★ v0.38：但含布尔落位标志 `mailed`**（`redeem` 读 `transact` 的 `mailed` 回执写回，供 UI 说"这件进邮件了"，**不是** `location` 字段、不改 02 的单一判定点）。**★ v0.19：原列的"拆卸返还例外"已删**——**拆卸不再产出实例 ⇒ 不需要空间预检**；**但开盒仍然产出实例**（被动产出 ⇒ 放不下进邮件），**且 `02` 是资源余额（原石 / 金币）的唯一写入方** |
| **02 物品（容量只读查询）** | 只读 ←（转交 08） | §5.7 的开盒前预告需要 `warehouse_capacity` 与已用空间，**由 02 提供只读查询、由 08 渲染** |
| **03 任务** | 被调用 ← | `GachaService.grant_box(series_id, count, source)`：奖励发放盲盒入清单。**发放时为每个新盒子生成 `box_id`（`IUuid.v4()`）、`init_pool()` 复制基础池、`modules` 填定长空位、**按该盒所属套系品质初始化 `uses_remaining`（品质 1–4 → 10/15/20/25；＝总寿命预算：镶嵌 −1 / 兑现 −1）**；`box_id` 随盒子落盘，**重放 / 读档 / 迁移读回原值、不重新生成**。**盲盒发放不在物品侧 `transact()` 内**，**不承诺跨系统原子性** |
| **04 设备** | 工具 → | **设备 = 这两个动作的入口发起方**（**★ v0.17**；新定位见 `04-device.md`）：它经 **`PoolService.socket()`** 装模块——**池子数据的唯一写入方仍是 `PoolService`**，且**每次成功镶嵌消耗该盒 1 点寿命**（§4.3、§1.6）。设备**永不直接写池子**。**★ 硬门槛（裁决，§5.10）**：**没有设备既不能开盒（`redeem`）也不能装模块（`socket`）**——两者**链首先校验"已有一台设备"**，否则**拒绝并报 `no_device`**（**不消耗任何寿命、状态逐项不变**）；**开局由新游戏初始化路径写入一台「基础款」装置**（**v0.17：没有品质档位**）（否则**玩家永远是 0 台**），**定义与入口归 04、发放与落盘归 10（`03` 不涉及）**，**本系统是执行者 + 同一枚码的兜底校验**（**判定无参：持有至少一台即可**；**设备不消耗、不损耗、不绑定盒子、不可离开玩家**——★ 可回滚的默认，见 §5.10） |
| **08 界面** | 交付 → | 囤积清单与 `box_id`、每个盒子的 `item_pool` 摘要与**独立可查的 `modules`**（`get_modules(box)`）、编辑操作入口（**每次操作显式指定盒子**）、错误码（**含 v0.18 的 `device_level_low` / `currency_insufficient` 与既有的 `no_device`**）、`is_void` / `void_prob`、开盒前预告的"本次将结算 `k_batch` 次使用"（**`k_batch` = 本次结算的兑现次数**）**＋ ★ v0.18：本次开盒的原石成本与余额**（`04` 的 `open_cost()` / `02` 的 `currency_balance()`）。**08 调用的是有状态入口** **`redeem(state, box, gem_cost, seed_override)`** / **`redeem_batch(state, boxes, gem_costs, k, seed_overrides)`**——**不是 `roll()`**（`roll()` 只抽样、不出现在界面契约里；§5.6）。**★ v0.18：玩家侧实际调用的是 `04` 的薄入口**（它负责计价与门控）；**08 不得自己算原石成本**（那是 `04` 的口径） |
| **09 演出** | 交付 → | `GachaResult`（`box_id` / `item_id` / `quality` / `is_void` / `is_new`）+ **该盒的池子快照**（**= 兑现那一刻 `get_pool_state(box)` 的冻结副本，由本系统在结算时冻结**——日志与 10 的持久化各自留档）；`void` 的呈现归 09，**排除物品过滤由 09 依该盒池子状态完成**；**09 不得调用 `preview_socket()`** |
| **10 收集与进度** | 双向 | 只读 **`collected`（收藏口径——×1.5 与 `is_new` 的判定源）**；发放**新模块的产出权限**（D13 品质梯度）；持久化侧取 `get_item_pool(box)` / `get_modules(box)`（**基础池只存引用、当前状态不入档**）；**`uses_remaining` 随盒子逐盒落盘**（**镶嵌与兑现两处都会改它**；**盒子被摧毁后该条目一并移除**；每盒可变、不是套系常量；布局归 10）。**★ 缺键补齐（D20③ 已裁决）**：**载入时按该盒所属套系品质补齐（品质 1–4 → 10/15/20/25）——仅缺键才补；键存在时一律用存档值，哪怕它是 `0`**（`0` = **"已用尽"的合法状态**，**不得补满**）；**补齐发生在能拿到 `SeriesDef` 注册表的载入层，`Box` 自己不查表**；**`schema_version` 仍 `v5`**（补齐不升版）；全收集判定与日志持久化格式归 10 |

## 9. UI 需求

本系统**提供数据与操作，不实现面板**（面板归 08），但下列为硬要求：

| 需求 | 内容 / 依据 |
|---|---|
| 架上面板与池子摘要 | 囤积清单按套系分组、数量、单个/批量兑现入口；**每个盒子显示"自己的"池子摘要**——封面两数字取自 07 的 `headline`，**同套系的两盒可以不同** |
| **镶嵌前实时预览** | 显示编辑后分布、`void_prob` 变化、**默认层两数字的变化**（`preview_socket()`，P6）。**没有预览的池子编辑不可用** |
| **直方图与空洞** | **必须同时画编辑前后两条分布**（玩家要亲眼看到自己把分布捏成了另一个形状）；**`void` 必须有独立可视元素**（一根柱子）；镶嵌预览必须显示"**排除会让 `void_prob` 升到多少**"（否则玩家会抱怨"排除之后反而更容易白开"） |
| **位次与占用常驻可见** | `socket_count` 个格子（按该盒所属套系品质为 2–5）——**位次稀缺是全部重量所在**；"占用 x / N"直接可读（`modules` 定长，数非空项即可） |
| **★ 必须显示"正在配置的是哪个盒子"** | 并在镶嵌确认处写明"模块将**锁定进这个盒子**、**配置下一个盒子需要新的模块**"——模块一次性、不可移动、不可复用；**替换时必须显示被换下的模块及其损失**（含**本次替换再从该盒寿命里扣 1 次、且拆卸不退还**）（否则玩家会因害怕误操作而不敢决策，R10） |
| **★ 切换盒子时，池子面板整体切到该盒的池子** | 含已镶嵌模块、`void_mass`、位子占用；**不得做"套系级"合并展示**（那会重新造出"这套系的期望"这个已不存在的概念）。**★ 模块列表必须能独立于池子被查看**（来源 `get_modules(box)`，**不是"池子里的一个字段"**——否则界面会重新暗示"模块被折进了池子"） |
| **★ 拆卸空间不足必须前置提示** | **v0.19：本条已失去对象**——拆卸**不再产出任何实例** ⇒ **没有"装不下"这回事**（旧口径的"返还装不下则置灰 + 显示还缺多少空间"随 D8 改判一并作废）。**仍有效的只剩后半句**：非法操作必须指出冲突源（"与槽位 2 的模块冲突"）——静默拒绝等于欺骗（P1） |
| 保底与预告 | **保底相关的一切不显示**（没有计数器，**"距离必出还差 M 次"这类提示不存在**）；**禁止**任何"必出 / 系统会兜底 / 再开几次就该出了"式暗示；开盒前预告按 §5.7（只给容量下界、**禁止件数预测**） |

**禁止项**：不得显示"下一次会出**哪一个物品**"（P4）；不得在 UI 层自行计算概率或 EV（`headline` 一律取自 07）；`seed` 与日志只在展开层或调试面板出现；**不得出现任何"按进度调爆率"的暗示**（P1）；**不得提供任何增加镶嵌位 / 移动已镶嵌模块的入口**（P7）。

## 10. 测试点与验收标准

全部测试在**无头模式**运行；夹具覆盖"原始池 / 已 ban / 已 boost / 组合"四类，并**各跑 `regular_count == 8` 与 `== 12` 两种套系**。

### 10.1 红线测试（缺一即阻塞发布）

| 红线 | 测试与判据 |
|---|---|
| **C1 概率守恒**（T2） | 任意合法池子：**`Σ probs(全部物品) + void_prob ≤ 1.0`**（**浮点断言形式、留取整容差 1e-6**——**`≤` 是回归断言的写法，不是 C1 的陈述**：**C1 的规范陈述是 §5.1 的"物品概率之和 + `void_prob` 恒为 100%"**；含 ×1.5 生效后的归一化路径）；**要断言精确性，只断言整数形态** **`Σ weights_bp + void_mass_bp == 10000`**——零和等式因此可**精确**断言 |
| **C2 损耗率**（T3） | `void_mass` 增量 == `0.4 × freed_mass`（容差 1e-9） |
| ~~**C3 隐藏物品免疫**~~（T1） | **【已作废，见核心 §16.8】**——**行号保留、不重编号**（以免牵动全库对 C4 / C6 的引用）；**不得**改写成"某个物品的概率恒定"之类的替代断言 |
| **C4 位数不变量**（T4 / T15） | **两件事都要断言到**：①**定长长度**——`b.modules.size() == b.item_pool.socket_count == SeriesDef(b.series_id).socket_count`（同一池内恒定；跨套系随品质 2/3/4/5）；②**已占用位数（非空项数）≤ 它**——**这一条才是真正的守护**（只断言长度是恒真的）。并对 `item_pool` 与 `PoolState` 做 **getter/setter 审计**，确认不存在任何设置它的接口 |
| **C6 收敛下限**（T4b） | 任意合法池子下**可产出常规物品数 ≥ 3**（穷举全部合法排除组合）；越界请求由 `socket()` 拒绝 |
| **单写入方**（T5） | 除 `PoolService` 外，**全仓库无任何位置写入 `PoolState`**（静态检查 + 运行时断言）；`_rebuild()` 的唯一输入是 `item_pool` + `modules` |
| **实例不变量 I1–I3** | **I1 跨系统幂等**：同一 `instance_id` 重复 `grant` **不得产生第二个实例**（重试 / 重放 / 演出中断补交亦然）；**I2 抽取侧无实例化**：`roll()` 前后实例列表逐字段不变、`grant` 一次都不被调用，且 `gacha_service.gd` 中**不得出现 UUID 生成或 `serial` 计算**；**I3 产出 ≠ 计数**：判据是"产生了新实例"（派生 `count` 由实例列表数出，**不得直接写计数字段**） |
| **I4 溢出进邮件、产出不丢失** | 仓库填满后兑现：**每个非 `void` 结果都产生一个实例**（总数恰好 +1、**无丢弃**），放不下的 `location == mail`；**照常扣 1 点寿命预算**（`uses_remaining -= 1`；不返回 `ok == false`、不退款；**若因此归零，盒子照样被摧毁**）；**`void` 仍不产生任何东西**（邮件里也不会多一件）；**落点不改抽样**（同批 `seed` 在两种容量状态下 `GachaResult` 序列逐项相同）；**主动操作不走邮件**（同一溢出状态下主动操作整体拒绝，两条路径必须可分辨） |
| **T6 拆卸在池子状态上可逆（★ v0.19 改写）** | 镶嵌 N 个模块后全部拆卸：① **`PoolState` 回到基础态且 `void_mass == 0`**；② **★ v0.19：物品侧与资源侧都没有任何返还**——**不产生任何新实例**（`instances.size()` 不因拆卸增加）、**金币余额不回升**（旧口径"返还量 == `Σ floor(cost × 0.5)`"**整条作废**，核心 §15 D8）；③ **不需要空间预检**：把仓库填满后 `unsocket` **仍然成功**（它不产出实例）——旧断言"返回失败、两份快照逐项相等"**作废**；④ **⓪ 可逆的范围不含寿命次数**——`unsocket` **不退次数**（`uses_remaining` 逐项不变）、**已镶嵌过 m 次就永久少开 m 次盒**（D20② 已裁决）；⑤ **拆卸不是事务**（没有物品侧变更 ⇒ 不产生 `transact` 调用）：断言拆卸前后**实例列表与 `count_index` / `warehouse_used` 逐项相等**、**金币余额逐项相等** |

### 10.2 功能测试

| # | 测试 | 判据 |
|---|---|---|
| T7 | V1–V7 校验（**V1 已作废、跳过**） | 每一条非法输入都必须被拒绝且给出冲突源（**响亮拒绝，不静默钳制**） |
| T8 | 零和正确性 | 编辑前后常规物品权重总和不变（仅被 `void` 抽走 `void_mass`） |
| T9 | `AUTO` / `TARGETED` 重分配 | 两种模式下质量守恒 |
| T10 | 替换路径 | 槽位满时 `socket(box, module, slot)` 必须失败；显式 `unsocket(box, slot)` 后成功（每次操作都作用在**指定的那一个盒子**上）。**替换 = 拆卸 + 重新镶嵌 ⇒ 净扣 1 次寿命**：断言 `unsocket` 前后 `uses_remaining` **逐项相等**（**不退还**），紧接着的 `socket` 再 **−1**（D20②） |
| T11 | `revision` 单调 | 每次写入严格 +1，无跳号无回退（**每盒各自单调**） |
| **T12** ★ | **同套系的两个盒子可持有不同池子且互不影响** | 给 A 镶嵌若干模块后：① A 的派生状态分布 ≠ B 的；② **B 的 `item_pool` / `modules` / 派生状态（含 `void_mass`）与之前逐项相等**（A 的编辑**一个字节都不许渗到 B**）；③ 两者 `revision` **各自独立**递增 |
| **T13** ★ | **模块镶嵌后即锁定（不得移到别的盒子）** | ① 全仓库**不存在**"把 A 的模块移到 / 复制到 B"的接口（静态检查 + getter/setter 审计）；② 对 B 调用 `unsocket(B, slot)`（该位为空项）必须失败，且 **A 的 `modules` 与派生状态逐项不变**；③ 对 A 做任何编辑，**B 的池子逐项不变** |
| **T14** ★ | **模块在盒子被摧毁前一直挂在该盒上** | 对一个**已配置**盒子：① **兑现一次后该盒仍在清单里**（`item_pool` / `modules` 逐项不变）、`uses_remaining` **恰好 −1**（初始 10–25 ⇒ 一次兑现不可能归零）；② **镶嵌也会 −1**，且**可能因此把 `uses_remaining` 打到 0 而立即摧毁盒子**——**构造与位数无关**：**先兑现 `k − 1` 次**（或夹具直接把 `uses_remaining` 置 `1`）**再做 1 次镶嵌**，该次镶嵌**必须成功**且随即归零摧毁；**★ 可达性口径见 §5.9（本处不复述）**：**"装满位子"烧不光预算，但"未开即毁"仍可达**（**不替换时 `d` ∈ 8–25**；**替换越多 `d` 越小、直到 `d = 0`**）。**★ 同效构造（不兑现）**：对一个**已装满位子**的盒子**做 `k − 位数` 次替换**（全程不兑现）⇒ `m = k` ⇒ **`d = 0`、盒子被摧毁**；③ **归零 ⇒ 盒子连同 `item_pool` 与 `modules` 一起被摧毁**、**不再存在**；④ 其模块**不返还、也不回到任何可复用位置**（物品侧**仍无** `refund` 记录——**这条不变**）；⑤ **被摧毁前 `unsocket` 可成功**（含**两次使用之间**继续改池子）；对**已被摧毁 / 不存在**的盒子调用 `unsocket` **必须失败**；⑥ 同套系另一个盒子不受影响。**★ ⑥b 拆卸不退还次数（D20② 已裁决）**：对已镶嵌过的盒子调用 `unsocket` **只把该位置空**（**v0.19：不返还任何东西**），**`uses_remaining` 逐项不变、不退还那一次**；**替换（拆卸 + 重新镶嵌）净扣 1 次寿命 ＋ 再付一次新模块的金币**；断言"拆卸后 `uses_remaining` == 拆卸前"（**不得回升**）。★ **v0.19 新增（金币）**：断言 `socket` 成功 ⇒ **金币恰好减少该模块的 `gold_cost`**；余额 == `gold_cost − 1` ⇒ `currency_insufficient` 且**金币 / 寿命 / `modules` / 池子逐项不变**；断言**全库不存在**"镶嵌消耗物品"的路径（模块不再吃物品，核心 §16.14） |
| **T15** ★ | **C4 的新表述：每池位数恒等于该盒所属套系品质对应的值** | 对任意盒子：`modules.size() == item_pool.socket_count == SeriesDef(series_id).socket_count`，且**已占用位数 ≤ `socket_count`**；**任意次镶嵌 / 拆卸后两条断言都不变**；同套系所有盒子位数取值相同 |
| **T16** ★ | **模块不折进池子（结构性断言）** | ① **静态检查**：`PoolState` **不存在** `socketed` 之类的模块字段，**模块列表只出现在 `Box.modules`**，`item_pool` 里也没有模块字段；② **派生性**：把某盒 `modules` 的**所有位置空**（**不是 `[]`**，长度仍 == `socket_count`）后重建，派生状态**逐项等于**该盒 `item_pool` 的基础分布（`void_mass_bp == 0`）——证明"状态是函数"而非"被挖掉一块后累积的坑"；③ **可独立读取**：不经任何池子求值即可读到该盒 `modules`（`get_modules(box)`），长度恒 == `socket_count` |
| **T17** ★ | **`Module` 无 `slot` 字段 + `ItemPool` 的落盘子集** | ① **静态检查**：`Module` **不含** `slot`（槽位一律取自数组下标，全仓库不存在第二份副本）；② **落盘**：逐盒条目里**不得出现 `base_items` / `base_weights`**，`ItemPool` 只落 `box_id` / `series_id` / `regular_count` / `socket_count` / `revision`——**基础池载入时从 `series_id` 解析**；③ **正向断言**：**改配置里的 `rarity` / 基础权重后，所有存量盒子重载得到的池子一起变**（这是**已接受的代价**，不是 bug；断言它"一致地变"，而不是"各不相同"） |

**抽取侧（01 部分）的功能项**：

- **确定性与 `void` 专项**：同 `(evaluation, seed)` 跑 1000 次结果完全相同；`void` 抽样频率 == `void_prob`（1e6 次，±0.1%）；`void` 不产出物品与实例（02 的 `grant` 不被调用）但**仍消耗一次使用**（`uses_remaining -= 1`——它就是"兑现一次"；**若因此归零，盒子立即被摧毁**）、**不推进任何计数器**；存档往返后以同一 `seed` 重放仍得到 `void`。
- **×1.5 取收藏口径（守护裁决 11）**：1 / 2 / 0 个未拥有物品三种情形与 §5.2 的示例逐项相符（假设 `regular_count == 8`、`void_prob = 0`）；**静态检查**：`gacha_service.gd` / `eval_service.gd` 中**不得出现** `find_unstocked_items`。**滥用专项**：把某物品的**全部实例留在邮件里不领取**后，该物品**不得重新获得 ×1.5**——反向断言：只有 `collected` 变化才会改变加权。
- **开盒前预告的保守性与无害性**：`N = floor(可用空间 ÷ 池内最大 size)`；对任意 `k_batch ≤ N` 的兑现（**`k_batch` = 本次结算的兑现次数**），**用 1e3 组随机种子断言"进邮件件数恒为 0"**；可用空间不足一个最大件时 `N == 0` 且文案退化；**预告是只读的**（同一 `seed` 在"看预告"与"跳过预告"两条路径下结算结果完全相同）。
- **无状态抽取与"不得有隐式必出"**：①同一 `(evaluation, seed)` 必得同一结果；②**连开 8 次（乃至 800 次）不出新物品不得触发任何特殊行为**——按"每 8 次一桶"分桶后各桶经验频率与理论分布卡方一致、**没有任何桶被抬到 1.0**；③**静态检查**：`gacha_service.gd` / `game_state.gd` 内**不得出现** `pity` 前缀标识符，也**不得存在**"累计次数 → 条件覆盖分布"的分支；④`roll()` 的**签名里没有计数器**；⑤**"必出"语言不存在**（UI / 文案 / 演出资源）。
- **零概率物品 / 错误处理 / 批量兑现 / 日志**：被 ban 物品在 1e6 次抽样中出现 0 次；未知 `series_id` / 空池 / 配置不合法 → `ok == false` 且不发物品、**不消耗寿命点**（`uses_remaining` 不变）；**无设备（硬门槛，§5.10）→ `redeem` 与 `socket` 都报 `no_device`**——`ok == false`、**不消耗任何一次寿命**（`uses_remaining` 不变）、`item_pool` / `modules` / 实例列表**逐项不变**、**无任何"先扣后补"痕迹**（断言检查期与结束后的快照逐项相等）；**开局写入的那一台「基础款」装置（v0.17：没有品质档位；v0.18：等级 1）＋ 一笔原石使首个盒子即可开盒 / 镶嵌（开局不会是 0 台、也不会开不了第一盒；★ v0.17：经 `04` 的薄入口调用同样如此——口径见 `04-device.md` §10 的 T11 / T13 ③ / T15 ③）**；**★ v0.18：开盒的原石成本**——`gem_cost` 的扣除**与实例产出在同一次 `ItemService.transact()` 里**：正常产出 ⇒ 余额 −`gem_cost` + 实例 +1；`void` ⇒ 余额 −`gem_cost` 且**无实例、仍 −1 寿命**；事务任一半失败 ⇒ **整批不生效**（原石一分未扣、无实例、寿命不扣）；**原石不足 ⇒ `currency_insufficient` 且不消耗任何东西**（断言 `uses_remaining` / 原石余额 / `item_pool` / `modules` / 实例列表逐项等于调用前）；**等级不足 ⇒ `device_level_low`**（同上，逐项不变）；****批量兑现的 `k_batch` = 本次结算的兑现次数**（**单盒预算侧仍写作 `k`，两者不得混用**）（**同一盒可被结算多次**，**每次各一份 `pool_snapshot`**、`draw_index` 逐次 +1）、顺序确定、`draw_index` **全局递增且连续**、重放同批 `seed` 得同批结果；**`grant_box` 发放的每个盒子 `uses_remaining` == 该盒所属套系品质对应的 10/15/20/25（＝总寿命预算），随盒子落盘、读档逐盒读回原值；镶嵌与兑现各 −1，任一处使 `uses_remaining` 归零即立即摧毁该盒（归零即摧毁；**可达性口径见 §5.9**；**旧档缺该键由载入层按品质补齐（品质 1–4 → 10/15/20/25；仅缺键才补，键存在时一律用存档值、哪怕它是 `0`——`0` 是"已用尽"的合法状态，**不许补满**）**，见核心 §15 D20③）**；每次兑现都产生 `{box_id, seed, series_id, pool_snapshot, item_id, quality, is_void}`，存档载入后以同一 `seed` + 快照重放结果一致。
- **物品产出与实例创建**：开出任一非 `void` 物品时**恰好产生一个新实例**——`grant(item_id, source)` 被调用**恰好一次**，返回实例的 `item_id` 与 `GachaResult.item_id` 一致、`source` 含 `{kind = &"gacha", series_id, box_seed, draw_index}`，且**该物品的派生计数 +1**；`ItemDef` 的字段列表中**不存在任何产出映射字段或持有模型字段**。
- **盒子身份与池子随盒子走**：①**同套系两盒的池子可以不同且各自独立**（A 配 2 个 ban + 1 个 boost、B 各位皆空 → 分布逐项不同、各自仍满足 C1/C2/C6；两者的 `item_pool` / `modules` **不是同一个对象**）；②**编辑 A 不影响 B**（改 A 的 `modules` 后 B 的两个字段与派生状态逐字段不变）；③**`roll()` 只消费被兑现那个盒子的当前状态**（批量时第 i 次用第 i 个盒子的求值结果，日志第 i 条 `box_id` 逐位等于第 i 个盒子的 `box_id`）；④**不应用模块、当前状态不入档**（静态检查无 `modules` / `socketed` / ban / boost 读写与"编辑后的权重"字段；存→读→取状态逐字段相等；存档里**没有**"编辑后的权重"这第二份数据）；⑤**`box_id` 的稳定性来自持久化**（生成一次并随盒子落盘；重放 / 读档 / 迁移**读回落盘值、不重新生成**；读档后逐位不变、不同盒互不重复）。

### 10.3 切片失败信号（要正视）

- ✅ 测试者主动讨论"**这个要不要留**"；✅ 在被排除物品与缺口物品之间做出**有意识的取舍**；✅ 表现出"**给哪些盒子配置好了，就先开哪些**"的分批行为；**✅ 在同一盒的两次使用之间主动回来改池子——"根据上一次的结果决定下一次怎么调"**。
- ❌ **10 分钟内把池子编到接近必出** → C4 / C6 / C2 未生效，**检查代码而非调参**（这里的"必出"指 C6 的 ≥3 保留下限）。
- ❌ 抱怨"**想再装一个但位子不够**" → ⚠️ **这是设计意图，不是 bug**；但若玩家感到的是**挫败**而非**取舍**，可动旋钮只剩 **①`ModuleDef.gold_cost`（模块的金币价）**（★ v0.19：**旧旋钮"材料返还率 50%"已作废**——拆卸零返还；**"模块物品成本 D17"也已作废**）——**"减少寿命消耗"从来不是可动旋钮**（**D20② 已裁决：拆卸不退还**），**更不是增加镶嵌位**（P7 红线）。
- ❌ **完全忽略池子面板** → R3 成立，"燃料/引擎"被淹没，需要简化而非放弃本系统；❌ **不理解 `void`** → 可视化失败，直方图必须重做。
- ❌ 抱怨"**高品质盒子位子多了但没什么用**" → **位子/池子比例失衡**，核对 **25%–40%** 区间，修正比例而**不是**加排除强度。
- ❌ 问"这个盒子平均能拿多少"却找不到答案 → 默认层失败，核对 `headline` 是否被 UI 另算；❌ 怀疑概率被暗改 → **R4（头号 bug 源）**：共享求值路径被绕过。
- ❌ 攒了一批盒子却说"**不敢开**"（R14）→ 检查开盒前预告与"超出部分进邮件"的文案、容量是否已由里程碑解锁；❌ 仓库满时开盒后说"**东西不见了**" → 溢出告知未落地。
- ❌ 说"**我明明没排除这个，怎么它没了**"／"我排除了它却还出现"／**两个同套系盒子的表现一模一样** → **池子随盒子走未落地**（读了"套系池子"、批内共用快照、编辑写回 `SeriesDef`、或把模块"折进"了 `item_pool`）。
- ❌ 预期"**系统会兜底**"（"我都开了这么多次，该出了吧"）→ 检查展开层是否**明确写清"每一次抽取就是公布的分布、没有任何必出"**；**处置是"把概率讲清楚"，绝不是在代码里加隐式必出**（核心 R15 / D18）。

## 11. 待定项

| # | 待定项 | 推荐 | 影响 |
|---|---|---|---|
| **G7 / M1** ★ | **套系品质 → 常规物品数 / 镶嵌位数的曲线**（核心 D3） | **按核心 §4.1.1 的表落地**（品质 1：8 物品/2 位 · 2：8/3 · 3：12/4 · 4：12/5）；**不再是开工阻塞**：切片只有 1 个套系，取**品质 2 = `regular_count` 8 / `socket_count` 3**；曲线形状推迟到**第 2 套系上线前**定 | 直接决定 **ρ 上限与 R2 强度**，且**一旦上线极难回改**；曲线若有改动，`regular_count` / `socket_count`、§5.1 与 §5.2 的示例数字、C6 断言须同步更新 |
| **G6 / M3** ✅⚠️ | **`void` 的最终形态** | **M3 ✅ 已定（核心 §5.6）**：**完全无产出**——抽中即不产出任何物品、**仅消耗一次使用**（从该盒总寿命预算里 −1，**归零即摧毁盒子**），**且不推进任何计数器**。**G6 ⚠️ 仍开放**：它与 P5"永远不是空手"的张力仍在——**P5 的满足只剩演出层两项**（§5.2.2） | 若要改为"产出极低价值废料"，需回改 01 / 02 / 09；**正确反应是先测 R15，而不是给 `void` 加产出**（加产出会同时破坏自限机制与 C2） |
| **G2** | `[补充]` 的权重路径顺序（×1.5 与编辑、损耗的先后）最终确认 | ①→②→③→④（§5.2） | 顺序改变分布与归因面板口径 |
| **G3** | `void` 是否进入默认层显示的概率与 EV | 由 07 定口径，`PoolEvaluation` 保持无条件分布，`void_prob` 单列 | 影响 `headline` 语义（P2） |
| **G5** | ×1.5 是否随进度变化；批量兑现中单个盒子校验失败的处理；第 2 套系池边界；日志持久化格式 | **恒定 1.5**（随进度变化即"按进度调权"，P1 否决）；**判定源已定为收藏口径 `collected`**；全部预校验后再逐个提交；切片不做第 2 套系但结构按 N 套系预留；日志格式归 10 | P1 红线、错误文案、存档结构 |
| **G9** | `ItemDef.size` 的取值（挤压囤积 vs 容量几乎不痛） | 按核心 D16 的示意（品质 1/2/5/10，容量 1000），**切片实测**；不改任何抽取规则 | 只影响 §5.7 的 `N` 与仓库压力，**不影响概率与 `void`** |
| **G10** ✅ | **`pity_counters`（保底计数器）归谁**（v0.10 提出） | **已关闭 = 问题本身消失**：**v0.11 删除保底** ⇒ `pity_counters` **不再存在、也不入档**（§5.3 无保底；核心 v0.11 变更记录）⇒ 跨系统"计数器归谁"这个取舍**失去对象**；**不保留任何计数块、也不新增任何机制** | 保留行号的唯一作用 = 让"这条曾被提出过、已随保底删除而关闭"可查（**编号不复用**）。★ **本行曾被整行删除，导致 `core-design.md` 一条引用悬空（v0.16 检出、已修复）** |
| **G11** ✅ | **`Box` 是否加稳定身份 `box_id`**（v0.10 提出） | **已裁决 = 加 ✅**：`Box` 字段集定稿 = `box_id` / `series_id` / `item_pool` / `modules`（**v0.14 起再加 `uses_remaining` ⇒ 共五个**）；`box_id` 由 `IUuid.v4()` **在发放时生成一次、终生不变**（`String`，与 `ItemInstance.instance_id` **同型同源、无转换点**）；`pool_changed` 携带它、开箱日志记它、逐盒存档与"选中盒子"以它为锚（§4.3 / §4.5 / §5.5）。**关联结论**：`ItemInstance.source` **不加** `box_id`（§4.4 与 `02-item.md` §11 **M10**） | 盒子的**身份**是"来自哪一个盒子"的唯一锚点（`headline` / 池子面板 / ρ / 镶嵌 / 开箱日志与重放都要能回答它）。★ **本行曾被整行删除，导致全库 5 处引用悬空（v0.16 修复）**——**关闭项必须留行**：删掉它就是让引用变成悬空（与核心 §15 **`D22`「编号不得复用」**同一理由） |
| **G12** ★★ ／ **M9** ★（★ **v0.19 改口径**） | **去掉保底后的尾部风险（G12 = 核心 R15 / D18）／ 跨池复制的成本（M9 = 核心 **D25**；**旧 D17 已作废**）** | **两者都需切片实测、且都要优先测**：**G12** 先按"无保底"实测尾部（记录"开出下一个缺口物品"的实际次数分布，判断是否出现心理死墙）；**M9** 标定 **`ModuleDef.gold_cost`**（它**是 P7 的实际执行者**：过低 ⇒ 配置被复制到大量盒子、**P7 实质回归**；过高 ⇒ 只配得起少数盒子、per-box 池子退化）。⚠️ **旧口径描述的"配置 100 个盒子 = 100 × N 个模块的物品"已作废**——现在是 **100 × N × `gold_cost` 的金币**（金币由任务产出） | **G12**：决定全收集尾部的可忍受度；**处置纪律**：不得以"隐式必出"复活保底，替代机制必须**可公布、可查**（P1 / P6）。**M9**：同时决定"配置一个盒子值不值"的压力强度。**实测要测的是"把某个缺口抬到可接受出率，一共要花多少金币＋多少寿命次数"**（核心 §12 R15 / §15 D8·D25） |
| **M10** ★ | **各物品的稀有度配置（核心 D19）** | **需切片实测标定**：先按"品质越高、稀有度越小"配一版，再看封面两个数字（头奖概率 / 数学期望）是否失衡 | 直接决定 **`M̄`（期望）与头奖概率**的分布形态，是内容侧的**主要经济旋钮**，量级与 D17 同级。三条纪律：①`rarity ≥ 1`（**0 表示永不产出**，是配置错误）；②极端差距会把最小的一件**取整成 0 bp**（用 `ItemPool.zero_bp_items()` 可查）；③`rarity` 是**权重**、不是"稀有等级"，**越大越常见**。**④ 实测纪律**：`rarity` 必须在**当前 100% 基线**上实测标定（旧基线上的数字不可直接复用；核心 D19） |
| **M4** | `recover`（回收）模块的具体规则 | 第二切片（本版仅定义接口与 `recover_rate = 0.60`） | 决定损耗是否可被部分对冲 |
| **M5 / M6 / M7** | 模块品质梯度（D13）的释放节奏 ／ 多目标排除的上限 ／ 是否给"排除"提供撤销窗口 | 由里程碑任务逐步解锁 ／ 上限 **2 个** ／ **不做**，靠 50% 拆卸返还 | R11 关键（ρ 只能靠内容释放成长）／ 影响 R2 ／ 关系 R10 |
| **G13** | **`uses_remaining` 的界面口径（空缺）** | **囤积清单逐盒显示剩余寿命次数（装模块与开盒共用同一个计数器；初始 10–25，**满配后仍可开 `d = k − m` 次**——**不替换时**每档最小值 = `k − 位数` = **8 / 12 / 16 / 20**、**未配置时 `d = k` = 10 / 15 / 20 / 25** ⇒ **不替换时 `d` ∈ 8–25**；**替换越多 `d` 越小、直到 `d = 0`（未开即毁）**）**，并在镶嵌确认处一并写明"**本次镶嵌将从该盒寿命里扣 1 点、并少开一次盒**"与"**本次替换将从该盒寿命里再扣 1 次，且拆卸不退还**（该位子历史累计 2 次）"与"**这笔投入覆盖该盒 `d` 次抽取（`d = k − m`）**"（与 §5.8 的"锁定进这个盒子"同一处）；默认层只给整数次数、**不推算产出件数** | 面板归 08；决定 §5.8"这个盒子值不值得配置"这层决策能否被玩家做出来（P6 / R10）。**不得**把它渲染成"距离必出还差几次"式提示（P1 / §9） |

> **★ 本表的编号不连续是有意的**（`G1` / `G4` / `G8` / `G10` / `G11` 等曾在 v0.10–v0.11 各批次里被关闭或删除）；**关闭项必须留行、编号不得复用**——**删掉一行就会让引用它的人悬空**（v0.16 已修复 `G10` / `G11` 两例）。
