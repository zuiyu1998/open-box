# 11 · 流程管理系统

- 上游：`../core-design.md`（**v0.27**：新增第 11 个系统，§16.22）
- 依赖系统：无（**它不读任何游戏数据**）；被依赖：**全部入口**（08 的菜单按钮、09 的演出结束、10 的读档完成都通过它切节点）
- 定位：**全游戏的"现在在哪"只有这一份答案**。它是一个**极小的状态机 + 唯一的换场景入口**，不承担业务。

## 1. 这个系统负责什么

1. **流程节点（3 个，逐字）**：**游戏菜单 `menu`**、**游戏场景 `game`**、**设置 `settings`**（用户裁决；早期口误的"四个场景"已裁决为 3 个）。
2. **唯一事实来源**：`FlowService.current`。**任何面板 / 场景不得自己记"我在哪"**。
3. **转换白名单**：合法边只有 `menu ↔ game`、`menu ↔ settings`、`game ↔ settings`；**禁止原地切换**、**禁止跳到未知节点**。
4. **设置的"来源记忆"**：`settings_return_to`——**从哪个节点进设置，关掉就回哪个**（用户裁决：设置可从任意场景进入）。没有来源 ⇒ 回菜单。
5. **唯一换场景入口**：`FlowService.apply_scene()` 是全库**唯一**可以 `change_scene_to_file` 的地方。
6. **场景清单**：`menu_screen.tscn`（四按钮）/ `settings_screen.tscn`（空壳）/ `game_screen.tscn`（**只做 tab 骨架**）＋ 五个**页场景**：**`src/warehouse/scenes/warehouse_page.tscn`（仓库，★ v0.36 起归属 12：整页代码——`warehouse_model` / `warehouse_view` / `warehouse_controller`——都在 `src/warehouse/scenes/`，本系统只负责把场景放进 tab）** / **`wish_machine.tscn`（许愿机）** / **`src/market/scenes/market_page.tscn`（市场，★ v0.38 起归属 13：`market_model` / `market_view` / `market_controller`）/ **`src/company/scenes/company_page.tscn`（公司，★ v0.39 起归属 14：`company_model` / `company_view` / `company_controller`）/ **`src/operator/scenes/operator_page.tscn`（干员，★ v0.40 起归属 15：`operator_model` / `operator_view` / `operator_controller`）**。★ **v0.29 用户裁决：「许愿机」就是设备的名字**（`dev_basic_q1.tres` 的 `display_name` 已改为「许愿机」），**它的整页内容是一个独立场景**。★ **v0.41：许愿机页改为从左至右三栏**（用户裁决；仍是 `wish_machine.tscn` 一个场景，MVC 不变）——**顶栏**是设备身份（名字 / 描述 / 等级 / 两条效果 / 原石 / 升级按钮），其下 `Columns` 三栏：**左栏 = 许愿机的操作部分**（顶层**盲盒选择** / 中层**模块镶嵌**：位子 + 候选模块 + **镶嵌**（★ v0.44：拆卸已删除，模块镶上即永久锁定） / **池子**（★ v0.45：成员 + 三态 + 添加；★ v0.48：三态是单向链，按钮为「揭示为显示」+「禁用（不可逆）」；★ v0.50：另有「池子数据」浮层，只读列 物品/状态/权重/概率/价值(金币)，★ v0.52 价值即售价，两列合并 + Σ概率与 void 合计） / 下层**生成物品显示**）；**中栏 = 干员**（等级 / 路线 / 排除目标 / 出战切换，★ 读 15）；**右栏 = 上层盲盒信息**（剩余开盒次数 + **期望（★ v0.47：金币口径 `Σp×sell_gold` − 模块成本 `C`，不摊；走 `EvalService`）**）**+ 下层三个开启按钮**（开启一次 / 开启 10 次 / **开启全部**＝该盒剩余次数一次开完）。**页面内容归 08 的视觉规格，行为入口归 01/04/13/14/15**（本系统只负责把场景放进 tab）。★ **v0.53：tab 尺寸的规格搬进 `GameTabs`（`src/flow/ui/game_tabs.gd`，挂在 `Tabs` 节点上）**——字体 21 / 横向内边距 +24 / 高度 62；**运行时改内部 `TabBar` 无效或有副作用**（`Theme` 进不去、太早打会被丢、`TabContainer` 的页面偏移只算一次不回填），因此**页面下移由 `GameScreen._fix_page_offset()` 显式负责**并在窗口缩放后重做。★ **v0.43 游戏场景顶栏（用户裁决）**：①**tab 头加大**——`TabBar` 字体 **21px**、每边内边距 **+24（横）/ +12（纵）**（默认 16px / 窄内边距在 1920×1080 上小到看不清、点起来费劲）；三个数值的唯一来源是 `game_screen.gd` 的 `TAB_FONT_SIZE` / `TAB_MARGIN_H` / `TAB_MARGIN_V`，**覆盖必须打在 `get_tab_bar()` 上、且在 tab 建好之后**（`Theme` 继承不到 TabContainer 的内部 TabBar，已实测）。②**右上角常驻金币 / 原石读数**——只读 `ItemService.currency_balance()`（02 是余额唯一写入方，本层不缓存、不加减），随 `refresh()`（切 tab / 换局）重取；标签 `mouse_filter = IGNORE`，**不得挡住 tab 点击**。
7. **★ 会话容器 `GameSession`（v0.28）**：**"这一局是哪个 `GameState`"只此一份**。`FlowService` 只转场、**不持游戏数据**；切场景之后新场景还拿得到这一局，靠的就是 `GameSession.state`。
   - 菜单「**新游戏**」→ `GameSession.start_new_game()`（内部 `GameState.new_game()`，**开局 = 设备 + 原石 + 金币**；★ v0.86：**先清 02 / 13 / 14 / 15 的运行时状态**再建档，避免上一局的账串味）→ 再 `transition(game)`；
   - 菜单「**继续**」→ `GameSession.load()`——**读档归 10**（★ v0.86：已接上 `SaveService`，不再是占位）⇒ 无档 / 坏档时**明确拒绝**（置灰 + `continue_unavailable`），**不装作能继续**；
   - 游戏场景 `_ready()`：`state == null` 时从 `GameSession.state` 取 —— **一局只能有一个 `GameState`**（两个场景各建一份，玩家的东西就分家了）；
   - **本系统仍不解释存档格式**：`has_save()` / `load()` / `save()` 是 10 的 `SaveService` 的三个薄入口，本系统只调用、不实现（★ v0.86：`GameSession.save_path` 可被测试改到临时文件，生产值 = `user://save.json`）。

