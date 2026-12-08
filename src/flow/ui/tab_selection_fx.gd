## Tab 选中指示器 + 动画（★ v0.92）。
##
## 为什么单独一层：`TabBar` 的选中态只能靠主题 StyleBox 静态换色，**没法让"下划线"
## 从旧 tab 滑到新 tab**。所以这里在 `TabBar` 上盖一层 `mouse_filter = IGNORE` 的 Control：
##   · **选中下划线**：3px 强调色，位置 / 宽度用 Tween 平滑移动（0.18s，ease-out）；
##   · **切换高光**：选中时一道 16px 的竖向扫光从 tab 左侧扫到右侧（0.30s）并淡出；
##   · **脉冲**：下划线上方三圈光晕，随选中瞬间从强到弱（0.35s）；
##   · **悬停提示**：鼠标停在未选中 tab 上时给一条 2px 的暗色下划线（0.12s 淡入淡出）。
##
## 本类**只画、只播动画**：不改 `current_tab`、不碰页面偏移；几何全部来自
## `TabBar.get_tab_rect(i)`（tab 条自己负责布局）。
class_name TabSelectionFx
extends Control

## 下划线滑动时长。
const SLIDE_SECS := 0.18
## 选中扫光时长。
const SWEEP_SECS := 0.30
## 光晕脉冲时长。
const PULSE_SECS := 0.35
## 下划线厚度。
const UNDERLINE_H := 3.0
## 下划线相对 tab 左右缩进（让圆角和间距好看）。
const INSET := 10.0

## 被装饰的 TabBar（由 `GameTabs` 注入）。
var bar: TabBar = null

## 当前选中 tab（-1 = 还没有 tab）。
var selected_index := -1

var indicator_x := 0.0:
	set(v):
		indicator_x = v
		queue_redraw()

var indicator_w := 0.0:
	set(v):
		indicator_w = v
		queue_redraw()

var hover_alpha := 0.0:
	set(v):
		hover_alpha = v
		queue_redraw()

var _hover_index := -1
var _sweep := 1.0
var _pulse := 0.0

var _slide: Tween = null
var _sweep_tween: Tween = null
var _pulse_tween: Tween = null
var _hover_tween: Tween = null


## 挂到 TabBar 上并做一次"无动画"对齐（首次进入页面不闪）。
func setup(p_bar: TabBar) -> void:
	bar = p_bar
	name = "SelectionFx"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	refresh(true)


## 切到第 `index` 个 tab：滑动下划线 + 扫光 + 脉冲。
func play(index: int) -> void:
	selected_index = index
	refresh(false)
	_sweep = 0.0
	_pulse = 1.0
	_start_sweep()
	_start_pulse()
	queue_redraw()


## 重新对齐（`snap = true` 时直接跳过去，用于首次布局 / 窗口尺寸变化）。
func refresh(snap: bool = false) -> void:
	if bar == null:
		return
	selected_index = bar.current_tab
	var r := _tab_rect(selected_index)
	var tx := r.position.x + INSET
	var tw := maxf(r.size.x - INSET * 2.0, 0.0)
	if snap or indicator_w <= 0.0:
		indicator_x = tx
		indicator_w = tw
		queue_redraw()
		return
	if absf(tx - indicator_x) < 0.5 and absf(tw - indicator_w) < 0.5:
		return
	if _slide != null:
		_slide.kill()
	_slide = create_tween()
	_slide.set_parallel(true)
	_slide.tween_property(self, "indicator_x", tx, SLIDE_SECS) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_slide.tween_property(self, "indicator_w", tw, SLIDE_SECS) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func is_animating() -> bool:
	return _slide != null and _slide.is_running()


## 鼠标在 tab 条上移动时更新悬停提示。
func handle_input(event: InputEvent) -> void:
	if bar == null:
		return
	if event is InputEventMouseMotion:
		var index := _tab_at((event as InputEventMouseMotion).position)
		if index != _hover_index:
			_hover_index = index
			_fade_hover(1.0 if index >= 0 else 0.0)


func clear_hover() -> void:
	_hover_index = -1
	_fade_hover(0.0)


func hovered_index() -> int:
	return _hover_index


func _fade_hover(target: float) -> void:
	if _hover_tween != null:
		_hover_tween.kill()
	_hover_tween = create_tween()
	_hover_tween.tween_property(self, "hover_alpha", target, 0.12) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _start_sweep() -> void:
	if _sweep_tween != null:
		_sweep_tween.kill()
	_sweep_tween = create_tween()
	_sweep_tween.tween_method(_set_sweep, 0.0, 1.0, SWEEP_SECS) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _set_sweep(v: float) -> void:
	_sweep = v
	queue_redraw()


func _start_pulse() -> void:
	if _pulse_tween != null:
		_pulse_tween.kill()
	_pulse_tween = create_tween()
	_pulse_tween.tween_method(_set_pulse, 1.0, 0.0, PULSE_SECS) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _set_pulse(v: float) -> void:
	_pulse = v
	queue_redraw()


func _tab_rect(index: int) -> Rect2:
	if bar == null or index < 0 or index >= bar.tab_count:
		return Rect2()
	return bar.get_tab_rect(index)


func _tab_at(local_pos: Vector2) -> int:
	if bar == null:
		return -1
	for i in bar.tab_count:
		if bar.get_tab_rect(i).has_point(local_pos):
			return i
	return -1


func _draw() -> void:
	if bar == null or selected_index < 0 or selected_index >= bar.tab_count:
		return
	var y := bar.size.y - UNDERLINE_H - 2.0
	var accent := UiTokens.ACCENT

	# ① 悬停：未选中的 tab 下一条暗线
	if _hover_index >= 0 and _hover_index != selected_index and hover_alpha > 0.01:
		var hr := _tab_rect(_hover_index)
		draw_rect(Rect2(hr.position.x + INSET, y, maxf(hr.size.x - INSET * 2.0, 0.0), 2.0),
			Color(UiTokens.TEXT.r, UiTokens.TEXT.g, UiTokens.TEXT.b, 0.18 * hover_alpha))

	# ② 选中脉冲：三圈逐渐变淡的光晕
	if _pulse > 0.01:
		var pr := _tab_rect(selected_index)
		for i in 3:
			var a := 0.10 * _pulse / float(i + 1)
			draw_rect(
				Rect2(pr.position.x + INSET - 4.0 * i, y - 3.0 - 2.0 * i,
					maxf(pr.size.x - INSET * 2.0 + 8.0 * i, 0.0), 2.0),
				Color(accent.r, accent.g, accent.b, a)
			)

	# ③ 选中下划线（动画期间由 indicator_x / indicator_w 驱动）
	draw_rect(Rect2(indicator_x, y, indicator_w, UNDERLINE_H), accent)
	draw_rect(Rect2(indicator_x, y, indicator_w, 1.0), accent.lightened(0.35))

	# ④ 切换扫光：一道 16px 的竖带从 tab 左侧扫到右侧（只扫底部 12px，避免盖住文字）
	if _sweep < 0.999:
		var sr := _tab_rect(selected_index)
		var bx := sr.position.x + sr.size.x * _sweep
		draw_rect(Rect2(bx, y - 10.0, 16.0, 12.0),
			Color(accent.r, accent.g, accent.b, 0.16 * (1.0 - _sweep)))
