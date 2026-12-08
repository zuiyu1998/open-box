## 三角洲式容器陈列（★ v0.89）。
##
## **用户裁决**："盲盒结果的显示类似三角洲开容器的设计"。
##
## 三角洲《行动》开容器的手感 = **一个格子容器 + 物品按尺寸占格 + 逐件"搜索中"进度**：
##   · 容器 = `COLUMNS × rows` 的格子底（dark 面板 + 细网格线）；
##   · 每件物品**按自己的 `ItemDef.size` 占格**（1×1 / 2×2 / 2×3 / 2×4 / 3×3），
##     行主序首次适配排进容器（与仓库网格同一套摆法，但容器是"战利品箱"不是"仓库"）；
##   · **搜索态**：暗块 + 品质色虚线边 + 一条从上往下扫的**扫描带** + 「搜索中…」+ 百分比；
##   · **揭示态**：品质色块 + **图像**（有贴图用贴图，没有就画品质徽记）+ 名称 + **金币价**，
##     左上角标 `宽×高`，邮件件右上角标「邮件」；
##   · 整容器有一条**总搜索进度**（`search_progress`），搜完发 `search_finished`。
##
## 纪律：**只画、只播动画**，不读写任何业务数据；物品数据由 `setup()` 传入。
## 颜色 / 字号取 `UiTokens`，品质色取 `ItemConstants.quality_color()`（六档）。
class_name LootContainerGrid
extends Control

## 一件搜索完成（`index` = 块的摆入顺序下标）。
signal block_revealed(index: int)
## 整容器搜索进度（0..1，只在变化时发）。
signal search_progress(ratio: float)
## 全部搜完。
signal search_finished

## 容器列数（三角洲式容器是宽扁的格子箱）。
const COLUMNS := 10
## 一格的边长（像素）。
const CELL := 96.0
## 块内缩（视觉留缝）。
const INSET := 3.0
## 容器至少画几行（东西少时也不至于缩成一条）。
const MIN_ROWS := 4
## 搜索态文案（测试与 UI 共用同一份字面）。
const SEARCH_TEXT := "搜索中…"
## 还没轮到搜索的块（和"正在搜"区分开，避免所有块都写 0% 像卡住）。
const PENDING_TEXT := "待搜索"

## 列数 / 格宽（可在构造后改，供小屏或测试用）。
var columns := COLUMNS
var cell := CELL

## 每块：`{item, x, y, w, h, revealed, start, duration}`（x/y/w/h 是格坐标）。
var _blocks: Array[Dictionary] = []
var _rows := MIN_ROWS
var _elapsed := 0.0
var _searching := false
var _revealed := 0
var _last_progress := -1.0


func _init() -> void:
	# PASS（不是 IGNORE）：悬停时要能出 tooltip；它不抢点击，所以不影响外层按钮
	mouse_filter = Control.MOUSE_FILTER_PASS
	set_process(false)


# ══════════════════════════════════════════════════════════════════════════════
#  数据：摆进容器
# ══════════════════════════════════════════════════════════════════════════════

## 把本次开出的物品**摆进容器**（每件一个块，按自己的尺寸占格）。
## `items` 每项：`{name, quality_no, size, value, icon, mailed}`。
func setup(items: Array) -> void:
	_blocks.clear()
	_revealed = 0
	_searching = false
	_elapsed = 0.0
	_last_progress = -1.0
	set_process(false)
	var taken: Dictionary = {}
	var rows_used := 0
	for it in items:
		if not (it is Dictionary):
			continue
		var d: Dictionary = it
		var sz: Vector2i = d.get("size", Vector2i.ONE)
		var w := clampi(sz.x, 1, columns)
		var h := maxi(sz.y, 1)
		var anchor := _find_anchor(taken, w, h)
		if anchor.x < 0:
			# 理论上不会发生（尺寸 ≤ 列数）；兜底放到下一行，绝不重叠
			anchor = Vector2i(0, rows_used)
		for dy in h:
			for dx in w:
				taken[Vector2i(anchor.x + dx, anchor.y + dy)] = true
		rows_used = maxi(rows_used, anchor.y + h)
		_blocks.append({
			"item": d,
			"x": anchor.x, "y": anchor.y, "w": w, "h": h,
			"revealed": false,
			"start": 0.0, "duration": 1.0,
		})
	_rows = maxi(MIN_ROWS, rows_used)
	custom_minimum_size = Vector2(float(columns) * cell, float(_rows) * cell)
	queue_redraw()


