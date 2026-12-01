## 仓库页 —— Controller（★ v0.32 MVC 重构）。
##
## **唯一把 Model 与 View 连起来的地方**。本节点是场景里的一个**子节点**，
## `view` = 父节点（场景根 `WarehousePage`，挂 `warehouse_view.gd`）。
## 首次 render 用 `call_deferred`（与许愿机同一方案 1：子先于父 ready）。
class_name WarehouseController
extends Node

var model: WarehouseModel = WarehouseModel.new()

@onready var view: WarehouseView = get_parent()


func _ready() -> void:
	if model.state == null:
		model.bind(GameSession.state)
	# ★ v0.85：左栏切仓 / 租用
	view.warehouse_selected.connect(_on_warehouse_selected)
	view.rent_requested.connect(_on_rent)
	call_deferred("refresh")


## 左栏点了另一间仓库：只改"看哪一间"，不动数据。
func _on_warehouse_selected(id: int) -> void:
	model.selected_warehouse = maxi(id, 1)
	refresh()


## 租一间新仓库：扣金币 → 间数 +1 → 自动切到新仓。
func _on_rent() -> void:
	var r := WarehouseService.rent()
	if r["ok"]:
		model.selected_warehouse = int(r.get("warehouses", model.selected_warehouse))
	refresh()


func bind_state(s: GameState) -> void:
	model.bind(s)
	refresh()


func refresh() -> void:
	view.render(model.snapshot())


## 透传给外部 / 测试的只读快照。
func snapshot() -> Dictionary:
	return model.snapshot()
