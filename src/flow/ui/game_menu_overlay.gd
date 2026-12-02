## 游戏内菜单浮层（★ v0.87）。
##
## **只在游戏节点、只在按下 Esc 时出现**（用户裁决："浮层只在 Esc 按下时才会弹出"）。
## 它承载两个动作：
##   · **存档**   → 发 `save_requested`（由 `GameScreen` 转给 10 的 `GameSession.save()`）；
##   · **返回菜单** → 发 `return_to_menu_requested`（由 11 的 `FlowService.transition(menu)` 执行）。
## 另有「继续游戏」按钮，等价于再按一次 Esc。
##
## 三条纪律：
##   1. **本类不碰存档、不碰流程**：只发信号、只显示一行状态——写盘归 10、换场景归 11。
##      这样它既能被游戏场景单独测试，也不会变成第二个"存档入口"或"换场景入口"。
##   2. **隐藏时零打扰**：`visible = false` 的 Control 不参与输入，浮层不会挡住任何点击；
##      显示时靠全屏遮罩（`Dim.mouse_filter = STOP`）挡住鼠标，靠 `set_input_as_handled()`
##      吞掉 Esc（见 `GameScreen._unhandled_input`）来隔离键盘。
##   3. **样式只取 token**：颜色 / 字号 / 间距一律来自 `UiTokens`，按钮优先用 `UiKit`——
##      与仓库 / 许愿机 / 市场各页同一套设计系统（`docs/systems/08-ui-panels.md`）。
##
## ★ **不暂停场景树**：本作没有需要"暂停"的实时模拟（市场 / 公司的刷新判据是 Unix 时间戳，
##   不是帧计时）；暂停只会引入 `process_mode` 的连锁问题（浮层自己也得设 `ALWAYS`），
##   而这层收益为零。浮层只需要"挡住输入"，不需要"停住世界"。
##
## ★ **返回菜单前不自动存档**（与「存档」按钮分开）：隐式写盘会让玩家说不清"我到底存没存"，
##   而浮层里已经有一个显式的存档按钮；状态行固定提示这一点。
class_name GameMenuOverlay
extends Control

## 玩家按下了「存档」。**由 `GameScreen` 订阅并调用 `GameSession.save()`**。
signal save_requested
## 玩家按下了「返回菜单」。**由 `GameScreen` 订阅并 `FlowService.transition(menu)`**。
signal return_to_menu_requested
## 玩家按下了「继续游戏」（浮层已自行关闭）。
signal resume_requested

const TITLE_TEXT := "游戏菜单"
const HINT_TEXT := "Esc 打开 / 关闭"
const SAVE_HINT := "返回菜单前请先存档（本浮层不会自动存档）"
const PANEL_MIN_WIDTH := 380.0

## 最近一次存档的结果文案（空串 = 还没存过）。由 `GameScreen` 经 `set_status()` 写入。
var _status_text := ""

var _dim: ColorRect
var _panel: PanelContainer
var _save_btn: Button
var _resume_btn: Button
var _return_btn: Button
var _status: Label
var _built := false


func _ready() -> void:
	_build()
	close()


# ══════════════════════════════════════════════════════════════════════════════
#  对外接口（open / close / toggle + 测试与外部联动用的访问器）
# ══════════════════════════════════════════════════════════════════════════════

func is_open() -> bool:
	return visible


## 打开浮层（已打开时是幂等 no-op）。焦点落到「存档」，键盘玩家可以直接回车。
func open() -> void:
	_build()
	visible = true
	if _save_btn != null:
		_save_btn.grab_focus()


## 关闭浮层，并清掉上一次的状态文案（下次打开是干净的）。
func close() -> void:
	visible = false
	set_status("")


## Esc 的语义：开着就关、关着就开。
func toggle() -> void:
	if visible:
		close()
	else:
		open()


## 写状态行（`GameScreen` 用它回报"已存档 / 存档失败：<原因>"）。
func set_status(text: String) -> void:
	_status_text = text
	if _status != null:
		_status.text = _empty_as_hint(text)


