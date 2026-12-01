## 仓库页 —— View（★ v0.32 MVC；★ v0.37 网格；★ v0.85 多仓库两栏）。
##
## **只渲染**：`render(snapshot)` 把 Model 算好的 `Dictionary` 画到控件上。
## 时序同许愿机：Controller 用 `call_deferred("refresh")`，所以本类 `@onready` 一定就绪。
##
## ★ v0.85 版面：**左 = 仓库索引（可点击切换）+ 仓库租用；右 = 选中仓库的物品网格**。
class_name WarehouseView
extends VBoxContainer

signal warehouse_selected(id: int)
signal rent_requested

@onready var _usage_lbl: Label = $Usage
@onready var _index_list: VBoxContainer = $Columns/Left/IndexList
@onready var _rent_info: Label = $Columns/Left/RentInfo
@onready var _rent_btn: Button = $Columns/Left/RentButton
@onready var _items_lbl: Label = $Columns/Right/Items
@onready var _boxes_lbl: Label = $Columns/Right/Boxes
@onready var _grid: WarehouseGrid = $Columns/Right/Scroll/Grid


func _ready() -> void:
	_rent_btn.pressed.connect(func() -> void: rent_requested.emit())


func render(s: Dictionary) -> void:
	_usage_lbl.text = String(s.get("usage", ""))
	_items_lbl.text = String(s.get("items", ""))
	_boxes_lbl.text = String(s.get("boxes", ""))
	_render_index(s.get("warehouses", []))
	_render_rent(s.get("rent", {}))
	if _grid != null:
		_grid.set_layout(s.get("grid", {}))


## 左栏索引：每间仓库一个按钮（当前那间置灰 = 已选中）。
func _render_index(items) -> void:
	for ch in _index_list.get_children():
		_index_list.remove_child(ch)
		ch.queue_free()
	var arr: Array = items if items is Array else []
	for it in arr:
		var btn := Button.new()
		btn.text = String(it.get("text", ""))
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.disabled = bool(it.get("current", false))
		var wid := int(it.get("id", 1))
		if not btn.disabled:
			btn.pressed.connect(func() -> void: warehouse_selected.emit(wid))
		_index_list.add_child(btn)


## 租用区：说明 + 价格（按钮文案带价格；满间/钱不够则置灰并写明原因）。
func _render_rent(r) -> void:
	var block: Dictionary = r if r is Dictionary else {}
	_rent_info.text = String(block.get("info", "—"))
	var can := bool(block.get("can", false))
	var cost := int(block.get("cost", 0))
	if cost <= 0:
		_rent_btn.text = "已租满"
	else:
		_rent_btn.text = "租用新仓库（%d 金币）" % cost
	_rent_btn.disabled = not can
	match String(block.get("reason", "")):
		"currency_insufficient":
			_rent_btn.tooltip_text = "金币不足（需要 %d）" % cost
		"already_max":
			_rent_btn.tooltip_text = "已经租满"
		_:
			_rent_btn.tooltip_text = ""


## 测试用：拿到网格控件本身（验证格子尺寸 / 块数）。
func grid_view() -> WarehouseGrid:
	return _grid
