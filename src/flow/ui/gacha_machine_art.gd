## 扭蛋机立绘（★ v1.02 / v1.03）：许愿机中栏的"盲盒操作"背景。
##
## 用户裁决：中栏**不再显示盲盒文字**，扭蛋机立绘铺满**整个中栏**（不只是盲盒那一块），
## 模块 / 开启按钮 / 状态行都画在机器柜体之上（VBox 内容路径不变）。
##
## 全部 `_draw()`，零贴图：玻璃罩 + 扭蛋 + 柜体 + 出蛋口 + 摇柄 + 投币口。
## `quality` 决定扭蛋颜色；`empty` = 没有盲盒时熄灯、清空扭蛋。
class_name GachaMachineArt
extends Control

var quality := 2:
	set(v):
		quality = v
		queue_redraw()

var empty := false:
	set(v):
		empty = v
		queue_redraw()

var _body_style: StyleBoxFlat = null
var _tray_style: StyleBoxFlat = null
var _panel_style: StyleBoxFlat = null


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ensure_styles() -> void:
	if _body_style != null:
		return
	_body_style = StyleBoxFlat.new()
	_body_style.bg_color = UiTokens.SURFACE
	_body_style.border_color = UiTokens.BORDER
	_body_style.set_border_width_all(1)
	_body_style.set_corner_radius_all(12)
	_tray_style = StyleBoxFlat.new()
	_tray_style.bg_color = UiTokens.BG
	_tray_style.border_color = UiTokens.BORDER
	_tray_style.set_border_width_all(1)
	_tray_style.set_corner_radius_all(5)
	_panel_style = StyleBoxFlat.new()
	_panel_style.bg_color = Color(UiTokens.SURFACE_ALT.r, UiTokens.SURFACE_ALT.g,
		UiTokens.SURFACE_ALT.b, 0.30)
	_panel_style.border_color = Color(UiTokens.BORDER.r, UiTokens.BORDER.g,
		UiTokens.BORDER.b, 0.55)
	_panel_style.set_border_width_all(1)
	_panel_style.set_corner_radius_all(8)


func _draw() -> void:
	var s := size
	if s.x <= 0.0 or s.y <= 0.0:
		return
	_ensure_styles()
	var accent := UiTokens.ACCENT
	var qcol := UiTokens.QUALITY.get(quality, UiTokens.TEXT_DIM) as Color
	var cx := s.x * 0.5
	# 柜体只画在顶部（约 380px），不向下延伸；下面是页面本身。
	var mh := minf(s.y, 520.0)
	var dome_r := minf(s.x * 0.26, mh * 0.28)
	var dome_center := Vector2(cx, dome_r + 20.0)

	# 背后柔光
	for i in 10:
		draw_circle(Vector2(cx, dome_center.y + 30.0), 56.0 + float(i) * 18.0,
			Color(accent.r, accent.g, accent.b, 0.010))

	# 玻璃罩
	var glass := Color(UiTokens.SURFACE_ALT.r, UiTokens.SURFACE_ALT.g,
		UiTokens.SURFACE_ALT.b, 0.92 if not empty else 0.45)
	draw_circle(dome_center, dome_r, glass)
	draw_arc(dome_center, dome_r, 0.0, TAU, 64,
		Color(accent.r, accent.g, accent.b, 0.45 if not empty else 0.18), 2.0, true)
	draw_arc(dome_center, dome_r * 0.82, PI * 1.05, PI * 1.45, 24,
		Color(1.0, 1.0, 1.0, 0.10), 3.0, true)

	# 罩内扭蛋
	if not empty:
		var slots := [
			Vector2(-0.42, -0.26), Vector2(-0.14, -0.34), Vector2(0.16, -0.28),
			Vector2(0.40, -0.12), Vector2(-0.32, 0.02), Vector2(-0.05, 0.06),
			Vector2(0.22, 0.00), Vector2(0.38, 0.20), Vector2(-0.18, 0.26),
			Vector2(0.08, 0.30),
		]
		for p in slots:
			var pos := dome_center + Vector2(p.x * dome_r, p.y * dome_r)
			var r := dome_r * 0.105
			draw_circle(pos, r, qcol)
			draw_circle(pos + Vector2(-r * 0.35, -r * 0.35), r * 0.35,
				Color(1.0, 1.0, 1.0, 0.35))
			draw_arc(pos, r, 0.0, TAU, 24, Color(qcol.r, qcol.g, qcol.b, 0.9), 1.0, true)

	# 柜体：一个正常的扭蛋机机身，不延伸到整栏底部
	var body_w := minf(s.x * 0.68, 400.0)
	var body_top := dome_center.y + dome_r * 0.66
	var body := Rect2(cx - body_w * 0.5, body_top, body_w,
		maxf(mh - body_top - 6.0, 120.0))
	draw_style_box(_body_style, body)
	draw_style_box(_panel_style, body.grow(-14.0))

	# 柜体面板细节（很淡，让上面的按钮/文字保持主角）
	for t in [0.34, 0.62, 0.86]:
		var y: float = body.position.y + body.size.y * float(t)
		draw_line(Vector2(body.position.x + 18.0, y),
			Vector2(body.end.x - 18.0, y),
			Color(UiTokens.BORDER.r, UiTokens.BORDER.g, UiTokens.BORDER.b, 0.35), 1.0)

	# 出蛋口（柜体上方，靠近盲盒区域）
	var tray := Rect2(cx - body_w * 0.16, body.position.y + body.size.y * 0.16,
		body_w * 0.32, 34.0)
	draw_style_box(_tray_style, tray)
	draw_rect(tray.grow(-3.0), Color(0.0, 0.0, 0.0, 0.35))

	# 摇柄
	var crank := Vector2(body.end.x - 34.0, body.position.y + body.size.y * 0.24)
	draw_circle(crank, 12.0, UiTokens.SURFACE_ALT)
	draw_arc(crank, 12.0, 0.0, TAU, 24,
		Color(accent.r, accent.g, accent.b, 0.55), 2.0, true)
	draw_line(crank, crank + Vector2(-16.0, -12.0), UiTokens.TEXT_DIM, 2.0)
	draw_circle(crank + Vector2(-16.0, -12.0), 4.0, UiTokens.TEXT_DIM)

	# 投币口
	var coin := Rect2(body.position.x + 30.0, body.position.y + body.size.y * 0.24,
		10.0, 18.0)
	draw_style_box(_tray_style, coin)

	# 底座脚
	draw_rect(Rect2(body.position.x + 10.0, body.end.y - 2.0, 18.0, 8.0),
		UiTokens.SURFACE_ALT)
	draw_rect(Rect2(body.end.x - 28.0, body.end.y - 2.0, 18.0, 8.0),
		UiTokens.SURFACE_ALT)