## 状态行当前文字（测试用；没有状态行节点时返回内部记录值）。
func status_text() -> String:
	if _status != null:
		return _status.text
	return _empty_as_hint(_status_text)


func save_button() -> Button:
	_build()
	return _save_btn


func resume_button() -> Button:
	_build()
	return _resume_btn


func return_button() -> Button:
	_build()
	return _return_btn


# ══════════════════════════════════════════════════════════════════════════════
#  构建（代码建 UI：与 `UiKit` 同一理由——块很小、无隐藏状态、测试可直接断言结构）
# ══════════════════════════════════════════════════════════════════════════════

func _build() -> void:
	if _built:
		return
	_built = true
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	# 画在 tab 与顶栏之上（它是模态层，永远最前）
	z_index = 100

	# ① 全屏遮罩：挡住鼠标（暗化 + 焦点集中）
	_dim = ColorRect.new()
	_dim.name = "Dim"
	_dim.color = Color(UiTokens.BG.r, UiTokens.BG.g, UiTokens.BG.b, 0.78)
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_dim)

	# ② 居中容器（自身不拦鼠标，点击落在遮罩 / 面板上）
	var center := CenterContainer.new()
	center.name = "Center"
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_panel = PanelContainer.new()
	_panel.name = "Panel"
	_panel.custom_minimum_size = Vector2(PANEL_MIN_WIDTH, 0.0)
	_panel.add_theme_stylebox_override("panel", _panel_style())
	center.add_child(_panel)

	var layout := VBoxContainer.new()
	layout.name = "Layout"
	layout.add_theme_constant_override("separation", int(UiTokens.SP_M))
	_panel.add_child(layout)

	var title := Label.new()
	title.name = "Title"
	title.text = TITLE_TEXT
	title.add_theme_font_size_override("font_size", UiTokens.FONT_XL)
	title.add_theme_color_override("font_color", UiTokens.TEXT)
	layout.add_child(title)

	var hint := Label.new()
	hint.name = "Hint"
	hint.text = HINT_TEXT
	hint.add_theme_font_size_override("font_size", UiTokens.FONT_S)
	hint.add_theme_color_override("font_color", UiTokens.TEXT_DIM)
	layout.add_child(hint)

	# ③ 三个动作：存档（强调）/ 继续游戏 / 返回菜单
	_save_btn = UiKit.primary_button("存档")
	_save_btn.name = "Save"
	_save_btn.pressed.connect(func() -> void: save_requested.emit())
	layout.add_child(_save_btn)

	_resume_btn = _secondary_button("继续游戏")
	_resume_btn.name = "Resume"
	_resume_btn.pressed.connect(func() -> void:
		close()
		resume_requested.emit())
	layout.add_child(_resume_btn)

	_return_btn = _secondary_button("返回菜单")
	_return_btn.name = "ReturnToMenu"
	_return_btn.add_theme_color_override("font_color", UiTokens.DANGER)
	_return_btn.add_theme_color_override("font_hover_color", UiTokens.DANGER.lightened(0.15))
	_return_btn.pressed.connect(func() -> void: return_to_menu_requested.emit())
	layout.add_child(_return_btn)

	# ④ 状态行（存档结果 / 固定提示）
	_status = Label.new()
	_status.name = "Status"
	_status.add_theme_font_size_override("font_size", UiTokens.FONT_S)
	_status.add_theme_color_override("font_color", UiTokens.TEXT_DIM)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size = Vector2(PANEL_MIN_WIDTH - 2.0 * UiTokens.SP_L, 0.0)
	layout.add_child(_status)
	set_status("")


## 面板底（比页面底色亮一档 + 1px 边框 + 统一圆角与内边距）。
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


## 次要按钮（与主题的 Button 样式同源，只把字号对齐 token）。
func _secondary_button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", UiTokens.FONT_M)
	return b


## 状态行为空时显示固定提示（而不是一片空白，玩家会以为坏了）。
func _empty_as_hint(text: String) -> String:
	return SAVE_HINT if text == "" else text