8. **★ v0.87：游戏内 Esc 菜单浮层**（`src/flow/ui/game_menu_overlay.gd`，挂在 `game_screen.tscn` 的 `MenuOverlay` 节点上；代码建 UI、样式取自 `UiTokens` / `UiKit`）：
   - **只在 Esc 按下时出现**（用户裁决）。用内置动作 **`ui_cancel`**（默认 = Escape，**可改键**），在 `GameScreen._unhandled_input()` 里 `toggle()` 并 `set_input_as_handled()`——不吞掉的话，同一个 Esc 会继续往下传，表现为"开一次又关一次"。再按 Esc 或「继续游戏」关闭。
   - **两个动作**：**存档** → `GameSession.save()`（10 的实现；失败原因经 `SaveService.reason_text()` 显示在状态行）。**返回菜单** → `FlowService.transition(NODE_MENU)`（仍走白名单与唯一的 `apply_scene()`）。
   - **返回菜单不自动存档**：浮层里已有固定提示「返回菜单前请先存档」；隐式写盘会让"我到底存没存"变成一件说不清的事。要改成"存档并退出"时，只需在 `_on_overlay_return()` 里先 `GameSession.save()`（登记为 16-save.md §11 Q8）。
   - **边界**：浮层**只发信号 + 显示一行字**，不碰 `SaveService`、不换场景（那是 10 / 11 的实现）；显示时全屏遮罩（`Dim.mouse_filter = STOP`）挡鼠标，**隐藏时 Control 不参与输入**，不挡任何点击。
   - **不暂停场景树**：本作没有需要暂停的实时模拟（市场 / 公司刷新的判据是 Unix 时间戳）；暂停只会引入 `process_mode` 连锁问题。浮层只需要"挡住输入"，不需要"停住世界"。

## 2. 不负责什么（边界）