## 行主序首次适配（与 `WarehouseModel._find_anchor` 同一套摆法）。
func _find_anchor(taken: Dictionary, w: int, h: int) -> Vector2i:
	var row := 0
	while row < 512:
		for col in range(0, columns - w + 1):
			if _fits(taken, col, row, w, h):
				return Vector2i(col, row)
		row += 1
	return Vector2i(-1, -1)


func _fits(taken: Dictionary, col: int, row: int, w: int, h: int) -> bool:
	for dy in h:
		for dx in w:
			if taken.has(Vector2i(col + dx, row + dy)):
				return false
	return true


# ══════════════════════════════════════════════════════════════════════════════
#  搜索动画
# ══════════════════════════════════════════════════════════════════════════════

## 开始逐件搜索。`step` = 每件用时（也是相邻两件的间隔），`first_delay` = 第一件的起始延迟。
func begin(step: float, first_delay: float) -> void:
	if _blocks.is_empty():
		_searching = false
		search_finished.emit()
		return
	_elapsed = 0.0
	_revealed = 0
	_searching = true
	_last_progress = -1.0
	for i in _blocks.size():
		var b: Dictionary = _blocks[i]
		b["revealed"] = false
		b["start"] = first_delay + float(i) * step
		b["duration"] = maxf(step, 0.01)
	set_process(true)
	search_progress.emit(0.0)
	queue_redraw()


func _process(delta: float) -> void:
	if not _searching:
		set_process(false)
		return
	_elapsed += delta
	var pending := false
	for i in _blocks.size():
		var b: Dictionary = _blocks[i]
		if bool(b["revealed"]):
			continue
		if _elapsed >= float(b["start"]) + float(b["duration"]):
			b["revealed"] = true
			_revealed += 1
			block_revealed.emit(i)
		else:
			pending = true
	queue_redraw()
	var p := progress()
	if absf(p - _last_progress) > 0.004:
		_last_progress = p
		search_progress.emit(p)
	if not pending:
		_searching = false
		set_process(false)
		search_progress.emit(1.0)
		search_finished.emit()


## 整容器搜索进度（0..1）。
func progress() -> float:
	if _blocks.is_empty():
		return 1.0
	if not _searching and _revealed >= _blocks.size():
		return 1.0
	return clampf(_elapsed / maxf(_total_time(), 0.001), 0.0, 1.0)


func _total_time() -> float:
	var t := 0.0
	for b in _blocks:
		t = maxf(t, float(b["start"]) + float(b["duration"]))
	return t


## 一次性搜完（测试 / 跳过动画）。
func finish_now() -> void:
	_searching = false
	set_process(false)
	_elapsed = 0.0
	for b in _blocks:
		b["revealed"] = true
	_revealed = _blocks.size()
	_last_progress = 1.0
	queue_redraw()


## 中止搜索（关闭浮层时用；不改已揭示状态）。
func cancel() -> void:
	_searching = false
	set_process(false)
	queue_redraw()


# ══════════════════════════════════════════════════════════════════════════════
#  只读访问（测试 / 外部联动）
# ══════════════════════════════════════════════════════════════════════════════

func block_count() -> int:
	return _blocks.size()


func revealed_count() -> int:
	return _revealed


func searching_count() -> int:
	return _blocks.size() - _revealed


func is_searching() -> bool:
	return _searching


func rows() -> int:
	return _rows


## 第 `index` 块的格坐标方形（x / y / w / h，单位 = 格）。
func block_cell_rect(index: int) -> Rect2i:
	if index < 0 or index >= _blocks.size():
		return Rect2i()
	var b: Dictionary = _blocks[index]
	return Rect2i(int(b["x"]), int(b["y"]), int(b["w"]), int(b["h"]))


## 第 `index` 块的尺寸（格）。
func block_size(index: int) -> Vector2i:
	var r := block_cell_rect(index)
	return Vector2i(r.size.x, r.size.y)


## 块上显示的字：待搜索 = 「待搜索」；正在搜 = 「搜索中…」；揭示后 = 物品名。
func block_label(index: int) -> String:
	if index < 0 or index >= _blocks.size():
		return ""
	var b: Dictionary = _blocks[index]
	var item: Dictionary = b["item"]
	if bool(b["revealed"]):
		return String(item.get("name", ""))
	return PENDING_TEXT if _block_progress(index) <= 0.001 else SEARCH_TEXT


## 第 `index` 块的搜索进度（0..1；已揭示 = 1）。
func _block_progress(index: int) -> float:
	if index < 0 or index >= _blocks.size():
		return 0.0
	var b: Dictionary = _blocks[index]
	if bool(b["revealed"]):
		return 1.0
	return clampf((_elapsed - float(b["start"])) / maxf(float(b["duration"]), 0.001), 0.0, 1.0)


