## 市场页 —— Controller（★ v0.38 MVC）。
##
## **唯一把 Model 与 View 连起来的地方**：
##   · `refresh()`：Model 取快照 → View 渲染；
##   · 订阅 View 的两个信号 → 调 Model 对应方法 → 再 View 渲染。
##
## 时序同许愿机（方案 1）：`_ready` 里 `call_deferred("refresh")`，保证 View 的 `@onready` 就绪。
class_name MarketController
extends Node

var model: MarketModel = MarketModel.new()

@onready var view: MarketView = get_parent()


func _ready() -> void:
	view.buy_item_requested.connect(_on_buy_item)
	view.buy_box_requested.connect(_on_buy_box)
	view.buy_module_requested.connect(_on_buy_module)
	call_deferred("refresh")   # ★ 首次 render 推迟到 View 的 @onready 就绪之后


## ★ v0.57：与其它页同形——顶层 `GameScreen.refresh()` 会经 `bind_state` 重渲染本页。
## 没有它的话，**切 tab 回来市场页不会重画**（金币 / 库存 / 生成候选项都可能是旧的）。
func bind_state(_state: GameState) -> void:
	refresh()
	# ★ v0.81：**首帧可能早于数据就绪**——`GameSession.state` 刚写入时，`MarketService`
	#   那次 roll 仍是 0 个盒子，页面就先渲染成"没有可售盲盒"。延后一帧再看一眼：
	#   现在有货而网格里只有一个"空"标签 ⇒ 补渲染一次（幂等，有货之后不再触发）。
	_retry_if_empty.call_deferred()


func _retry_if_empty() -> void:
	if (model.snapshot()["box_cards"] as Array).is_empty():
		return
	var grid := view.get_node_or_null("BoxScroll/BoxGrid")
	if grid != null and grid.get_child_count() <= 1:
		refresh()


func refresh() -> void:
	view.render(model.snapshot())


## 透传给外部 / 测试的只读快照。
func snapshot() -> Dictionary:
	return model.snapshot()


## ★ v0.77：买模块（卡片直接带 module_id）
func _on_buy_module(module_id: StringName) -> void:
	model.buy_module(module_id)
	refresh()


## ★ v0.60：买盲盒（卡片直接带 box_id）
func _on_buy_box(box_id: String) -> void:
	model.buy_box(box_id)
	refresh()


## ★ v0.58：卡片上的购买按钮直接带 item_id（不再有"选中项"这一层）
func _on_buy_item(item_id: StringName) -> void:
	model.buy_item(item_id)
	refresh()