| 不归本系统 | 归属 |
|---|---|
| 面板布局、按钮、菜单长什么样 | `08-ui-panels.md` |
| 读档 / 存档 / 迁移（**进入游戏场景前要不要读档**是 10 的事） | `10-progression.md` |
| 开箱演出、结算动画 | `09-presentation.md` |
| 游戏循环、任务交付、开盒逻辑 | `01` / `03` / `04` |
| 暂停、音量、按键绑定等"设置项本身" | 未裁决（见 §7） |

## 3. 数据结构

```gdscript
# res://src/flow/flow_service.gd —— autoload 单例（名字就是 FlowService，不额外写 class_name）
const NODE_MENU := &"menu"
const NODE_GAME := &"game"
const NODE_SETTINGS := &"settings"
const NODE_SCENES := { menu: "res://src/flow/scenes/menu_screen.tscn", ... }   # 路径只有这一份
const ALLOWED := { menu: [game, settings], game: [menu, settings], settings: [menu, game] }

var current: StringName = NODE_MENU      # 唯一事实来源
var settings_return_to: StringName = &"" # 设置来源（一次性记忆）

signal flow_changed(from, to)            # 只在真转换时发
```

## 4. 规则（写死）

- **R11-1 白名单**：`can_transition(to)` = `to ∈ ALLOWED[current]` 且 `to != current`。**被拒时状态一点不变、信号不发**。
- **R11-2 设置覆盖层**：`open_settings()` 记下来源后进入；`close_settings()` 回来源（无来源 ⇒ 菜单）；**离开设置即清空记忆**（它只服务一次返回）。
- **R11-3 状态与画面同源**：`transition(to, scene_change := true)` 是唯一同时改状态与换场景的入口；**别处不得直接换场景**（否则"状态说在游戏、画面在菜单"）。
- **R11-4 不碰游戏数据**：本系统**不读档、不写档、不改 `GameState` / `ItemService`**。
- **R11-5 自动换场景可关**：`auto_scene_change`（默认 `true`）。为 `false` 时 `transition()` **只改状态、不真换场景** —— **无头测试必须关掉它**（真换场景会销毁测试自身的场景，断言全落在已释放实例上）；运行时也可以用它做"启动早期先不切场景"。

## 5. 接口

| 方向 | 接口 | 说明 |
|---|---|---|
| 任意 → 11 | `transition(node, scene_change := true) -> bool` | 按白名单切换；返回是否真的切了 |
| 任意 → 11 | `open_settings()` / `close_settings()` | 设置往返（记住来源） |
| 11 → 全库 | `flow_changed(from, to)` 信号 | 08 / 09 / 10 订阅它做"进入游戏时刷新""回菜单时停演出"这类动作 |
| 11 → 10 | **无**（**故意不耦合**） | "进入游戏场景要不要读档"由 10 自己订阅 `flow_changed` 决定 |

## 6. 测试点（v0.87：两个场景，共 **388** 条断言全绿）

