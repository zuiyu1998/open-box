## 本局会话容器（★ v0.28；归流程管理系统的"会话生命周期"这一半）。
##
## **它只回答一件事：这一局的状态对象是哪个。** 不解释存档格式——
## 建档 / 读档 / 写档的规则归 10（`10-progression.md`），实现归 `SaveService`
## （`src/save/save_service.gd`，说明见 `docs/systems/16-save.md`）；
## 本类只**持有**那一份 `GameState`，并把 10 的存档入口转成三个方法给 UI 用。
##
## 为什么要它（而不是让每个场景自己 `new_game()`）：
##   · **一局只能有一个 `GameState`**——两个场景各建一份，玩家的物品 / 盒子就分家了；
##   · `FlowService` **不持有游戏数据**（11-flow.md §2 的边界）；把"状态"塞进流程状态机会
##     让"我在哪个节点"和"我这局有什么"混成一份数据。
##   · 所以：**流程管"在哪"，会话管"这一局是谁"**，两者都不解释存档。
##
## ★ v0.86：`has_save()` / `load()` 不再是占位——它们转发给 `SaveService`；
##   新增 `save()`（菜单「存档」按钮的落点）。**格式、版本、迁移全在 `SaveService`**，
##   本类只传一个"存档路径"和"这一局的 `GameState`"。
extends Node

## 这一局的运行时状态（null = 还没有局）。
var state: GameState = null

## 存档路径。**唯一用途是让测试改到临时文件**（避免污染玩家的真实档）；
## 生产路径就是 `SaveService.SAVE_PATH`（`user://save.json`）。
var save_path: String = SaveService.SAVE_PATH

## 最近一次存档 / 读档的结果（`SaveService` 的返回字典原样存放）。
## UI 只读它来显示"已存档" / "存档失败：<原因>"，**不自己解释原因码**。
var last_save_result: Dictionary = {}


func has_session() -> bool:
	return state != null


## 开一局新游戏（覆盖旧的一局）。**由"新游戏"按钮 / 测试调用**，只此一处。
##
## ★ v0.34：持有物（盲盒等）的初始化归**仓库系统**（`WarehouseService.initialize()`），
##   本类只建档（设备 + 原石 + 金币）+ 把持有物初始化委托给 12。
## ★ v0.86：**新游戏必须把上一局的运行时状态清干净**——否则"读档 → 新游戏"会把
##   上一局的实例 / 余额 / 上架 / 公司 / 干员状态带进新档（`GameState` 是新的，
##   但 02 / 13 / 14 / 15 的账是 autoload 上的，不清就串味）。
##   仓库容量与间数也回到开局值（`ItemService.reset()` 不碰这两项，故在此显式归位）。
func start_new_game() -> GameState:
	ItemService.reset()
	MarketService.reset()
	CompanyService.reset()
	OperatorService.reset()
	ItemService.warehouse_capacity = ItemService.WAREHOUSE_CAPACITY
	ItemService.warehouses_rented = 1
	state = GameState.new_game()
	WarehouseService.initialize(state)
	return state


## 是否存在可继续的存档（主档或备份里有一份**能过结构自检**的档，见 `SaveService.has_save()`）。
func has_save() -> bool:
	return SaveService.has_save(save_path)


## 读档并成为当前这一局。**成功才替换 `state`**；失败时这一局原样不动。
## 失败原因在 `last_save_result` 里（`{ok, reason, detail}`），UI 用它给提示。
## ★ 返回值保持 `bool`（11-flow.md 的既有契约）：`true` = 真的读进来了。
func load() -> bool:
	last_save_result = SaveService.load_state(save_path)
	if last_save_result.get("ok", false) != true:
		push_warning("GameSession.load: 读档失败（%s）%s"
			% [SaveService.reason_text(last_save_result.get("reason", &"")),
				last_save_result.get("detail", "")])
		return false
	state = last_save_result["state"]
	return true


## 把当前这一局写盘。返回 `true` = 真的写出去了（原因同样在 `last_save_result`）。
## ★ 没有进行中的一局 ⇒ `reason = no_session`（**不写空档**：那会把玩家的旧档冲掉）。
func save() -> bool:
	last_save_result = SaveService.save(state, save_path)
	if last_save_result.get("ok", false) != true:
		push_warning("GameSession.save: 写档失败（%s）%s"
			% [SaveService.reason_text(last_save_result.get("reason", &"")),
				last_save_result.get("detail", "")])
		return false
	return true


## 结束这一局（回菜单时可选调用）。
func clear() -> void:
	state = null
