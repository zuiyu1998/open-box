## 干员肖像（★ v0.95 / v0.98）：没有立绘资源时用代码画的"肖像位"。
##
## 用户裁决：许愿机页的干员列**只显示肖像**，等级 / 路线 / 排除 / 出战按钮等信息
## 只在**鼠标进入肖像**后由浮层显示（浮层节点在场景里，本类只负责画肖像与悬停高亮）。
##
## ★ v0.98：去掉肖像外的卡片边框与矩形底色——肖像直接"浮"在场景上：
##   · 不再画整块渐变底、扫描线、内框（那些都会形成一个"框"）；
##   · 用同心圆叠出一圈很淡的聚光，剪影落在紫色页面上；
##   · 悬停时只提高轮廓光与聚光，不画外框。
class_name OperatorPortrait
extends Control

## 聚光的分段数（同心圆，越多越柔和）。
const HALO_STEPS := 14

var _hover := false
## 贴合肖像尺寸的 1px 边框（懒建，避免每帧 new StyleBoxFlat）。
var _frame: StyleBoxFlat = null


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_ENTER:
		_hover = true
		queue_redraw()
	elif what == NOTIFICATION_MOUSE_EXIT:
		_hover = false
		queue_redraw()


func _draw() -> void:
	var s := size
	if s.x <= 0.0 or s.y <= 0.0:
		return
	var accent := UiTokens.ACCENT
	var cx := s.x * 0.5
	var head_y := s.y * 0.31
	var head_r := s.y * 0.09
	var hover_boost := 1.25 if _hover else 1.0

	# ① 柔光：一圈同心圆叠出淡出的聚光（没有矩形边缘）
	var halo_center := Vector2(cx, s.y * 0.40)
	for i in HALO_STEPS:
		var t := 1.0 - float(i) / float(HALO_STEPS)
		var radius := 70.0 + float(i) * 10.0
		draw_circle(halo_center, radius,
			Color(0.035, 0.018, 0.055, 0.030 * t * hover_boost))
	# 头部背后的强调色微光
	for i in 4:
		draw_circle(Vector2(cx, head_y + 16.0), 44.0 + float(i) * 20.0,
			Color(accent.r, accent.g, accent.b, 0.022 * hover_boost))

	# ② 剪影：头 / 颈 / 肩 / 胸（bust，不画方框底）
	var body_col := Color("#1e2834")
	var shoulder_top := s.y * 0.47
	var body_bottom := s.y * 0.965
	var neck_top := head_y + head_r - 8.0

	# 地面投影（在身体后面）
	var shadow := PackedVector2Array()
	for i in 24:
		var ang := TAU * float(i) / 24.0
		shadow.append(Vector2(cx + cos(ang) * s.x * 0.34,
			body_bottom + 6.0 + sin(ang) * s.y * 0.028))
	draw_colored_polygon(shadow, Color(0.0, 0.0, 0.0, 0.28))

	var body := PackedVector2Array([
		Vector2(cx - s.x * 0.09, shoulder_top),
		Vector2(cx + s.x * 0.09, shoulder_top),
		Vector2(cx + s.x * 0.18, s.y * 0.55),
		Vector2(cx + s.x * 0.27, s.y * 0.70),
		Vector2(cx + s.x * 0.28, body_bottom),
		Vector2(cx - s.x * 0.28, body_bottom),
		Vector2(cx - s.x * 0.27, s.y * 0.70),
		Vector2(cx - s.x * 0.18, s.y * 0.55),
	])
	draw_colored_polygon(body, body_col)
	draw_rect(Rect2(cx - s.x * 0.045, neck_top, s.x * 0.09,
		shoulder_top - neck_top + 4.0), body_col)
	draw_circle(Vector2(cx, head_y), head_r, body_col)

	# ③ 轮廓光（左侧随肩线走）+ 衣领
	var rim_alpha := 0.72 if _hover else 0.52
	draw_arc(Vector2(cx, head_y), head_r, PI * 0.62, PI * 1.38, 28,
		Color(accent.r, accent.g, accent.b, rim_alpha), 2.0, true)
	draw_line(Vector2(cx - s.x * 0.09, shoulder_top),
		Vector2(cx + s.x * 0.09, shoulder_top),
		Color(accent.r, accent.g, accent.b, 0.20), 1.0)
	draw_polyline(PackedVector2Array([
		Vector2(cx - s.x * 0.09, shoulder_top),
		Vector2(cx - s.x * 0.18, s.y * 0.55),
		Vector2(cx - s.x * 0.27, s.y * 0.70),
		Vector2(cx - s.x * 0.28, body_bottom),
	]), Color(accent.r, accent.g, accent.b, 0.32), 1.0)
	draw_line(Vector2(cx - s.x * 0.045, neck_top),
		Vector2(cx - s.x * 0.09, shoulder_top),
		Color(accent.r, accent.g, accent.b, 0.14), 1.0)
	draw_line(Vector2(cx + s.x * 0.045, neck_top),
		Vector2(cx + s.x * 0.09, shoulder_top),
		Color(accent.r, accent.g, accent.b, 0.14), 1.0)

	# ④ 边框：严格贴合肖像尺寸（1px，悬停变亮）
	if _frame == null:
		_frame = StyleBoxFlat.new()
		_frame.bg_color = Color(0, 0, 0, 0)
		_frame.set_border_width_all(1)
		_frame.set_corner_radius_all(6)
	if _hover:
		_frame.border_color = Color(accent.r, accent.g, accent.b, 0.82)
	else:
		_frame.border_color = Color(0.33, 0.39, 0.48, 0.95)
	draw_style_box(_frame, Rect2(Vector2.ZERO, s))
