## 许愿机中栏（★ v1.03）：把扭蛋机立绘铺成**整个盲盒操作区的背景**。
##
## `Middle` 仍是 VBoxContainer（页面里所有既有节点路径不变），
## 第一个孩子 `MachineBg` 在正常 VBox 排版里只占 0 高；
## 这里在每次 `NOTIFICATION_SORT_CHILDREN` 之后把它重新铺满整栏，作为背景。
## 内容（模块 / 开启按钮 / 状态）照旧按 VBox 排列，画在背景之上。
class_name WishMiddleColumn
extends VBoxContainer

@onready var _bg: Control = get_node_or_null("MachineBg")


func _notification(what: int) -> void:
	if what == NOTIFICATION_SORT_CHILDREN:
		_fit_background.call_deferred()


func _fit_background() -> void:
	if _bg == null:
		return
	_bg.position = Vector2.ZERO
	_bg.size = size
	_bg.queue_redraw()