## 悬停提示：未搜到只说状态，搜到后给名称 / 尺寸 / 金币价（长名字被裁时靠它）。
func _get_tooltip(at_position: Vector2) -> String:
	var index := _block_at(at_position)
	if index < 0:
		return ""
	var b: Dictionary = _blocks[index]
	if not bool(b["revealed"]):
		return PENDING_TEXT if _block_progress(index) <= 0.001 else SEARCH_TEXT
	var item: Dictionary = b["item"]
	var mail := "（已存入邮件）" if bool(item.get("mailed", false)) else ""
	return "%s\n%d×%d · %d 金币%s" % [
		String(item.get("name", "")),
		int(b["w"]), int(b["h"]),
		int(item.get("value", 0)),
		mail,
	]


func _block_at(at_position: Vector2) -> int:
	if cell <= 0.0:
		return -1
	var col := int(floor(at_position.x / cell))
	var row := int(floor(at_position.y / cell))
	for i in _blocks.size():
		var b: Dictionary = _blocks[i]
		if col >= int(b["x"]) and col < int(b["x"]) + int(b["w"]) \
				and row >= int(b["y"]) and row < int(b["y"]) + int(b["h"]):
			return i
	return -1


## 块上显示的金币价（搜索态也会返回，但**不画**）。
func block_price(index: int) -> int:
	if index < 0 or index >= _blocks.size():
		return 0
	var item: Dictionary = _blocks[index]["item"]
	return int(item.get("value", 0))


func block_quality(index: int) -> int:
	if index < 0 or index >= _blocks.size():
		return 1
	var item: Dictionary = _blocks[index]["item"]
	return clampi(int(item.get("quality_no", 1)), 1, 6)


func block_mailed(index: int) -> bool:
	if index < 0 or index >= _blocks.size():
		return false
	var item: Dictionary = _blocks[index]["item"]
	return bool(item.get("mailed", false))


# ══════════════════════════════════════════════════════════════════════════════
#  绘制
# ══════════════════════════════════════════════════════════════════════════════

func _draw() -> void:
	var total := Vector2(float(columns) * cell, float(_rows) * cell)
	# ① 容器底（比页面再深一档）
	draw_rect(Rect2(Vector2.ZERO, total),
		Color(UiTokens.BG.r, UiTokens.BG.g, UiTokens.BG.b, 0.62), true)
	# ② 格子线
	var line := Color(UiTokens.BORDER.r, UiTokens.BORDER.g, UiTokens.BORDER.b, 0.55)
	for c in range(columns + 1):
		var x := float(c) * cell
		draw_line(Vector2(x, 0.0), Vector2(x, total.y), line, 1.0)
	for r in range(_rows + 1):
		var y := float(r) * cell
		draw_line(Vector2(0.0, y), Vector2(total.x, y), line, 1.0)
	# ③ 物品块
	for i in _blocks.size():
		_draw_block(i)


func _draw_block(index: int) -> void:
	var b: Dictionary = _blocks[index]
	var rect := Rect2(
		Vector2(float(int(b["x"])) * cell, float(int(b["y"])) * cell) + Vector2(INSET, INSET),
		Vector2(float(int(b["w"])) * cell, float(int(b["h"])) * cell) - Vector2(INSET, INSET) * 2.0
	)
	var item: Dictionary = b["item"]
	var base: Color = ItemConstants.quality_color(clampi(int(item.get("quality_no", 1)), 1, 6))
	var font := ThemeDB.fallback_font

	if not bool(b["revealed"]):
		_draw_searching(rect, b, base, font)
		return

	# 已搜到：品质色块 + 图像 + 名称 + 金币价
	draw_rect(rect, Color(base.r, base.g, base.b, 0.16), true)
	draw_rect(rect, base, false, 2.0)

	var footer := 38.0
	var icon_rect := Rect2(
		rect.position + Vector2(6.0, 6.0),
		Vector2(rect.size.x - 12.0, maxf(rect.size.y - footer - 12.0, 6.0))
	)
	var icon: Texture2D = item.get("icon", null)
	if icon != null:
		draw_texture_rect(icon, icon_rect, false)
	else:
		_draw_emblem(icon_rect, base, font, String(item.get("name", "")))

	if font != null:
		var fs := UiTokens.FONT_S
		# 名称（倒数第二行）
		draw_string(font, Vector2(rect.position.x + 4.0, rect.end.y - 20.0),
			String(item.get("name", "")), HORIZONTAL_ALIGNMENT_CENTER,
			rect.size.x - 8.0, fs, UiTokens.TEXT)
		# 金币价（最底一行，三角洲式：每件都标价）
		draw_string(font, Vector2(rect.position.x + 4.0, rect.end.y - 5.0),
			"%d 金币" % int(item.get("value", 0)), HORIZONTAL_ALIGNMENT_CENTER,
			rect.size.x - 8.0, fs, UiTokens.GOLD)
		# 尺寸（左上角）
		draw_string(font, rect.position + Vector2(5.0, 13.0),
			"%d×%d" % [int(b["w"]), int(b["h"])], HORIZONTAL_ALIGNMENT_LEFT,
			-1.0, fs - 2, UiTokens.TEXT_DIM)
		# 邮件件（右上角）
		if bool(item.get("mailed", false)):
			draw_string(font, rect.position + Vector2(rect.size.x - 34.0, 13.0), "邮件",
				HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs - 2, UiTokens.GEM)