1. 初始节点 = 菜单；`menu→game` / `menu→settings` 允许；`menu→menu` 与未知节点**禁止**。
2. **非法流转状态不变**（`transition(&"no_such_node")` ⇒ false、`current` 不动）。
3. **设置往返**：菜单→设置→菜单；**游戏→设置→游戏**（用户裁决的核心用例）。
4. **边界**：设置里再开设置 ⇒ 拒绝；不在设置里关设置 ⇒ 拒绝；**无来源记忆**时关设置 ⇒ 回菜单。
5. **信号只发真转换**（被拒的不发，`from` / `to` 正确）。
6. **三个节点的场景文件都必须存在**（`ResourceLoader.exists`）。
7. **菜单内容**（`test_flow_service.gd`，★ v0.86：69 条）：游戏名称 + 四个按钮（**顺序 = 继续 → 新游戏 → 存档 → 设置**）、各自去向；**「继续」按真实档位置灰**（无档 ⇒ 置灰 + `continue_unavailable`；**存档后 ⇒ 可点、读档能还原盒子数**）；**「存档」真的写盘**（临时路径，状态行显示"已存档"）。
8. **游戏场景**（`test_game_screen.gd`，★ v0.89：367 条）：★ v0.54：**tab 顺序 = 许愿机 / 仓库 / 市场 / 公司 / 干员**（许愿机是第一项，也是默认打开的页——它是核心循环）；五个 tab **都是场景实例**（`src/warehouse/scenes/warehouse_page.tscn` / `src/flow/scenes/wish_machine.tscn` / `src/market/scenes/market_page.tscn` / `src/company/scenes/company_page.tscn` / `src/operator/scenes/operator_page.tscn`）、`refresh()` **不重建页**（页引用保持有效）；仓库页占用/分组/盲盒数；许愿机页设备名「许愿机」/等级/两条效果/升级真扣原石/余额不足置灰/开盒真产出/下拉只列仓库盒子，**★ v0.41 三栏**（左三段齐备、中栏干员出战切换即时影响排除、右栏信息与三按钮；**模块镶嵌真扣金币、真进位子、revision +1**，**占用位终局拒绝且场景里已无「拆卸」按钮**，**开启全部把剩余次数一次开完并摧毁盒子**）；市场页金币/刷新倒计时/上架清单（★ v0.58：**一行 2 列卡片，每件自带「购买」**）/买入真扣金币发实例（★ v0.63：**卖出入口已移除**，市场只卖不收）/**盲盒区（★ v0.60：每次刷新 8 个，各带购买按钮）**（★ v0.62：**已移除「生成盲盒」入口**）；公司页等级/路线/升级真提交物品/买盲盒真扣金币发盒；干员页等级/路线/排除目标/出战切换/升级真提交物品；**★ v0.38：切 tab 会刷新**（别处加物品后切回仓库页，View 显示最新持有）。★ v0.87：**Esc 菜单浮层**——默认隐藏、**只有 Esc 弹出**（非 Esc 输入不弹）、再按 Esc 关闭、「存档」**真写盘**（临时路径，状态行「已存档」）/ 失败给原因文案 / **无 session 不写空档**、「返回菜单」**真的把流程切回菜单**、「继续游戏」只关浮层不动流程。★ v0.89：**开盒结果浮层 = 三角洲式容器**——左干员数据（等级 / 路线 / 排除 / 出战状态 + 开盒摘要）、右 **10 列容器格子**（物品**按尺寸占格**、一件一块、行主序首次适配且互不重叠）、每件先「搜索中…」（扫描带 + 百分比）再揭示成**图像 / 名称 / 金币价**、容器顶部**总搜索进度条**（搜完收起）、全部搜完后金币数字**从 0 递增到合计价值**、**全屏遮盖**（暗底 / 面板铺满视口并拦截鼠标）、「关闭」收起；**Esc 由浮层自己吞掉并收起**（不会把游戏菜单从背后打开）。
9. **旁路写盘**：本机 runner 拿不到 Godot 的 stdout，两个 flow 测试都会另写 `user://test_*.txt`（正常环境只是一次无害的额外写盘）。★ v0.86：`test_flow_service` 还会把 `GameSession.save_path` 指到 `user://test_flow_service_save.json` 并在收尾删除——**不读、不写玩家的真实档**。

## 7. 待定项

| # | 待定项 | 现状与影响 |
|---|---|---|
| **F0** | **菜单的四个按钮与它们去哪**（★ 已裁决 = 用户要求） | **游戏名称 `Open Box` + 四个按钮，顺序 = 继续 → 新游戏 → 存档 → 设置**（用户裁决；设置挂在最后，不参与"开始游戏"的主流程）：`新游戏`、`继续` ⇒ `game`（**有没有档可继续由 10 判**，本层只转发；不可继续时置灰并转发 `continue_unavailable`）；`设置` ⇒ `open_settings()`（来源 = 菜单，关掉回菜单）；`存档` ⇒ ★ v0.86：**`GameSession.save()` 真的写盘**（10 的实现）+ 发 `save_requested` 信号（留给外部观察者 / 测试）。**长什么样（排版 / 字体 / 动效）归 08** |
| **F1** | **设置项本身有哪些**（音量 / 按键 / 语言 / 画质） | **未裁决**：本版只做"进出设置"的流程，**不实现任何设置项**。加设置项不改变本系统的状态机（它们属于 08 的面板内容） |
| **F2** | **"开始新游戏 / 继续存档"要不要在流程里显式建模** | 当前**不建模**：菜单 → 游戏只有一条边，"新档还是继续"由 10 在进入游戏时自行判断（本系统不持有档位）。若将来需要"主菜单 → 选档界面"，那是**加一个节点**（`ALLOWED` 加两条边），不改结构 |
| **F3** | 是否需要"加载 / 过渡"节点 | 用户已裁决 **三个节点**；转场动画归 09（演出层），**不新增流程节点** |
