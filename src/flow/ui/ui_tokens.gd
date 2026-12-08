## 设计 token（★ v0.81，方案 A：设计系统层）。
##
## **唯一来源**：颜色 / 字号 / 间距 / 圆角都只在这里定义。页面与组件**不得**再写
## `Color(...)` 或裸数字字号——那样会重新散成"7 档字号、各页不同色"。
##
## 风格：**深色极简**（用户裁决）——深底 + 低饱和面 + 品质色点缀，圆角小而统一，
## 间距走 **8px 栅格**。
class_name UiTokens
extends RefCounted

# ── 颜色 ──────────────────────────────────────────────────────────────────────
## 页面底色（最深）。
const BG := Color("0d0f12")
## ★ v0.91（用户裁决）：**游戏场景底色 = 深紫色**。
##
## 只给 `GameScreen` 的 `Background` 用；页面/面板仍是 `BG` / `SURFACE` 那套深色系统。
## `TabContainer` 的默认面板是不透明的深色，会盖住它 ⇒ `GameScreen` 把 Tabs 的 `panel`
## 换成 `StyleBoxEmpty`，让紫色透出来。
const SCENE_BG := Color("2e1a47")
## 卡片 / 面板面。
const SURFACE := Color("15181d")
## 次级面（行、输入框、悬停底）。
const SURFACE_ALT := Color("1c2027")
## 分割线 / 边框。
const BORDER := Color("2a303a")
## 主文字。
const TEXT := Color("e7e9ee")
## 次文字（说明、单位、禁用）。
const TEXT_DIM := Color("98a2b3")

## 强调色：金币（暖金）。
const GOLD := Color("e8c168")
## 强调色：原石（冷蓝）。
const GEM := Color("8fc7f2")
## 主行动（primary 按钮）。
const ACCENT := Color("5b9cf5")
## 危险 / 不可逆。
const DANGER := Color("e5534b")
## 正向（成功、可购买）。
const OK := Color("4fbf6a")

## 品质色（1–4，与物品品质口径一致）。
const QUALITY := {
	1: Color("c7c7cc"),
	2: Color("6bc770"),
	3: Color("66a8f2"),
	4: Color("b880f2"),
}

# ── 字号（**只有 4 档**）──────────────────────────────────────────────────────
## 页面主标题。
const FONT_XL := 24
## 区块标题。
const FONT_L := 18
## 正文（默认）。
const FONT_M := 16
## 辅助 / 单位 / 注脚。
const FONT_S := 13

# ── 间距（8px 栅格）──────────────────────────────────────────────────────────
const SP_XS := 4.0
const SP_S := 8.0
const SP_M := 16.0
const SP_L := 24.0
const SP_XL := 32.0

# ── 圆角 / 描边 ───────────────────────────────────────────────────────────────
const RADIUS := 6.0
const BORDER_W := 1.0


## 品质色（越界 ⇒ 1）。**画面里所有"按品质上色"都走这里**。
static func quality_color(q: int) -> Color:
	return QUALITY.get(clampi(q, 1, 4), QUALITY[1])


## 按档取字号（`"xl"` / `"l"` / `"m"` / `"s"`）。
static func font_size(tier: String) -> int:
	match tier:
		"xl": return FONT_XL
		"l": return FONT_L
		"s": return FONT_S
		_: return FONT_M
