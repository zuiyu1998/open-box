## UI 组件工厂（★ v0.81，方案 A）。
##
## 为什么用"工厂函数"而不是 `.tscn` 组件：这些块都很小（2–5 个节点），用代码建
## **没有隐藏状态**、不用维护场景引用、也便于在测试里直接断言节点结构。
##
## 全部尺寸/颜色取自 `UiTokens`——**这里不写裸数字**。
class_name UiKit
extends RefCounted


## 关键数字块：上面一行暗色说明，下面一行大字数值。
## 返回 `{panel, value}`（`value` 是那个大字号 Label，调用方留着更新文字）。
static func stat_chip(caption: String, value: String = "—") -> Dictionary:
	var panel := PanelContainer.new()
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", int(UiTokens.SP_XS))
	panel.add_child(body)

	var cap := Label.new()
	cap.text = caption
	cap.add_theme_font_size_override("font_size", UiTokens.FONT_S)
	cap.add_theme_color_override("font_color", UiTokens.TEXT_DIM)
	body.add_child(cap)

	var val := Label.new()
	val.text = value
	val.add_theme_font_size_override("font_size", UiTokens.FONT_L)
	body.add_child(val)
	return {"panel": panel, "value": val}


## 主行动按钮（强调色填充）。
static func primary_button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", UiTokens.FONT_M)
	for state in ["normal", "hover", "pressed", "disabled"]:
		var sb := StyleBoxFlat.new()
		sb.set_corner_radius_all(int(UiTokens.RADIUS))
		sb.set_border_width_all(int(UiTokens.BORDER_W))
		sb.border_color = UiTokens.ACCENT.darkened(0.25)
		sb.content_margin_left = UiTokens.SP_M
		sb.content_margin_right = UiTokens.SP_M
		sb.content_margin_top = UiTokens.SP_XS
		sb.content_margin_bottom = UiTokens.SP_XS
		match state:
			"normal": sb.bg_color = UiTokens.ACCENT
			"hover": sb.bg_color = UiTokens.ACCENT.lightened(0.10)
			"pressed": sb.bg_color = UiTokens.ACCENT.darkened(0.18)
			_: sb.bg_color = UiTokens.SURFACE_ALT
		b.add_theme_stylebox_override(state, sb)
	b.add_theme_color_override("font_color", Color("0b1220"))
	b.add_theme_color_override("font_hover_color", Color("0b1220"))
	b.add_theme_color_override("font_pressed_color", Color("0b1220"))
	b.add_theme_color_override("font_disabled_color", UiTokens.TEXT_DIM)
	return b


## "行内条目"：左边名称、右边次要说明（列表用）。
static func data_row(left_text: String, right_text: String = "") -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", int(UiTokens.SP_S))
	var l := Label.new()
	l.text = left_text
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	if right_text != "":
		var r := Label.new()
		r.text = right_text
		r.add_theme_color_override("font_color", UiTokens.TEXT_DIM)
		r.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(r)
	return row


## 品质徽章（小色块 + 文字），用于卡片角落。
static func quality_badge(quality: int) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = UiTokens.quality_color(quality).darkened(0.45)
	sb.set_corner_radius_all(int(UiTokens.RADIUS))
	sb.set_border_width_all(int(UiTokens.BORDER_W))
	sb.border_color = UiTokens.quality_color(quality)
	sb.content_margin_left = UiTokens.SP_S
	sb.content_margin_right = UiTokens.SP_S
	sb.content_margin_top = 0.0
	sb.content_margin_bottom = 0.0
	p.add_theme_stylebox_override("panel", sb)
	var l := Label.new()
	l.text = "Q%d" % clampi(quality, 1, 4)
	l.add_theme_font_size_override("font_size", UiTokens.FONT_S)
	l.add_theme_color_override("font_color", UiTokens.quality_color(quality).lightened(0.35))
	p.add_child(l)
	return p
