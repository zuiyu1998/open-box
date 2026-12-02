## 仓库页 —— View（★ v0.32 MVC；★ v0.37 网格；★ v0.85 多仓库两栏；★ v0.86 图标化左栏）。
##
## **只渲染**：`render(snapshot)` 把 Model 算好的 `Dictionary` 画到控件上。
## 时序同许愿机：Controller 用 `call_deferred("refresh")`，所以本类 `@onready` 一定就绪。
##
## ★ v0.86（用户裁决）：**左栏只用图标**——每间仓库一个图标按钮（占用率填充、当前那间高亮），
## 下面一个"仓库 + 加号"的租用图标按钮。**不再有"仓库索引 / 仓库租用 / 已租 N/5 间"等文字**；
## 文字信息全部收进 **tooltip**（悬停可读，不占版面）。
class_name WarehouseView
extends VBoxContainer

signal warehouse_selected(id: int)
signal rent_requested

@onready var _usage_lbl: Label = $Usage
@onready var _index_list: VBoxContainer = $Columns/Left/IndexList
@onready var _rent_btn: Button = $Columns/Left/RentButton
@onready var _items_lbl: Label = $Columns/Right/Items
@onready var _boxes_lbl: Label = $Columns/Right/Boxes
@onready var _grid: WarehouseGrid = $Columns/Right/Scroll/Grid


func _ready() -> void:
	_rent_btn.pressed.connect(func() -> void: rent_requested.emit())
	_build_rent_icon()


## 租用按钮里塞一个"仓库 + 加号"图标（按钮本身不写字）。
func _build_rent_icon() -> void:
	for ch in _rent_btn.get_children():
		_rent_btn.remove_child(ch)
		ch.queue_free()
	var icon := WarehouseIcon.new()
	icon.mode = WarehouseIcon.MODE_PLUS
	icon.set_anchors_preset(Control.PRESET_FULL_RECT)
	icon.offset_left = 8.0
	icon.offset_top = 8.0
	icon.offset_right = -8.0
	icon.offset_bottom = -8.0
	_rent_btn.add_child(icon)


func render(s: Dictionary) -> void:
	_usage_lbl.text = String(s.get("usage", ""))
	_items_lbl.text = String(s.get("items", ""))
	_boxes_lbl.text = String(s.get("boxes", ""))
	_render_index(s.get("warehouses", []))
	_render_rent(s.get("rent", {}))
	if _grid != null:
		_grid.set_layout(s.get("grid", {}))


## 左栏索引：**每间仓库一个图标按钮**（无文字）。
##  · 图标填充比例 = 该间占用率；当前那间用强调色描边并置灰（不可点）；
##  · 数字信息进 tooltip："仓库 N · 已用 X / Y 格"。
func _render_index(items) -> void:
	for ch in _index_list.get_children():
		_index_list.remove_child(ch)
		ch.queue_free()
	var arr: Array = items if items is Array else []
	for it in arr:
		var current := bool(it.get("current", false))
		var used := int(it.get("used", 0))
		var cap := maxi(int(it.get("capacity", 1)), 1)
		var wid := int(it.get("id", 1))

		var btn := Button.new()
		btn.custom_minimum_size = Vector2(56, 56)
		btn.disabled = current
		btn.tooltip_text = "仓库 %d · 已用 %d / %d 格" % [wid, used, cap]
		if not current:
			btn.pressed.connect(func() -> void: warehouse_selected.emit(wid))

		var icon := WarehouseIcon.new()
		icon.mode = WarehouseIcon.MODE_CURRENT if current else WarehouseIcon.MODE_WAREHOUSE
		icon.fill_ratio = float(used) / float(cap)
		icon.set_anchors_preset(Control.PRESET_FULL_RECT)
		icon.offset_left = 8.0
		icon.offset_top = 8.0
		icon.offset_right = -8.0
		icon.offset_bottom = -8.0
		btn.add_child(icon)
		_index_list.add_child(btn)


## 租用区：**只有图标**（按钮上的加号），价格/上限全部进 tooltip。
func _render_rent(r) -> void:
	var block: Dictionary = r if r is Dictionary else {}
	var can := bool(block.get("can", false))
	var cost := int(block.get("cost", 0))
	var rented := int(block.get("rented", 1))
	var max_wh := int(block.get("max", 1))
	_rent_btn.disabled = not can
	if cost <= 0:
		_rent_btn.tooltip_text = "已租满（%d / %d 间）" % [rented, max_wh]
		return
	_rent_btn.tooltip_text = "租用新仓库（%d 金币）· 已租 %d / %d 间" % [cost, rented, max_wh]
	if not can:
		_rent_btn.tooltip_text = "金币不足（需要 %d）· 已租 %d / %d 间" % [cost, rented, max_wh]


## 测试用：拿到网格控件本身（验证格子尺寸 / 块数）。
func grid_view() -> WarehouseGrid:
	return _grid


## 测试用：左栏索引按钮列表（每间一个）。
func index_buttons() -> Array[Button]:
	var out: Array[Button] = []
	for ch in _index_list.get_children():
		if ch is Button:
			out.append(ch as Button)
	return out


## 测试用：租用按钮（图标化，无文字）。
func rent_button() -> Button:
	return _rent_btn
