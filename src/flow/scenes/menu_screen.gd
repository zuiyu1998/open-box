## 游戏菜单（★ v0.27；流程节点 `menu` 的**功能骨架**）。
##
## **长什么样归 08**（`08-ui-panels.md`：面板布局与文案属呈现层）；这里只钉死**四件事**——
## 游戏名称 + 四个按钮（**新游戏 / 继续 / 设置 / 存档**）与它们**各自走哪条路**：
##
##   · **新游戏** → `GameSession.start_new_game()` 再 `FlowService.transition(game)`
##     （"新档"由 10 在建档时决定，本层不判；`11-flow.md` F2 的口径：菜单→游戏只有一条边，
##     **不把"新档 / 继续"建进状态机**）
##   · **继续**   → `GameSession.load()` 成功后走同一条边（`game`）；
##     "有没有档可继续"由 10 提供（`GameSession.has_save()`），本层只负责请求与置灰
##   · **设置**   → `FlowService.open_settings()`（记住来源 = 菜单，关掉回菜单）
##   · **存档**   → `GameSession.save()`（★ v0.86：真的写盘了）+ 发 `save_requested` 信号
##
## ★ v0.86：**存档读写全部经 `GameSession`**（它再转发给 `SaveService`）。
##   本脚本**不碰** `GameState` / `ItemService` / `SaveService`，也不解释存档格式——
##   它只知道"该调哪个方法、把结果显示成一行字"。
##
## 纪律：本脚本**不得**直接 `change_scene_to_file`（换场景只有 `FlowService.apply_scene()` 一处）。
extends Control

## 「存档」按钮被按下（**写盘已由本脚本发起**；这个信号留给外部观察者 / 测试）。
signal save_requested
## 「继续」按钮被按下且**没有档可继续**时发出（由 10 决定可继续性；本层只转发结果）。
signal continue_unavailable

const TITLE_TEXT := "Open Box"

@onready var _title: Label = $Title
@onready var _btn_new: Button = $Buttons/NewGame
@onready var _btn_continue: Button = $Buttons/Continue
@onready var _btn_settings: Button = $Buttons/Settings
@onready var _btn_save: Button = $Buttons/Save
## 状态行（可选节点：场景里没有它也不崩——只少一行提示）。
@onready var _status: Label = get_node_or_null("Status") as Label


func _ready() -> void:
	_title.text = TITLE_TEXT
	_btn_new.pressed.connect(_on_new_game)
	_btn_continue.pressed.connect(_on_continue)
	_btn_settings.pressed.connect(_on_settings)
	_btn_save.pressed.connect(_on_save)
	# ★ v0.86：**按真实的档位状态初始化**（此前默认 `has_save = true`，
	#   无档时「继续」是可点的——点下去才发现读不到档）。
	refresh(GameSession.has_save())


## 由 10 在"档位是否有可继续"变化后调用（本层不自己查档）。
func refresh(has_save: bool = true) -> void:
	_btn_continue.disabled = not has_save
	_btn_save.disabled = false
	if _status != null:
		_status.text = "有存档可继续" if has_save else "没有可继续的存档"


func _on_new_game() -> void:
	# ★ v0.28：**开一局**（`GameState.new_game()`）由会话容器代持，然后进游戏场景；
	#   游戏场景在 `_ready()` 里从 `GameSession` 取这一局 —— 一局只能有一个 GameState。
	GameSession.start_new_game()
	FlowService.transition(FlowService.NODE_GAME)


func _on_continue() -> void:
	if _btn_continue.disabled:
		continue_unavailable.emit()
		return
	# ★ v0.86：读档真的接了（`GameSession.load()` → `SaveService`）。失败就明确拒绝，不装作能继续。
	if not GameSession.load():
		continue_unavailable.emit()
		refresh(false)
		return
	refresh(true)
	FlowService.transition(FlowService.NODE_GAME)


func _on_settings() -> void:
	FlowService.open_settings()


func _on_save() -> void:
	var ok := GameSession.save()
	# ★ v0.86：存档成功 ⇒ 「继续」立刻变可点（不必等下次进菜单才刷新档位）
	if ok:
		refresh(true)
	_set_status_from_last(ok)
	save_requested.emit()


# ══════════════════════════════════════════════════════════════════════════════
#  状态行
# ══════════════════════════════════════════════════════════════════════════════

## 把 `GameSession.last_save_result` 翻成一行字。**原因码只在这里翻译一次**
## （`SaveService.reason_text()`），本层不自己解释"为什么失败"。
func _set_status_from_last(ok: bool) -> void:
	if _status == null:
		return
	if ok:
		_status.text = "已存档"
		return
	var res: Dictionary = GameSession.last_save_result
	_status.text = "存档失败：%s" % SaveService.reason_text(res.get("reason", &""))


## 直接写状态行（测试 / 外部联动用）。
func set_status(text: String) -> void:
	if _status != null:
		_status.text = text


## 状态行当前文字（没有状态行节点时返回空串）。
func status_text() -> String:
	return _status.text if _status != null else ""