## 搜索态：暗块 + 品质色虚线边 + 从上往下扫的扫描带 + 「搜索中…」+ 百分比。
func _draw_searching(rect: Rect2, b: Dictionary, base: Color, font: Font) -> void:
	draw_rect(rect, Color(UiTokens.SURFACE.r, UiTokens.SURFACE.g, UiTokens.SURFACE.b, 0.92), true)
	_draw_dashed_rect(rect, Color(base.r, base.g, base.b, 0.55), 1.5)
	var p := clampf((_elapsed - float(b["start"])) / maxf(float(b["duration"]), 0.001), 0.0, 1.0)
	var scan_y := rect.position.y + rect.size.y * p
	# 还没轮到的块不画扫描带（否则 0% 的块顶上会多一条亮线，像是错位的边框）
	if p > 0.001:
		draw_rect(Rect2(rect.position.x, scan_y - 11.0, rect.size.x, 22.0),
			Color(base.r, base.g, base.b, 0.16), true)
		draw_line(Vector2(rect.position.x, scan_y), Vector2(rect.end.x, scan_y),
			Color(base.r, base.g, base.b, 0.95), 2.0)
	if font == null:
		return
	var fs := UiTokens.FONT_S
	var label := PENDING_TEXT if p <= 0.001 else SEARCH_TEXT
	draw_string(font, Vector2(rect.position.x, rect.position.y + rect.size.y * 0.5 - 2.0),
		label, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, fs, UiTokens.TEXT_DIM)
	if p > 0.001:
		draw_string(font, Vector2(rect.position.x, rect.position.y + rect.size.y * 0.5 + 16.0),
			"%d%%" % int(round(p * 100.0)), HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, fs - 2,
			Color(base.r, base.g, base.b, 0.9))


## 品质徽记（没有贴图时的"图像"）：菱形 + 物品名首字。
func _draw_emblem(area: Rect2, base: Color, font: Font, item_name: String) -> void:
	var c := area.get_center()
	var r := minf(area.size.x, area.size.y) * 0.30
	var diamond := PackedVector2Array([
		c + Vector2(0.0, -r), c + Vector2(r, 0.0), c + Vector2(0.0, r), c + Vector2(-r, 0.0),
	])
	draw_colored_polygon(diamond, Color(base.r, base.g, base.b, 0.45))
	var outline := PackedVector2Array([diamond[0], diamond[1], diamond[2], diamond[3], diamond[0]])
	draw_polyline(outline, base.lightened(0.25), 1.5, true)
	if font == null or item_name == "":
		return
	var ch := item_name.substr(0, 1)
	var fs := int(maxf(r * 0.85, 9.0))
	var tw := font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(font, c + Vector2(-tw * 0.5, float(fs) * 0.35), ch,
		HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1.0, 1.0, 1.0, 0.92))


## 虚线矩形（搜索态：不靠颜色单独表达"还没好"）。
func _draw_dashed_rect(rect: Rect2, color: Color, width: float) -> void:
	var dash := 6.0
	var gap := 4.0
	var step := dash + gap
	var edges := [
		[rect.position, Vector2(rect.end.x, rect.position.y)],
		[Vector2(rect.end.x, rect.position.y), rect.end],
		[rect.end, Vector2(rect.position.x, rect.end.y)],
		[Vector2(rect.position.x, rect.end.y), rect.position],
	]
	for edge in edges:
		var from: Vector2 = edge[0]
		var to: Vector2 = edge[1]
		var length := from.distance_to(to)
		if length <= 0.0:
			continue
		var dir := (to - from) / length
		var t := 0.0
		while t < length:
			var seg_end := minf(t + dash, length)
			draw_line(from + dir * t, from + dir * seg_end, color, width, true)
			t += step
