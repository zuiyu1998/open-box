## 仓库图标（★ v0.86）：**代码绘制**，不依赖贴图资源。
##
## 左栏索引用它替代文字按钮——"仓库 1　27 / 1008" 这类文字挤在窄栏里既小又重复；
## 图标 + tooltip 更省地方，也更容易一眼分辨"当前是哪一间"。
##
## 三种形态：
##   · `mode = &"warehouse"`：普通仓库（屋顶 + 库体 + 门），**填充比例 = 占用率**；
##   · `mode = &"current"`：当前查看的那间（外圈强调色描边）；
##   · `mode = &"plus"`：租用（同一栋仓库 + 右下角加号）。
class_name WarehouseIcon
extends Control

const MODE_WAREHOUSE := &"warehouse"
const MODE_CURRENT := &"current"
const MODE_PLUS := &"plus"

var mode: StringName = MODE_WAREHOUSE:
	set(v):
		mode = v
		queue_redraw()

## 占用比例（0..1）——只有 `warehouse` / `current` 会画成"从下往上填充"。
var fill_ratio: float = 0.0:
	set(v):
		fill_ratio = clampf(v, 0.0, 1.0)
		queue_redraw()


func _init() -> void:
	custom_minimum_size = Vector2(40, 40)
	mouse_filter = Control.MOUSE_FILTER_IGNORE      # 点击穿透给外层按钮


func _draw() -> void:
	var s := size
	if s.x <= 0.0 or s.y <= 0.0:
		return
	var current := mode == MODE_CURRENT
	var plus := mode == MODE_PLUS
	var ink: Color = UiTokens.ACCENT if current else UiTokens.TEXT_DIM
	var w := maxf(1.0, s.x * 0.07)

	# 屋顶（三角）
	var roof := PackedVector2Array([
		Vector2(s.x * 0.08, s.y * 0.42),
		Vector2(s.x * 0.50, s.y * 0.14),
		Vector2(s.x * 0.92, s.y * 0.42),
	])
	draw_polyline(roof, ink, w)

	# 库体
	var body := Rect2(Vector2(s.x * 0.16, s.y * 0.42), Vector2(s.x * 0.68, s.y * 0.44))
	draw_rect(body, ink, false, w)

	# 占用填充（从底往上）
	if not plus and fill_ratio > 0.0:
		var h := body.size.y * fill_ratio
		var filled := Rect2(
			Vector2(body.position.x, body.position.y + body.size.y - h),
			Vector2(body.size.x, h)
		)
		draw_rect(filled, Color(ink.r, ink.g, ink.b, 0.35), true)

	# 门
	var door := Rect2(
		Vector2(s.x * 0.42, s.y * 0.62),
		Vector2(s.x * 0.16, s.y * 0.24)
	)
	draw_rect(door, ink, true)

	# 租用形态：右下角加号
	if plus:
		var cx := s.x * 0.82
		var cy := s.y * 0.80
		var r := s.x * 0.14
		draw_line(Vector2(cx - r, cy), Vector2(cx + r, cy), UiTokens.OK, w * 1.6)
		draw_line(Vector2(cx, cy - r), Vector2(cx, cy + r), UiTokens.OK, w * 1.6)
