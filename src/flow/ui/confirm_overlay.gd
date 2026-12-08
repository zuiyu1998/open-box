## 通用确认浮层（★ v0.90）。
##
## 为什么需要：镶嵌（花金币 + 消耗实物 + 扣 1 次寿命 + 永久锁定）与"开启全部 / 开最后一次"
## 都是**不可逆**动作，原实现点一下就生效、没有任何确认；`docs/systems/08-ui-panels.md` 的
## **U20 硬闸门**（`uses_remaining == 1` 时必须明示"该操作将摧毁此盒"）也没有落地。
##
## 本类只负责"标题 + 说明 + 确认/取消"的 UI 与焦点，**不执行任何业务**：
## 确认只发 `confirmed`、取消只发 `cancelled`，动作由 Controller 落地。
##
## 约定：
##   · 全屏暗底（挡住输入），面板居中，说明文字可换行；
##   · **Esc / 点暗底 = 取消**；危险操作默认把焦点放在「取消」上，防止连按误确认；
##   · 语音 / 文案全部由调用方给，本类不读任何服务。
class_name ConfirmOverlay
extends Control

signal confirmed
signal cancelled

const PANEL_WIDTH := 560.0

var _dim: ColorRect
var _panel: PanelContainer
var _title: Label
var _message: Label
var _confirm: Button
var _cancel: Button


func _ready() -> void:
	_build()
	close()


func _build() -> void:
	if _panel != null:
		return
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_FULL_RECT)
	z_index = 100

	_dim = ColorRect.new()
	_dim.name = "Dim"
	_dim.color = Color(UiTokens.BG.r, UiTokens.BG.g, UiTokens.BG.b, 0.72)
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_dim.gui_input.connect(_on_dim_input)
	add_child(_dim)

	var center := CenterContainer.new()
	center.name = "Center"
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_panel = PanelContainer.new()
	_panel.name = "Panel"
	_panel.custom_minimum_size = Vector2(PANEL_WIDTH, 0.0)
	_panel.add_theme_stylebox_override("panel", _panel_style())
	center.add_child(_panel)

	var layout := VBoxContainer.new()
	layout.name = "Layout"
	layout.add_theme_constant_override("separation", int(UiTokens.SP_M))
	_panel.add_child(layout)

	_title = Label.new()
	_title.name = "Title"
	_title.add_theme_font_size_override("font_size", UiTokens.FONT_L)
	_title.add_theme_color_override("font_color", UiTokens.TEXT)
	layout.add_child(_title)

	_message = Label.new()
	_message.name = "Message"
	_message.add_theme_font_size_override("font_size", UiTokens.FONT_M)
	_message.add_theme_color_override("font_color", UiTokens.TEXT_DIM)
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message.custom_minimum_size = Vector2(PANEL_WIDTH - 2.0 * UiTokens.SP_L, 0.0)
	layout.add_child(_message)

	var buttons := HBoxContainer.new()
	buttons.name = "Buttons"
	buttons.alignment = BoxContainer.ALIGNMENT_END
	buttons.add_theme_constant_override("separation", int(UiTokens.SP_S))
	layout.add_child(buttons)

	_cancel = _secondary_button("取消")
	_cancel.name = "CancelButton"
	_cancel.pressed.connect(_on_cancel_pressed)
	buttons.add_child(_cancel)

	_confirm = UiKit.primary_button("确认")
	_confirm.name = "ConfirmButton"
	_confirm.pressed.connect(_on_confirm_pressed)
	buttons.add_child(_confirm)


## 打开确认框。`danger = true` 时确认按钮用危险色、焦点落在「取消」。
func ask(title: String, message: String, confirm_text: String = "确认", danger: bool = false) -> void:
	_build()
	_title.text = title
	_message.text = message
	_confirm.text = confirm_text
	if danger:
		_confirm.add_theme_color_override("font_color", UiTokens.DANGER)
		_confirm.add_theme_color_override("font_hover_color", UiTokens.DANGER.lightened(0.15))
	else:
		_confirm.remove_theme_color_override("font_color")
		_confirm.remove_theme_color_override("font_hover_color")
	visible = true
	# 危险操作把焦点放在「取消」：连按回车不会误确认。
	if danger:
		_cancel.grab_focus()
	else:
		_confirm.grab_focus()


func close() -> void:
	visible = false


func is_open() -> bool:
	return visible


func confirm_button() -> Button:
	_build()
	return _confirm


func cancel_button() -> Button:
	_build()
	return _cancel


func message_text() -> String:
	_build()
	return _message.text


func title_text() -> String:
	_build()
	return _title.text


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		_on_cancel_pressed()
		get_viewport().set_input_as_handled()


func _on_dim_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed \
			and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		_on_cancel_pressed()


func _on_confirm_pressed() -> void:
	close()
	confirmed.emit()


func _on_cancel_pressed() -> void:
	close()
	cancelled.emit()


func _panel_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = UiTokens.SURFACE
	sb.border_color = UiTokens.BORDER
	sb.set_border_width_all(int(UiTokens.BORDER_W))
	sb.set_corner_radius_all(int(UiTokens.RADIUS))
	sb.content_margin_left = UiTokens.SP_L
	sb.content_margin_right = UiTokens.SP_L
	sb.content_margin_top = UiTokens.SP_L
	sb.content_margin_bottom = UiTokens.SP_L
	return sb


func _secondary_button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", UiTokens.FONT_M)
	return b
